# Developing Hemogram

## Prepare the toolchain

Use macOS arm64, Clang 16 or newer, Git, and a POSIX shell. Install the Xcode command line tools for the native compiler and SDK. The stream verifier also uses Python 3.9 or newer. The primary qualification uses [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26) and its bundled standard store.

```sh
HEMOGRAM_TOOLS=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-tools.XXXXXXXX")
sh tests/toolchain.sh install "$HEMOGRAM_TOOLS/blood-0.0.26"
export PATH="$HEMOGRAM_TOOLS/blood-0.0.26:$PATH"
sh tests/toolchain.sh check
```

To prepare without downloading, pass the path to the release archive as the final argument to `install`.

## Prepare the dependency

Use an external package cache. This is the step that may fetch over the network. The compiler verifies the package against the reviewed lock.

```sh
export HEMOGRAM_DEPS=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-deps.XXXXXXXX")
BLOOD_TOOLCHAIN=local BLOOD_TOOLCHAIN_AUTO=0 BLOOD_PKG_CACHE="$HEMOGRAM_DEPS" blood pkg fetch
```

The example and verifier copy the locked dependency and its mirror into private temporary caches. Keep `HEMOGRAM_DEPS` set to the prepared cache during verification. With no explicit setting they use `BLOOD_PKG_CACHE`, then the standard Blood cache at `~/.cache/blood/v1/pkgs`.

## Verify the package

Run the same verifier used by CI. It checks the compiler and paired store, runs frozen check and lint, and runs an exact test inventory in debug and release. It also runs the independent example. The two sanitizer commands each use a separate native test run.

```sh
sh tests/verify.sh
sh tests/verify.sh --asan
sh tests/verify.sh --ubsan
```

The [logging boundary guide](logging-boundaries.md) records the verified compiler behavior and the separate compatibility probes. The [conformance and performance guide](qualification.md) records the component matrix and release benchmarks.

## Checkout-local planning exclusions

Run this from any directory in the checkout before staging files. Repeat it in each clone that contains local plans.

```sh
(
    set -eu
    cd "$(git rev-parse --show-toplevel)"
    exclude=$(git rev-parse --git-path info/exclude)
    mkdir -p "$(dirname "$exclude")"
    touch "$exclude"
    while IFS= read -r rule; do
        if ! grep -Fxq -- "$rule" "$exclude"; then
            if [ -s "$exclude" ] && [ "$(tail -c 1 "$exclude" | wc -l)" -eq 0 ]; then
                printf '\n' >> "$exclude"
            fi
            printf '%s\n' "$rule" >> "$exclude"
        fi
    done <<'RULES'
/MILESTONES.md
/docs/
/openspec/
/.openspec/
/.agents/skills/openspec-*/
/.codex/skills/openspec-*/
/.claude/skills/openspec-*/
/.claude/commands/opsx/
/.github/prompts/opsx-*
RULES
)
```

Inspect the matching rule and its source. Review the tracked and staged lists independently for private entries. An already staged path appears even if the exclusion now matches it.

```sh
git check-ignore -v --no-index -- MILESTONES.md docs/acceptance.md openspec/config.yaml
git ls-files
git diff --cached --name-only
```
