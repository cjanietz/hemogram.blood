![Hemogram. Structured logging for Blood.](brand/media/hemogram-banner.webp)

# Hemogram

Structured logging and channel routing for Blood. The foundation package exposes `hemogram.version()` for checking an installation.

## Quickstart

Use the [Blood 0.0.26 toolchain](guides/development.md#prepare-the-toolchain) and prepare the [locked dependency](guides/development.md#prepare-the-dependency). From this checkout or a public source export, run the independent example.

```sh
sh tests/consumer.sh
```

The [client](examples/basic.blood.example) imports Hemogram, compares `hemogram.version()` to `0.1.0`, and reports one passed test.

```text
ok listed=0 picked=1 executed=1 passed=1 failed=0 skipped=0 refused=0
```

In a Blood workspace, add Hemogram as a member with `package.blood` and `src/`. Declare `Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] }` in the client and grant the same four capabilities to the client package. Prepare the workspace lock with Blood 0.0.26 and confirm it resolves `log` to the revision in [Hemogram's lock](package.lock).

## Project resources

- [Loggers and route plans](guides/routing.md)
- [Developing Hemogram](guides/development.md)
- [Contributing](CONTRIBUTING.md) and [reporting security issues](SECURITY.md)
- [Changelog](CHANGELOG.md)
- [Artwork and attribution](brand/README.md#sources), [Anton notice](brand/fonts/anton-OFL.txt), and [OpenMono notice](brand/fonts/OpenMono-OFL.txt)
