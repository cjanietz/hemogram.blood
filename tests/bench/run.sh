#!/bin/sh
set -eu
[ "$#" -le 1 ] || { echo 'Usage: sh tests/bench/run.sh [CSV]' >&2; exit 2; }
csv=${1:-/dev/stdout}
case "$csv" in /*) ;; *) csv=$PWD/$csv ;; esac
cd "$(dirname "$0")/../.."
root=$PWD
sh tests/toolchain.sh check >&2
. ./tests/environment.sh

cd "$work/source"
mkdir hemogram hemogram_async hemogram_bench
cp "$root/package.blood" hemogram/
cp -R "$root/src" hemogram/
cp "$root/package.lock" .
cp "$root/adapters/async/package.blood" hemogram_async/
cp -R "$root/adapters/async/src" hemogram_async/
cp "$root/tests/bench/logging.blood.example" hemogram_bench/main.blood
cat > workspace.blood <<'WORKSPACE'
Workspace { members: ["hemogram", "hemogram_async", "hemogram_bench"] }
WORKSPACE
cat > hemogram_bench/package.blood <<'PACKAGE'
Package {
    name: "hemogram_bench"
    caps: [.Clock, .Env, .Fs, .Net, .Process, .Random, .Scheduler, .Stdio]
    deps: [
        Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] },
        Dep { name: "hemogram_async", caps: [.Clock, .Env, .Fs, .Stdio] },
        Dep { name: "log", source: .Blood, caps: [.Clock, .Env, .Fs, .Stdio] }
    ]
}
PACKAGE
blood pkg fetch --offline >&2
cmp "$root/package.lock" package.lock
blood --frozen build hemogram_bench.main --release -o "$work/benchmark" >&2
python3 "$root/tests/bench/sample.py" "$work/benchmark" > "$csv"
