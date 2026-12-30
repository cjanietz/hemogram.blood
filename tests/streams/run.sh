#!/bin/sh
set -eu
example=false
if [ "${1:-}" = --example ]; then
    example=true
    shift
else
    case "$#:${1:-}" in
        0:|1:--asan|1:--ubsan) ;;
        *) echo 'Usage: sh tests/streams/run.sh [--asan|--ubsan|--example MODE]' >&2; exit 2 ;;
    esac
fi
cd "$(dirname "$0")/../.."
root=$PWD
. ./tests/environment.sh

cd "$work/source"
mkdir hemogram payment
cp "$root/package.blood" hemogram/
cp -R "$root/src" hemogram/
cp "$root/package.lock" .
cp "$root/examples/payment.blood.example" payment/main.blood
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

if [ "$example" = true ]; then
    if ! blood pkg fetch --offline > "$work/setup.log" 2>&1 ||
        ! blood --frozen build payment.main -o "$work/payment" >> "$work/setup.log" 2>&1; then
        cat "$work/setup.log" >&2
        exit 1
    fi
    "$work/payment" "$@"
    exit
fi

mkdir stream_probe
cp "$root/tests/streams/probe.blood.example" stream_probe/probe.blood
cat > workspace.blood <<'EOF'
Workspace { members: ["hemogram", "payment", "stream_probe"] }
EOF
cat > stream_probe/package.blood <<'EOF'
Package {
    name: "stream_probe"
    caps: [.Clock, .Env, .Fs, .Stdio, .Scheduler]
    deps: [Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] }]
}
EOF
blood pkg fetch --offline
blood --frozen check

run_stream_cases() {
    blood --frozen build stream_probe.main "$@" -o "$work/stream_probe"
    blood --frozen build payment.main "$@" -o "$work/payment"
    python3 "$root/tests/streams/check.py" "$work/stream_probe" "$work/payment"
}

if [ "$#" -eq 1 ]; then
    export ASAN_OPTIONS=halt_on_error=1 UBSAN_OPTIONS=halt_on_error=1
    run_stream_cases --dev "$1"
else
    run_stream_cases --dev
    run_stream_cases --release
fi
