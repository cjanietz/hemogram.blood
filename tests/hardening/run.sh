#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
root=$PWD
sh tests/toolchain.sh check
umask 077
scratch=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-hardening.XXXXXXXX")
trap 'rm -rf -- "$scratch"' EXIT
trap 'exit 1' HUP INT TERM
scratch=$(cd "$scratch" && pwd -P)
export HEMOGRAM_DEPS=$(cd "${HEMOGRAM_DEPS:-${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}}" && pwd -P)
export HEMOGRAM_OTLP_DEPS=$(cd "${HEMOGRAM_OTLP_DEPS:-$HEMOGRAM_DEPS}" && pwd -P)

export_core() {
    mkdir -p "$1/tests"
    cp package.blood package.lock "$1/"
    cp -R src examples "$1/"
    cp tests/*.sh tests/inventory.txt "$1/tests/"
    cp -R tests/boundaries tests/streams tests/files "$1/tests/"
}

reject() {
    name=$1
    diagnostic=$2
    shift 2
    if "$@" > "$scratch/negative.log" 2>&1 ||
        ! grep -Fq "$diagnostic" "$scratch/negative.log"; then
        printf 'Unexpected result for %s\n' "$name" >&2
        cat "$scratch/negative.log" >&2
        return 1
    fi
    printf 'Detected %s (%s).\n' "$name" "$diagnostic"
}

reject_test() {
    reject "$@"
    if ! grep -Fq 'executed=1 passed=0 failed=1 skipped=0 refused=0' "$scratch/negative.log"; then
        cat "$scratch/negative.log" >&2
        return 1
    fi
    if [ "$2" = 'seed=' ]; then grep -m 1 -F 'seed=' "$scratch/negative.log"; fi
}

core_cache() {
    mkdir -p "$scratch/core-cache/git"
    core_hash=$(sed -n 's/^ *hash: "blake3:\([0-9a-f]*\)"$/\1/p' package.lock)
    cp -R "$HEMOGRAM_DEPS/$core_hash" "$scratch/core-cache/"
    cp -R "$HEMOGRAM_DEPS"/git/a948e0a4bcb56f2d5d34c30dcbf9486f04fd9b066d1fc6bfe72ab50f6a1551a6.git "$scratch/core-cache/git/"
}

matrix() {
    core_cache
    export_core "$scratch/core"
    policy="(version 1) (allow default) (deny network*) (deny file-read* (subpath \"$root\"))"
    for profile in '' --asan --ubsan; do
        set --
        if [ -n "$profile" ]; then set -- "$profile"; fi
        printf 'Core profile %s\n' "${profile:-debug/release}"
        (cd "$scratch/core" && HEMOGRAM_DEPS="$scratch/core-cache" /usr/bin/time -l sandbox-exec -p "$policy" sh tests/verify.sh "$@")
        printf 'Async profile %s\n' "${profile:-debug/release}"
        /usr/bin/time -l sh tests/async/run.sh "$@"
        printf 'OTLP profile %s\n' "${profile:-debug/release}"
        /usr/bin/time -l sh tests/otlp/run.sh "$@"
    done
    case_file="$scratch/core/src/conformance_tests.blood"
    [ -f "$case_file" ] && [ ! -e "$scratch/core/adapters" ]
}

negative() {
    export_core "$scratch/core"
    (
        cd "$scratch/core"
        . ./tests/environment.sh
        cp package.blood package.lock "$work/source/"
        cp -R src "$work/source/"
        cd "$work/source"
        blood pkg fetch --offline
        run_blood_tests 3 -k 'model ' --dev

        cp src/plan.blood "$work/plan"
        python3 - src/plan.blood <<'PY'
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text()
before = "if route.filter.matches(level, a.source) { .Send }"
assert text.count(before) == 1
path.write_text(text.replace(before, 'if route.filter.matches(level, if a.source == "shopper" { "shop" } else { a.source.to_owned() }) { .Send }'))
PY
        reject_test 'namespace boundary mutation, minimal case' 'namespace boundary shopper' \
            blood --frozen test -k 'model minimal namespace boundary' --exact --show-output
        reject_test 'namespace boundary mutation, seeded model' 'seed=' \
            blood --frozen test -k 'model agrees on seeded decisions scopes and ordered views' --exact --show-output
        cp "$work/plan" src/plan.blood

        cp src/router.blood "$work/router"
        python3 - src/router.blood <<'PY'
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text()
before = '    for key in route.keep {'
assert text.count(before) == 1
after = '    if property("secret", fields, inherited) is .Some(field) { out.push(move field) }\n'
path.write_text(text.replace(before, after + before))
PY
        reject_test 'private property mutation, minimal case' 'private property leaked' \
            blood --frozen test -k 'model minimal private property' --exact --show-output
        reject_test 'private property mutation, seeded model' 'seed=' \
            blood --frozen test -k 'model agrees on seeded decisions scopes and ordered views' --exact --show-output
        cp "$work/router" src/router.blood
    )

    sed -i '' '/hemogram.model minimal private property/d' "$scratch/core/tests/inventory.txt"
    (cd "$scratch/core" && reject 'missing named execution' 'Package tests differ' sh tests/verify.sh)
    cp tests/inventory.txt "$scratch/core/tests/inventory.txt"

    for sanitizer in --asan --ubsan; do
        source=$scratch/core/src/conformance_tests.blood
        cp src/conformance_tests.blood "$source"
        printf '\ntest "sanitizer harness negative control" { std.test.fail_msg("injected qualification failure") }\n' >> "$source"
        cp tests/inventory.txt "$scratch/inventory"
        printf '%s\n' 'hemogram.sanitizer harness negative control' >> "$scratch/inventory"
        LC_ALL=C sort "$scratch/inventory" > "$scratch/core/tests/inventory.txt"
        (cd "$scratch/core" && reject "failing test in $sanitizer" 'injected qualification failure' sh tests/verify.sh "$sanitizer")
    done
    cp src/conformance_tests.blood "$scratch/core/src/conformance_tests.blood"
    cp tests/inventory.txt "$scratch/core/tests/inventory.txt"

    python3 - "$scratch/core/package.lock" <<'PY'
import re
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text()
updated, count = re.subn(r'(hash: "blake3:)[0-9a-f]{64}', r'\g<1>' + 'f' * 64, text)
assert count == 1
path.write_text(updated)
PY
    (cd "$scratch/core" && reject 'core lock mutation' 'hash' sh tests/verify.sh)

    core_cache
    HEMOGRAM_OTLP_DEPS="$scratch/core-cache" \
        reject 'missing optional exporter input' 'Missing a locked OTLP package' sh tests/otlp/run.sh
}

case "$#:${1:-}" in
    1:--matrix) matrix ;;
    1:--negative) negative ;;
    *) echo 'Usage: sh tests/hardening/run.sh --matrix|--negative' >&2; exit 2 ;;
esac
