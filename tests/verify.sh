#!/bin/sh
set -eu
case "$#:${1:-}" in
    0:|1:--asan|1:--ubsan) ;;
    *) echo 'Usage: sh tests/verify.sh [--asan|--ubsan]' >&2; exit 2 ;;
esac
cd "$(dirname "$0")/.."
root=$PWD
sh tests/toolchain.sh check

(
    . ./tests/environment.sh
    cp package.blood package.lock "$work/source/"
    cp -R src "$work/source/"
    cd "$work/source"
    blood pkg fetch --offline
    blood --frozen check
    blood --frozen lint
    listing=$(blood --frozen test --list)
    actual=$(printf '%s\n' "$listing" | sed -n 's/ (depth [0-9][0-9]*, [^)]*)\( native\)\{0,1\}$//p' | LC_ALL=C sort)
    if [ -z "$actual" ] || [ "$actual" != "$(cat "$root/tests/inventory.txt")" ]; then
        echo 'Package tests differ from tests/inventory.txt.' >&2
        printf '%s\n' "$listing" >&2
        exit 1
    fi
    count=$(wc -l < "$root/tests/inventory.txt" | tr -d '[:space:]')
    if [ "$#" -eq 1 ]; then
        export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
        run_blood_tests "$count" --dev "$1" --engine native
    else
        run_blood_tests "$count" --dev
        run_blood_tests "$count" --release
    fi
)

sh tests/consumer.sh "$@"
sh tests/boundaries/run.sh "$@"
sh tests/streams/run.sh "$@"
sh tests/files/run.sh "$@"
if [ "$#" -eq 0 ]; then
    sh tests/boundaries/compat.sh
fi
