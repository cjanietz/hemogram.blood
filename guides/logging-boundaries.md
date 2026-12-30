# Logging package boundaries

## Compiler qualification

The standalone logging contract uses Blood 0.0.26 (`26b18274`), bundled standard store `33f2e756`, and the [pinned `log` package](../package.lock). Blood 0.0.25 uses a separate bundled store (`e480e909`) and [probe lock](../tests/boundaries/compat/package.lock). Its public filter works. The standalone span router requires `log.SpanTracker`, which is unavailable on 0.0.25.

From a checkout with the prepared 0.0.26 inputs, run the external payment, direct-log, filter, tracker, and router probes.

```sh
sh tests/boundaries/run.sh
sh tests/boundaries/compat.sh
```

To reproduce the 0.0.25 result, install the older toolchain and prepare its separate cache in a temporary directory. Run this from the checkout root.

```sh
(
    set -eu
    checkout=$PWD
    compat=$(mktemp -d "${TMPDIR:-/tmp}/hemogram-compat.XXXXXXXX")
    trap 'rm -rf -- "$compat"' EXIT
    trap 'exit 1' HUP INT TERM
    sh tests/toolchain.sh --compat install "$compat/toolchain"
    export PATH="$compat/toolchain:$PATH" HEMOGRAM_DEPS="$compat/cache"
    mkdir "$compat/source"
    cp package.blood "$compat/source/"
    cp tests/boundaries/compat/package.lock "$compat/source/package.lock"
    cp -R src "$compat/source/"
    cd "$compat/source"
    BLOOD_TOOLCHAIN=local BLOOD_TOOLCHAIN_AUTO=0 BLOOD_PKG_CACHE="$HEMOGRAM_DEPS" blood pkg fetch
    cd "$checkout"
    sh tests/boundaries/compat.sh --compat
)
```

## Capability grants

The synchronous package uses `.Clock`, `.Env`, `.Fs`, and `.Stdio` on both the client-to-Hemogram and Hemogram-to-`log` edges. Functions emitting an event declare `needs { std.Log }`. The separate [direct-log fixture](../tests/boundaries/direct_log.blood.example) exercises `Filter.Spec` and `With` against the same locked `log`. The [standalone payment fixture](../tests/boundaries/payment.blood.example) declares only Hemogram as a dependency.

## Ownership and delivery

The [ownership fixtures](../tests/boundaries/ownership.blood.example) exercise named compiler rejections for escaping field views, returning a borrowed record as an owned result, missing output wiring, dropping a live span, and capturing a pinned span in a fork. Keep the span under its opening provider and close it on every exit. Copy its `SpanContext` before handing correlation to a child job. The scheduler capability is declared by the separate ownership fixture.

A synchronous callback can read a projected `log.OwnedRecord` for the duration of the call. A retaining callback explicitly clones that projected data. The completed-span record also needs its original wall start time and remote-parent origin. The [boundary fixture](../tests/boundaries/probe/router.blood.example) carries both alongside the record, with its independent monotonic start for duration. Downstream adapters consume this envelope without re-emitting a log or reopening a span.

| Destination | Public interface |
|---|---|
| Text and JSON Lines | `log.push_text` and `log.push_jsonl` format an existing owned record and preserve its timestamp. |
| Memory | A host-owned buffer retains the approved record. `log.Ring` wraps raw `std.Log` calls, so it can observe fields before routing. |
| File | `log.File` also wraps `std.Log` and has no projected record append operation. Encode each line and append it through `std.sys.Fs`. |
| Collector | `otel.http.Exporter.export_logs` and `export_spans` consume explicit payloads. Map them from the projected record and span metadata in the optional adapter. `otel.http.LogSink` wraps raw `std.Log` calls. |
