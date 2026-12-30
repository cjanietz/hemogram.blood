#!/bin/sh
set -eu
umask 077
example=false
if [ "${1:-}" = --example ]; then
    example=true
    shift
    [ "$#" -ge 1 ] || { echo 'Pass a directory for the example.' >&2; exit 2; }
    case "$1" in /*) directory=$1 ;; *) directory=$PWD/$1 ;; esac
    shift
    set -- "$directory" "$@"
else
    case "$#:${1:-}" in
        0:|1:--asan|1:--ubsan) ;;
        *) echo 'Usage: sh tests/files/run.sh [--asan|--ubsan|--example DIRECTORY [MESSAGE]]' >&2; exit 2 ;;
    esac
fi
cd "$(dirname "$0")/../.."
root=$PWD
. ./tests/environment.sh

cd "$work/source"
mkdir hemogram files_client
cp "$root/package.blood" hemogram/
cp -R "$root/src" hemogram/
cp "$root/package.lock" .
cp "$root/examples/files.blood.example" files_client/main.blood
cat > workspace.blood <<'EOF'
Workspace { members: ["hemogram", "files_client"] }
EOF
cat > files_client/package.blood <<'EOF'
Package {
    name: "files_client"
    caps: [.Clock, .Env, .Fs, .Stdio]
    deps: [Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] }]
}
EOF

if [ "$example" = true ]; then
    if ! blood pkg fetch --offline > "$work/setup.log" 2>&1 ||
        ! blood --frozen build files_client.main -o "$work/example" >> "$work/setup.log" 2>&1; then
        cat "$work/setup.log" >&2
        exit 1
    fi
    "$work/example" "$@"
    exit
fi

blood pkg fetch --offline
blood --frozen check

run_file_cases() {
    blood --frozen build files_client.main "$@" -o "$work/example"
    python3 "$root/tests/files/check.py" "$work/example"
}

if [ "$#" -eq 1 ]; then
    export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
    run_file_cases --dev "$1"
else
    run_file_cases --dev
    run_file_cases --release
fi
