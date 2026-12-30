# Loggers and route plans

Create a logger for a stable namespace, then derive narrower names or select a channel. Each operation returns a new logger. `.trace`, `.debug`, `.info`, `.warn`, and `.error` accept a message and optional typed `std.log.Field` values. Place work needed only for a log inside an enabled guard.

```blood
fn inspect_payment() needs { std.Log } {
    let payment = hemogram.logger("shop").child("payment")
    if payment.enabled(.Debug) {
        payment.debug("Payment details", [.Uint("amount_cents", 925)])
    }
    payment.on("audit").info("Receipt issued", [.Str("receipt_id", "rc_51")])
}
```

Callers declare `needs { std.Log }`. Blood's `std.Log.Null` provider disables all levels.

## Targets and channels

Plain native targets use `app`, including the empty shorthand used by `std.Log.info`. A raw `@channel/source` target selects that channel. The first slash separates the header from the source, which can be empty. Use `hemogram.logger("@audit/checkout")` to keep that entire string as a literal source on `app`. An empty or malformed channel header matches no route. Channel names are case-sensitive and cannot contain a slash.

## Explain a route decision

A plan contains an ordered list of routes. Each associates a channel with a named destination and can customize its minimum level and approved property keys. Defaults are the `app` channel, info level, and an empty allowlist. You can use one destination in different channels or multiple destinations in one channel. Identical channel and destination pairs, empty names, slashes in channel names, and repeated, empty, or reserved `channel` allowlist keys are rejected.

```blood
let plan = hemogram.Plan.new([
    hemogram.Route { sink: "console", keep: ["amount_cents"] },
    hemogram.Route { sink: "receipts", channel: "audit", keep: ["receipt_id"] }
])?
let reasons = plan.explain(hemogram.logger("shop.payment"), .Info)
```

The first entry reports `Send`, an info minimum, and `amount_cents`. The second reports `OtherChannel` with no minimum or keys. `BelowLevel` reports the effective minimum with no keys. Explain a hypothetical event without preparing fields or opening an output.

Custom `Route.filter` values use Blood's `log.Filter.Spec`. Matching selects the longest case-sensitive prefix ending at the target or before `.`, `/`, or `:`. Later rules win equal-length ties. For example, `shop.payment=debug` includes `shop.payment.card` and excludes `shop.payments`.

## Bind a host output

Provide a shareable `hemogram.Output` before `hemogram.Router(plan)`. Its `supports(sink)` operation advertises each bound name. The router reports `UnknownSink` before entering the body when any route names an unavailable destination. A `write(sink, projected)` callback sees a borrowed `hemogram.ProjectedRecord`. Clone it explicitly when retaining it beyond the callback.

The ordered fields begin with the router's `channel`. Present allowlisted keys follow in the configured order. Scoped `log.With` properties preserve the first `service` and `request_id`. Other allowed keys keep their last values. The timestamp, message, target, level, and explicit span context are shared by all routed views. Keep sensitive data out of messages and targets because those are included in every matching view.

Return `false` when a synchronous write fails. The router adds one to `hemogram.Stats.failed_writes()` and continues to later destinations. Report output failures outside the same logging chain. The router currently returns inactive span handles. Explicit context attached to an event remains available to outputs.

For an access summary, choose a separate channel and allow only the request ID, method, route template, response status, and duration. Emit the summary and application event in the same trusted request scope. The [access test](../src/router_tests.blood) exercises this pattern with a synthetic request.
