# OpenTelemetry over HTTP

Use [the optional OTLP adapter](../adapters/otlp/package.blood) with Blood 0.0.26 and [the async worker](async-delivery.md). Add the three packages as sibling workspace members using the [example workspace](../adapters/otlp/workspace.blood.example). The OTLP [lock](../adapters/otlp/package.lock) pins its first-party inputs. Its workspace grants cover the optional HTTP transport. The synchronous package uses its own [manifest and lock](logging-boundaries.md).

## Configure and run

Construct `hemogram_otlp.Config.new(resource, logs, traces)` with an explicit `otel.Resource` and two `otel.http.Config` values. Endpoints, credentials, response bounds, timeouts, compression, and retry settings are supplied per signal. `Config.from_env(resource)` reads Blood's `OTEL_EXPORTER_OTLP_LOGS_*` and `OTEL_EXPORTER_OTLP_TRACES_*` overrides and the generic `OTEL_EXPORTER_OTLP_*` fallback. Both signals use Protobuf. Unsupported protocols and invalid signal configuration fail before dispatch, with errors naming only the signal or unsupported protocol.

Choose an HTTP client whose network policy permits the collector endpoint. The [loopback payment client](../tests/otlp/payment.blood.example) permits local plain HTTP for the test. In the host, bind `hemogram_async.Queued(name, queue)`, then `hemogram_otlp.CompletedOnly(name)`, then the router. Bind `hemogram_otlp.Collector(config)` under the HTTP client and use it as the worker's transport. Start one worker for the queue. Stop and join it before closing the queue or releasing the client.

The collector sends event records as logs and span completions as traces. It uses the original event and span timestamps, trace and span identifiers, and approved attributes from that destination. A span begin is omitted from the collector queue. Other destinations see their own views. Routing metadata has priority for `log.target`, `log.level`, and `log.duration_ns`. Nonnegative unsigned values through signed 64-bit maximum use OTLP integers. Larger values are decimal strings. Non-finite floats remain Protobuf doubles. Negative wall-clock timestamps map to zero. Span status preserves the code and sends no extra status text.

## Interpret delivery

Queue admission acknowledges ownership in memory. Inspect `Queue.stats()` for admission, in-flight work, abandonment, and terminal delivery counters. `hemogram_otlp.ExportStats.snapshot()` adds per-signal attempts, retries, last status, partial responses, and uncertain attempts. Endpoints, request headers and returned text are excluded from these counters.

The worker makes up to one attempt plus the configured retries. It retries supported transient HTTP responses and transport failures within the budget. It uses an integer `Retry-After` delay when present, capped at the configured maximum backoff. Successful partial responses account for rejected records without resending the batch. A lost acknowledgement can result in duplicate records on retry. Malformed or oversized successful responses leave their acknowledgement uncertain. Report an unfinished flush using the queue result. An HTTP operation that started before shutdown was requested can still take its configured timeout to return. The worker limits further attempts and waits against the shutdown deadline.

Keep client diagnostics on a separate destination. The queue also rejects recursive admissions made by its own worker.

## Verify the adapter

Prepare the [pinned compiler](development.md#prepare-the-toolchain). Prepare the optional package cache before running deterministic tests and the local loopback peer.

```sh
sh tests/otlp/run.sh --prepare /path/to/otlp-cache
export HEMOGRAM_OTLP_DEPS=/path/to/otlp-cache
sh tests/otlp/run.sh
sh tests/otlp/run.sh --asan
sh tests/otlp/run.sh --ubsan
```

The Python standard-library receiver independently decodes one correlated log and completed span. It also checks client shutdown with a local collector unavailable. The [core verification](development.md#verify-the-package) stages only the synchronous package and its own inputs.
