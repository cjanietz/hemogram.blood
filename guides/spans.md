# Spans and correlation

`logger.span(name, fields)` opens an info-level native span on the logger's namespace and channel. End the linear handle under its opening provider. For cleanup on every exit, use Blood's `std.Log.with_span` where the default target fits.

```blood
fn verify_payment() needs { std.Log } {
    let payment = hemogram.logger("shop.payment")
    let outer = payment.span("checkout")
    let inner = payment.child("card").span("verify")
    payment.info("payment validated")
    inner.end_with(.Ok, [])
    payment.info("ready to complete")
    outer.end()
}
```

Events inherit the active span of the current job. Closing an inner span restores the outer context. Explicit context on `std.Log.log` takes precedence. For parentage across jobs, copy the result of `span.context()` and pass it to the child's `std.Log.span_at` call. Keep the span handle itself in the opening job. A child without an explicit parent starts a separate trace.

Open and close use the opening target, level and route policy. The router preserves approved opening `service` and `request_id` values over close-time overrides. Other approved close fields are evaluated at close. The owned record carries IDs, wall timestamp, duration, and status. A completed span additionally exposes `ProjectedRecord.span` with its original wall start, monotonic start, and remote-parent bit.

An excluded span stays inactive. Each router can track up to 1,024 concurrent active spans, and closing releases its slot before any output callback. `hemogram.Stats.refused_spans()` counts capacity refusals. `hemogram.Stats.failed_writes()` counts rejected synchronous writes independently.
