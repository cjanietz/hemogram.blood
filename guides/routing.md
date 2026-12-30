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
