#!/bin/sh
set -eu
case "$#:${1:-}" in
    0:|1:--asan|1:--ubsan) ;;
    *) echo 'Usage: sh tests/consumer.sh [--asan|--ubsan]' >&2; exit 2 ;;
esac
cd "$(dirname "$0")/.."
. ./tests/environment.sh

mkdir -p "$work/source/hemogram/src" "$work/source/client"
cp package.blood "$work/source/hemogram/"
cp src/lib.blood "$work/source/hemogram/src/"
cp package.lock "$work/source/"
cp examples/basic.blood.example "$work/source/client/version_tests.blood"
cat > "$work/source/workspace.blood" <<'EOF'
Workspace { members: ["hemogram", "client"] }
EOF
cat > "$work/source/client/package.blood" <<'EOF'
Package {
    name: "client"
    caps: [.Clock, .Env, .Fs, .Stdio]
    deps: [Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] }]
}
EOF

cd "$work/source"
blood pkg fetch --offline
blood --frozen check
if [ "$#" -eq 1 ]; then
    export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
    set -- "$1" --engine native
fi
run_blood_tests 1 client -k 'hemogram consumer version' --exact "$@"
