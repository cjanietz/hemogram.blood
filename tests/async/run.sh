#!/bin/sh
set -eu
case "$#:${1:-}" in
    0:|1:--asan|1:--ubsan) ;;
    *) echo 'Usage: sh tests/async/run.sh [--asan|--ubsan]' >&2; exit 2 ;;
esac
cd "$(dirname "$0")/../.."
root=$PWD
sh tests/toolchain.sh check
. ./tests/environment.sh

cd "$work/source"
mkdir hemogram hemogram_async
cp "$root/package.blood" hemogram/
cp -R "$root/src" hemogram/
cp "$root/package.lock" .
cp "$root/adapters/async/package.blood" hemogram_async/
cp -R "$root/adapters/async/src" hemogram_async/
cat > workspace.blood <<'EOF'
Workspace { members: ["hemogram", "hemogram_async"] }
EOF
blood pkg fetch --offline
blood --frozen check
blood --frozen lint hemogram_async

listing=$(blood --frozen test hemogram_async --list)
actual=$(printf '%s\n' "$listing" | sed -n 's/ (depth [0-9][0-9]*, [^)]*)\( native\)\{0,1\}$//p' | LC_ALL=C sort)
if [ -z "$actual" ] || [ "$actual" != "$(cat "$root/tests/async/inventory.txt")" ]; then
    echo 'Async tests differ from tests/async/inventory.txt.' >&2
    printf '%s\n' "$listing" >&2
    exit 1
fi
count=$(wc -l < "$root/tests/async/inventory.txt" | tr -d '[:space:]')
if [ "$#" -eq 1 ]; then
    export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
    run_blood_tests "$count" hemogram_async --dev "$1" --engine native
else
    run_blood_tests "$count" hemogram_async --dev
    run_blood_tests "$count" hemogram_async --release
fi
