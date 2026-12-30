#!/bin/sh
set -eu
case "$#:${1:-}" in
    0:|1:--asan|1:--ubsan|2:--prepare) ;;
    *) echo 'Usage: sh tests/otlp/run.sh [--asan|--ubsan|--prepare CACHE]' >&2; exit 2 ;;
esac
cd "$(dirname "$0")/../.."
root=$PWD
sh tests/toolchain.sh check

stage() {
    cd "$1"
    mkdir hemogram hemogram_async hemogram_otlp
    cp "$root/package.blood" hemogram/
    cp -R "$root/src" hemogram/
    cp "$root/adapters/async/package.blood" hemogram_async/
    cp -R "$root/adapters/async/src" hemogram_async/
    cp "$root/adapters/otlp/package.blood" hemogram_otlp/
    cp -R "$root/adapters/otlp/src" hemogram_otlp/
    cp "$root/adapters/otlp/package.lock" .
    cp "$root/adapters/otlp/workspace.blood.example" workspace.blood
}

if [ "${1:-}" = --prepare ]; then
    umask 077
    mkdir -p "$2"
    BLOOD_PKG_CACHE=$(cd "$2" && pwd -P)
    export BLOOD_PKG_CACHE BLOOD_TOOLCHAIN=local BLOOD_TOOLCHAIN_AUTO=0 BLOOD_OFFLINE=0
    unset BLOOD_PKG_OFFICIAL_REPO BLOOD_TOOLCHAIN_REPO BLOOD_PKG_ALLOW_LOCAL
    prepared_source=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-otlp-prepare.XXXXXXXX")
    trap 'rm -rf -- "$prepared_source"' EXIT
    trap 'exit 1' HUP INT TERM
    stage "$prepared_source"
    blood pkg fetch
    cmp package.lock "$root/adapters/otlp/package.lock"
    printf 'Prepared OTLP cache at %s\n' "$BLOOD_PKG_CACHE"
    exit
fi

export HEMOGRAM_DEPS=${HEMOGRAM_OTLP_DEPS:-${HEMOGRAM_DEPS:-${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}}}
. ./tests/environment.sh
stage "$work/source"
hashes=$(sed -n 's/^ *hash: "blake3:\([0-9a-f]*\)"$/\1/p' package.lock)
for hash in $hashes; do
    if [ ! -d "$input_cache/$hash" ]; then
        echo 'Missing a locked OTLP package. Run tests/otlp/run.sh --prepare CACHE.' >&2
        exit 1
    fi
    if [ "$hash" != "$log_hash" ]; then cp -R "$input_cache/$hash" "$BLOOD_PKG_CACHE/"; fi
done
blood pkg fetch --offline
cmp package.lock "$root/adapters/otlp/package.lock"
blood --frozen check
blood --frozen lint hemogram_otlp

listing=$(blood --frozen test hemogram_otlp --list)
actual=$(printf '%s\n' "$listing" | sed -n 's/ (depth [0-9][0-9]*, [^)]*)\( native\)\{0,1\}$//p' | LC_ALL=C sort)
if [ -z "$actual" ] || [ "$actual" != "$(cat "$root/tests/otlp/inventory.txt")" ]; then
    echo 'OTLP tests differ from tests/otlp/inventory.txt.' >&2
    printf '%s\n' "$listing" >&2
    exit 1
fi
count=$(wc -l < "$root/tests/otlp/inventory.txt" | tr -d '[:space:]')
if [ "$#" -eq 1 ]; then
    export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
    run_blood_tests "$count" hemogram_otlp --dev "$1" --engine native
else
    run_blood_tests "$count" hemogram_otlp --dev
    run_blood_tests "$count" hemogram_otlp --release
fi

cp "$root/tests/otlp/payment.blood.example" hemogram_otlp/src/payment.blood
if [ "$#" -eq 1 ]; then
    blood --frozen build hemogram_otlp.main --dev "$1" -o "$work/payment"
else
    blood --frozen build hemogram_otlp.main --release -o "$work/payment"
fi
python3 "$root/tests/otlp/loopback.py" "$work/payment"
