# Source this from the test runners after changing to the checkout root.
umask 077
input_cache=${HEMOGRAM_DEPS:-${BLOOD_PKG_CACHE:-$HOME/.cache/blood/v1/pkgs}}
input_cache=$(cd "$input_cache" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
trap 'exit 1' HUP INT TERM
work=$(cd "$work" && pwd -P)
mkdir -p "$work/home" "$work/cache/pkgs" "$work/tmp" "$work/source"

if ! grep -Eq '^[[:space:]]*version:[[:space:]]*"0\.1\.0"[[:space:]]*$' package.blood; then
    echo 'Expected Hemogram package version 0.1.0.' >&2
    exit 1
fi
log_hash=${log_hash:-1c0b98a9c6a78c442d0e8a153a84176d2f0174716b1ffa7a802e1f687e7e05f6}
official_mirror=a948e0a4bcb56f2d5d34c30dcbf9486f04fd9b066d1fc6bfe72ab50f6a1551a6.git
if [ ! -d "$input_cache/$log_hash" ] || [ ! -d "$input_cache/git/$official_mirror" ]; then
    echo 'Missing the prepared log package. See guides/development.md.' >&2
    exit 1
fi
cp -R "$input_cache/$log_hash" "$work/cache/pkgs/"
mkdir "$work/cache/pkgs/git"
cp -R "$input_cache/git/$official_mirror" "$work/cache/pkgs/git/"

unset BLOOD_TOOLCHAIN_ACTIVE BLOOD_STD_STORE BLOOD_DB BLOOD_OBJ_CACHE
unset BLOOD_PKG_OFFICIAL_REPO BLOOD_TOOLCHAIN_REPO BLOOD_PKG_ALLOW_LOCAL
export HOME="$work/home" XDG_CONFIG_HOME="$work/home/.config"
export BLOOD_CACHE_DIR="$work/cache/blood" XDG_CACHE_HOME="$work/cache/xdg"
export BLOOD_PKG_CACHE="$work/cache/pkgs" TMPDIR="$work/tmp"
export BLOOD_TOOLCHAIN=local BLOOD_TOOLCHAIN_AUTO=0 BLOOD_OFFLINE=1 BLOOD_NO_VERDICT_CACHE=1

run_blood_tests() {
    expected_count=$1
    shift
    if ! result=$(blood --frozen test "$@" 2>&1); then
        printf '%s\n' "$result" >&2
        return 1
    fi
    printf '%s\n' "$result"
    printf '%s\n' "$result" | grep -Fxq \
        "ok listed=0 picked=$expected_count executed=$expected_count passed=$expected_count failed=0 skipped=0 refused=0"
}
