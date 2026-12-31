![Hemogram. Structured logging for Blood.](brand/media/hemogram-banner.webp)

# Hemogram

[![BloodPkg](https://bloodpkg.org/badge/cjanietz/hemogram.blood.svg)](https://bloodpkg.org/pkg/cjanietz/hemogram.blood/)

Structured logging and channel routing for Blood. Send one event to a terminal and a JSON Lines pipeline with a separate field policy for each destination.

## Quickstart

Use the [Blood 0.0.26 toolchain](guides/development.md#prepare-the-toolchain) and prepare the [locked dependency](guides/development.md#prepare-the-dependency). From this checkout or a public source export, run the independent payment example.

```sh
sh tests/streams/run.sh --example both
```

Stderr shows one payment line with the amount and currency. Stdout carries a typed payment record with the duration and a separate audit receipt record. See [the standalone client](examples/payment.blood.example) and [the stream guide](guides/streams.md) for individual output modes and expected records. Run `sh tests/consumer.sh` to check `hemogram.version()` in isolation.

In a Blood workspace, add Hemogram as a member with `package.blood` and `src/`. Declare `Dep { name: "hemogram", caps: [.Clock, .Env, .Fs, .Stdio] }` in the client and grant the same four capabilities to the client package. Prepare the workspace lock with Blood 0.0.26 and confirm it resolves `log` to the revision in [Hemogram's lock](package.lock).

## Project resources

- [Loggers and route plans](guides/routing.md)
- [Spans and correlation](guides/spans.md)
- [Bounded capture and diagnostics](guides/capture.md)
- [Rotating JSON Lines files](guides/files.md)
- [Asynchronous delivery](guides/async-delivery.md)
- [OpenTelemetry over HTTP](guides/otlp.md)
- [Release candidate and troubleshooting](guides/release.md)
- [Developing Hemogram](guides/development.md)
- [Contributing](CONTRIBUTING.md) and [reporting security issues](SECURITY.md)
- [Changelog](CHANGELOG.md) and [MIT license](LICENSE)
- [Artwork and attribution](brand/README.md#sources), [Anton notice](brand/fonts/anton-OFL.txt), and [OpenMono notice](brand/fonts/OpenMono-OFL.txt)
