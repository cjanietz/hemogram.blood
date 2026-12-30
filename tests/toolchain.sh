#!/bin/sh
set -eu

if [ "${1:-}" = --compat ]; then
    shift
    release=0.0.25
    archive_sha=d480f13c805a11a829297fd5dcc9cb0cef71fbcbbacae87725dd3edaabdbe566
    binary_sha=50913458f1b8177e8a094bb49efec55f5c7d13c6fedd06feef828207a2eba1c6
    store_sha=ec7992c5dc738493bd6a5e23d82da63645cf621a8634bfd6c4d57615edd0e84c
    banner='blood 0.0.25 (store vintage #e480e909)'
else
    release=0.0.26
    archive_sha=d057a989731a975d68da322a5cee546b72dff5a0553ae9a7df0bf3cdbe2bf028
    binary_sha=24396022cdd65d8bbf61c8f4d4e3e091847107a4add767a15f679929cf5aef7b
    store_sha=c30f7b6f7afea9e9391b97c34fe57943b6229eb311d0a2fc84a59b415f92c873
    banner='blood 0.0.26 (#26b18274, store vintage #33f2e756)'
fi
asset=blood-$release-macos-arm64.tar.gz

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

verify_sha() {
    [ -f "$1" ] && [ ! -L "$1" ] || fail "Missing or linked file: $1"
    digest=$(shasum -a 256 < "$1")
    [ "${digest%% *}" = "$2" ] || fail "Incorrect SHA-256: $1"
}

check_toolchain() (
    [ -x "$1" ] || fail "Blood executable is unavailable: $1"
    binary=$(realpath "$1")
    verify_sha "$binary" "$binary_sha"
    verify_sha "$(dirname "$binary")/std-store/sysroot.k2" "$store_sha"
    unset BLOOD_TOOLCHAIN_ACTIVE BLOOD_STD_STORE BLOOD_DB
    export BLOOD_TOOLCHAIN=local BLOOD_TOOLCHAIN_AUTO=0 BLOOD_OFFLINE=1
    version=$("$binary" --version)
    [ "$version" = "$banner" ] || fail "Unexpected Blood compiler or store: $version"
    printf '%s\n' "$version"
)

[ "$(uname -s):$(uname -m)" = Darwin:arm64 ] || fail 'Expected macOS arm64.'
clang_banner=$(clang --version) || fail 'Clang is required.'
clang_major=$(printf '%s\n' "$clang_banner" | sed -n '1s/.*clang version \([0-9][0-9]*\)\..*/\1/p')
[ -n "$clang_major" ] && [ "$clang_major" -ge 16 ] || fail 'Clang 16 or newer is required.'

usage='Usage: sh tests/toolchain.sh [--compat] check | install DIRECTORY [ARCHIVE]'
case "${1:-}" in
    check)
        [ "$#" -eq 1 ] || fail "$usage"
        binary=$(command -v blood) || fail 'Put the pinned Blood executable on PATH.'
        check_toolchain "$binary"
        ;;
    install)
        [ "$#" -ge 2 ] && [ "$#" -le 3 ] || fail "$usage"
        target=$2
        [ ! -e "$target" ] && [ ! -L "$target" ] || fail "Install directory already exists: $target"
        umask 077
        download=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-toolchain.XXXXXXXX")
        installed=
        trap 'rm -rf -- "$download"; if [ -n "$installed" ]; then rm -rf -- "$installed"; fi' EXIT
        trap 'exit 1' HUP INT TERM
        archive=${3:-"$download/$asset"}
        if [ "$#" -eq 2 ]; then
            curl -fsSL --retry 3 -o "$archive" "https://github.com/anomalyco/blood/releases/download/v$release/$asset"
        fi
        verify_sha "$archive" "$archive_sha"
        mkdir -- "$target"
        installed=$target
        tar -xzf "$archive" -C "$target"
        check_toolchain "$target/blood"
        installed=
        ;;
    *) fail "$usage" ;;
esac
