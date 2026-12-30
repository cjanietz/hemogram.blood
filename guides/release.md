# Hemogram 0.1.0 release candidate

## Install and verify

Use the [standalone payment quickstart](../README.md#quickstart) to check the package from a fresh source export. It uses only the pinned core manifest and lock. An application can add Hemogram as a workspace member and then link a destination by name before binding the router. See the [package boundaries](logging-boundaries.md#capability-grants) for grants and the [routing guide](routing.md) for channel policy.

| Component | Qualification entry point | Coverage |
|---|---|---|
| Synchronous package | `sh tests/verify.sh` | Native events, field projection, spans, console, JSON Lines, bounded memory, and rotating files with Blood 0.0.26 on macOS arm64. |
| Async worker | `sh tests/async/run.sh` | Bounded admission, one worker per destination, prefix flush, and deadline shutdown. |
| OTLP/HTTP | `sh tests/otlp/run.sh` | Optional Protobuf logs and completed spans with a local collector or scripted client. |
| Blood 0.0.25 compatibility probe | `sh tests/boundaries/compat.sh --compat` | Independent filter control and the public span tracker boundary. The release requires 0.0.26. |

Each supported component has separate native ASan and UBSan profiles. See [conformance and performance](qualification.md) for test counts, local coverage, and the isolated matrix. Hosted CI has no recorded run for this candidate.

## Diagnose an event that went missing

Run the payment example with a scoped console override and inspect its route decisions.

```sh
BLOOD_LOG='error,shop.payment=debug' sh tests/streams/run.sh --example both
BLOOD_LOG='error,shop.payment=debug' sh tests/streams/run.sh --example explain debug
```

Check the channel, target spelling, matching minimum level, and the destination's allowed keys. Use the same logger and level with `Plan.explain` in your application. A configuration error while binding the router can mean the named output lacks a provider. The router's failed-write statistics count destination refusals. An event filtered before delivery produces no failed write.

For a span, check that its opening passed the relevant route and completed under the same provider. A full tracker refuses new lifetimes until a slot is freed. See [spans and correlation](spans.md) for clock, identity, and scope rules.

## Interpret stored and delivered records

A capture buffer can evict older records. A file can rotate, retire earlier segments, or refuse a write after a partial error. Check the per-destination counters and [file restart guidance](files.md) before assuming every accepted record remains available.

Async admission acknowledges an in-memory copy. Flush and join report delivered, failed, rejected, ambiguous, and abandoned records. A lost collector acknowledgement can lead to duplicates on retry. An audit channel isolates field policy and destination routing. Audit delivery is best effort. If an application requires a durable receipt, it needs an acknowledgement and storage contract appropriate to that workflow.

The JSON Lines [field contract](streams.md#json-field-types-and-delivery-failures) includes exact signed and unsigned integers and a trusted channel property. Route allowlists determine which application fields appear. To migrate a raw `std.Log` provider, keep the native call sites and bind `hemogram.Router` around them. Review each route's fields before using a new destination. A first-party raw log wrapper can see unprojected inputs if it is installed outside the destination boundary.

## Reproduce the local release qualification

Prepare the core and OTLP dependency caches and the [separate 0.0.25 compatibility inputs](logging-boundaries.md#compiler-qualification). From the repository, export the candidate tree into a fresh directory. Set `HEMOGRAM_DEPS` and `HEMOGRAM_OTLP_DEPS` to the prepared 0.0.26 caches. Set `COMPAT_TOOLCHAIN` and `COMPAT_CACHE` to the absolute paths for the 0.0.25 binary directory and cache.

```sh
candidate=$(git rev-parse 'HEAD^{tree}')
qualification=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-release.XXXXXXXX")
mkdir "$qualification/source"
git archive "$candidate" | tar -xf - -C "$qualification/source"
python3 "$qualification/source/tests/release/check.py" "$candidate" "$qualification/evidence" \
    --compat-toolchain "$COMPAT_TOOLCHAIN" --compat-cache "$COMPAT_CACHE"
python3 "$qualification/source/tests/release/check.py" "$candidate" "$qualification/evidence" --verify
```

The evidence directory holds exact input hashes, command logs, benchmark samples, and the 53 acceptance family references. Keep it alongside the export. Verification detects changed source files, missing results, and modified receipts.
