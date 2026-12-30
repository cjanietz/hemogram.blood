# Changelog

## 0.1.0 release candidate

- Add immutable loggers, namespace filters, named channels, and per-destination field policies over native Blood logging.
- Provide console, JSON Lines, bounded capture and replay, and rotating files with destination statistics.
- Track correlated span lifetimes with original wall times, monotonic durations, parent origin, and bounded admission.
- Add optional bounded async delivery and Protobuf OTLP/HTTP collection with per-signal configuration and delivery accounting.
- Verify Blood 0.0.26 with isolated component builds, deterministic conformance and fault tests, separate native sanitizers, and reproducible release benchmarks.

Hemogram source uses the [MIT license](LICENSE). See the [artwork and font notices](brand/README.md#sources) for the bundled assets.
