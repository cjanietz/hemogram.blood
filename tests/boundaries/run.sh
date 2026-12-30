#!/bin/sh
set -eu
case "$#:${1:-}" in
    0:|1:--asan|1:--ubsan) ;;
    *) echo 'Usage: sh tests/boundaries/run.sh [--asan|--ubsan]' >&2; exit 2 ;;
esac
cd "$(dirname "$0")/../.."
root=$PWD
fixtures=$root/tests/boundaries
sh tests/toolchain.sh check
. ./tests/environment.sh

cd "$work/source"
mkdir -p hemogram/src payment
cp "$root/package.blood" hemogram/
cp "$root/package.lock" .
cp "$root/src/lib.blood" hemogram/src/
for path in "$fixtures/probe/"*.blood.example; do
    name=${path##*/}
    cp "$path" "hemogram/src/${name%.example}"
done
cp "$fixtures/payment.blood.example" payment/payment_tests.blood
cat > workspace.blood <<'EOF'
Workspace { members: ["hemogram", "payment"] }
EOF
cat > payment/package.blood <<'EOF'
Package {
    name: "payment"
    caps: [.Clock, .Env, .Fs, .Stdio]
    deps: [Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] }]
}
EOF
blood pkg fetch --offline
blood --frozen check
blood --frozen lint
cmp "$root/package.lock" package.lock

run_profiles() {
    count=$1
    target=$2
    shift 2
    if [ "$#" -eq 1 ]; then
        export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
        run_blood_tests "$count" "$target" --dev "$1" --engine native
    else
        run_blood_tests "$count" "$target" --dev
        run_blood_tests "$count" "$target" --release
    fi
}

run_profiles 1 payment "$@"

check_grants() {
    manifest=$1
    edge=$2
    cp "$manifest" "$work/manifest"
    for grant in Clock Env Fs Stdio; do
        awk -v edge="$edge" -v grant="$grant" '
            (edge == "package" && /^[[:space:]]*caps:/) || (edge == "dependency" && /Dep \{/) {
                if (!sub("\\." grant ", ", "")) sub(", \\." grant, "")
            }
            { print }
        ' "$work/manifest" > "$manifest"
        if result=$(blood --frozen check 2>&1) || ! printf '%s\n' "$result" | grep -iq "$grant"; then
            printf 'Expected missing %s at the %s edge of %s.\n%s\n' "$grant" "$edge" "$manifest" "$result" >&2
            return 1
        fi
        printf 'Rejected missing %s at %s %s.\n' "$grant" "$manifest" "$edge"
    done
    cp "$work/manifest" "$manifest"
}

if [ "$#" -eq 0 ]; then
    check_grants payment/package.blood package
    check_grants payment/package.blood dependency
    check_grants hemogram/package.blood package
    check_grants hemogram/package.blood dependency
fi

mkdir direct_log
cp "$fixtures/direct_log.blood.example" direct_log/direct_log_tests.blood
cat > workspace.blood <<'EOF'
Workspace { members: ["hemogram", "payment", "direct_log"] }
EOF
cat > direct_log/package.blood <<'EOF'
Package {
    name: "direct_log"
    caps: [.Clock, .Env, .Fs, .Stdio]
    deps: [
        Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] },
        Dep { name: "log", source: .Blood, caps: [.Clock, .Env, .Fs, .Stdio] }
    ]
}
EOF
blood pkg fetch --offline
blood --frozen check
cmp "$root/package.lock" package.lock
run_profiles 2 direct_log "$@"

mkdir ownership
cp "$fixtures/ownership.blood.example" ownership/ownership_tests.blood
cat > workspace.blood <<'EOF'
Workspace { members: ["hemogram", "payment", "direct_log", "ownership"] }
EOF
cat > ownership/package.blood <<'EOF'
Package {
    name: "ownership"
    caps: [.Clock, .Env, .Fs, .Stdio, .Scheduler]
    deps: [
        Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] },
        Dep { name: "log", source: .Blood, caps: [.Clock, .Env, .Fs, .Stdio] }
    ]
}
EOF
blood pkg fetch --offline
blood --frozen check
run_profiles 2 ownership "$@"

if [ "$#" -eq 0 ]; then
    while IFS='|' read -r name diagnostic replacement; do
        probe=ownership/ownership_tests.blood
        line=$(awk -v marker="// $name" '
            index($0, marker) { line = NR; count++ }
            END { if (count != 1) exit 1; print line }
        ' "$fixtures/ownership.blood.example")
        awk -v marker="// $name" -v replacement="$replacement" '
            index($0, marker) { print replacement; next }
            { print }
        ' "$fixtures/ownership.blood.example" > "$probe"
        if result=$(blood --no-color --frozen check 2>&1) || ! printf '%s\n' "$result" | awk \
            -v code="$diagnostic" -v site=" at $probe:$line:" '
                /^\[[^]]+\] rejected / {
                    if (index($0, "] rejected " code ":") && index($0, site)) matched++
                    else other++
                }
                END { exit !(matched == 1 && !other) }
            '; then
            printf 'Expected %s for %s at %s:%s.\n%s\n' "$diagnostic" "$name" "$probe" "$line" "$result" >&2
            exit 1
        fi
        printf 'Rejected %s (%s at line %s).\n' "$name" "$diagnostic" "$line"
    done < "$fixtures/rejections.txt"
    cp "$fixtures/ownership.blood.example" ownership/ownership_tests.blood
fi
