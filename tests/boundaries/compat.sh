#!/bin/sh
set -eu
case "$#:${1:-}" in
    0:|1:--compat) ;;
    *) echo 'Usage: sh tests/boundaries/compat.sh [--compat]' >&2; exit 2 ;;
esac
cd "$(dirname "$0")/../.."
root=$PWD
fixtures=$root/tests/boundaries
sh tests/toolchain.sh "$@" check
lock=$root/package.lock
if [ "$#" -eq 1 ]; then
    lock=$fixtures/compat/package.lock
    log_hash=ae4b7eb66c333cbab41afb6a0328b5768b1fd22eb0fc6182343ce7347b1da100
fi
. ./tests/environment.sh

cd "$work/source"
mkdir src
cp "$root/package.blood" .
cp "$lock" package.lock
cp "$fixtures/compat/filter_tests.blood.example" src/filter_tests.blood
blood pkg fetch --offline
cmp "$lock" package.lock
blood --frozen check
run_blood_tests 1 --dev
run_blood_tests 1 --release

check_tracker_boundary() {
    if result=$(blood --frozen check 2>&1) ||
        ! printf '%s\n' "$result" | grep 'unbound_name' | grep -q 'SpanTracker'; then
        printf 'Expected the compiler to reject public log.SpanTracker.\n%s\n' "$result" >&2
        return 1
    fi
    printf '%s\n' "$result" | grep 'unbound_name' | grep 'SpanTracker' | sed -n '1p'
}

cp "$fixtures/compat/tracker.blood.example" src/compat_tracker.blood
if [ "$#" -eq 1 ]; then
    check_tracker_boundary
else
    blood --frozen check
fi
rm src/compat_tracker.blood

for path in "$fixtures/probe/"*.blood.example; do
    name=${path##*/}
    cp "$path" "src/${name%.example}"
done
if [ "$#" -eq 1 ]; then
    check_tracker_boundary
else
    blood --frozen check
fi
