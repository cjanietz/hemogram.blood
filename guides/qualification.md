# Conformance and performance

## Reproduce the checks

Prepare the [core cache](development.md#prepare-the-dependency) and [optional collector cache](otlp.md#verify-the-adapter) with Blood 0.0.26. Each verifier stages a fresh workspace and checks its named inventory. The matrix runs the core with both optional packages physically absent and denies network access and reads from the original checkout. The collector verification uses an independent loopback server and exercises an unavailable loopback endpoint.

```sh
export HEMOGRAM_DEPS=/path/to/core-cache
export HEMOGRAM_OTLP_DEPS=/path/to/otlp-cache
sh tests/hardening/run.sh --matrix
sh tests/hardening/run.sh --negative
sh tests/bench/run.sh /tmp/hemogram-bench.csv
```

The [conformance model](../src/conformance_tests.blood) compares guards, explanations, ordered destinations, and approved field values across 256 events. It uses seeds `17`, `907`, `131071`, and `131327`, with 64 events per seed. The generated inputs vary namespaces, levels, rules, channel reselection, repeated properties, and scope depth. The minimized namespace case is a debug event from `shopper` with a `shop` debug override. The minimized privacy case is one info event carrying a private property to a destination with an empty allowlist. Both run in the clean inventory. The negative runner maps `shopper` to `shop` and injects a private field in separate disposable builds. The seeded checks first fail at seed 17, steps 35 and 1, respectively. It also verifies rejection of a missing named test, an injected failure in both sanitizer profiles, a changed lock hash, and a missing optional package.

## Verified inputs and profiles

The local matrix used macOS 27.2.1, arm64, Apple M4 Max, Clang 21.0.0, Blood 0.0.26 `26b18274`, and the bundled store `33f2e756`. It ran debug, release, native ASan, and native UBSan with zero skipped or refused package cases. The memory figures are the maximum resident size reported by the host time utility for an entire verifier invocation, including the compiler and test drivers.

| Component | Named cases per profile | Debug and release peak MiB | ASan peak MiB | UBSan peak MiB |
|---|---:|---:|---:|---:|
| Core | 33 | 629 | 559 | 570 |
| Async worker | 7 | 576 | 578 | 582 |
| OTLP | 8 | 2,000 | 1,813 | 1,954 |

- The core uses Clock, Env, Fs, and Stdio on its package edge and pins only `log` at revision `5e39bf1df33b6f948a10ad29dc8060682bf0233d`. Standalone fixtures verify the public and compiler boundaries, real pipes, pseudoterminals, file rotation and separate process reopen. The file fault fixture reconciles opened and closed handles. The span fixture fills 1,024 tracker slots, closes all admitted spans, and checks reuse.
- The [async package](../adapters/async/package.blood) uses the same lock as the core. The host supplies Scheduler. Controlled workers check capacity, concurrent destinations, flush, cancellation, and shutdown. Queue and in-flight record and byte counters return to zero.
- The [collector workspace and its grants](../adapters/otlp/workspace.blood.example) pin ten first-party inputs in the [optional lock](../adapters/otlp/package.lock). Scripted failures cover transient HTTP responses, deadlines, lost acknowledgements and bounded response reads. Release, ASan and UBSan each ran the loopback fixtures, and their HTTP body counts returned to zero.
- Blood 0.0.25 has a [separate compatibility probe](logging-boundaries.md#compiler-qualification). Its filter fixture passes and its public span tracker is unavailable. TLS peers, external collectors, other operating systems and architectures, and exhaustive scheduler interleavings were outside this matrix.

## Release benchmark

The [raw samples](benchmarks/macos-arm64-blood-0.0.26.csv) use the same toolchain and machine with 48 GiB of RAM and 16 CPU cores. The runner alternates order and executes two warmup processes plus eight measured processes per variant. Each process starts with fresh state. Counts, losses, span pairs, and field values are checked outside the timed interval. The Python runner checks the actual formatted output. The timed interval includes the application loop and destination work, including stream writes into local pipes. It excludes process startup and snapshot checks.

Direct baselines use `std.Log.Null` for the disabled guard, first-party filtering for filtered calls, `log.Ring` for retained records and spans, and `log.Stderr` for text and JSON Lines. The direct application supplies preapproved fields and calls each destination explicitly for fan-out. The routed application performs the equivalent writes with route lookup and field projection. JSON uses stderr in the direct control and stdout in the routed path. The four-caller cases use four scoped jobs. The queued measurement records admission before starting the worker, then total time through flush and join. The queue batches into the same validated memory output. Every measured process reported zero loss. These are local samples with no regression threshold.

Elapsed time divided by total caller operations is in nanoseconds. In the four-caller cases this expresses throughput across jobs. Each cell gives the median and the observed minimum–maximum over eight samples. One span operation opens and closes one span. One fan-out operation delivers eight records.

| Workload | Direct ns/op | Routed ns/op |
|---|---:|---:|
| `disabled` | 0.6 (0.6–0.7) | 4.4 (4.1–5.0) |
| `filtered` | 1.7 (1.7–1.8) | 10.4 (10.2–10.9) |
| `filtered-32` | 1.8 (1.8–2.1) | 220.4 (213.6–267.4) |
| `enabled` | 134.0 (120.4–137.5) | 186.3 (164.4–203.0) |
| `project-24` | 145.0 (140.9–166.9) | 268.4 (260.6–313.2) |
| `project-1024` | 293.3 (271.3–392.2) | 429.5 (403.4–570.7) |
| `project-32-routes` | 118.0 (114.3–159.8) | 400.6 (376.6–440.5) |
| `fanout-8` | 893.2 (815.9–1,326.3) | 1,484.2 (1,392.3–1,658.6) |
| `contended-4` | 409.6 (392.6–473.2) | 389.6 (315.2–415.7) |
| `text` | 1,180.8 (1,145.6–1,263.4) | 1,197.4 (1,105.5–1,422.1) |
| `json` | 1,212.1 (1,107.6–1,279.4) | 1,140.6 (1,097.2–1,842.0) |
| `span-pairs` | 237.6 (235.0–249.8) | 313.7 (304.5–346.7) |
| `queue-1` | 104.5 (103.5–119.6) | 792.7 (780.9–822.1) |
| `queue-4` | 384.0 (320.5–408.5) | 712.0 (672.6–746.0) |

The queue reports separate admission and delivered throughput. The direct control retains the same records synchronously.

| Producers | Median admission ns/record | Median delivered records/s | Delivered records/s range |
|---|---:|---:|---:|
| 1 | 192.9 | 1,261,529 | 1,216,421–1,280,615 |
| 4 | 416.8 | 1,404,639 | 1,340,501–1,486,805 |
