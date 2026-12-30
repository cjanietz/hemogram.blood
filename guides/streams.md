# Console and JSON Lines

Run the [standalone Blood payment client](../examples/payment.blood.example) with the pinned compiler and prepared dependency. Hemogram is its only direct dependency. [Preparation instructions](development.md)

```sh
sh tests/streams/run.sh --example both
sh tests/streams/run.sh --example console
sh tests/streams/run.sh --example json
sh tests/streams/run.sh --example explain debug
```

`both` sends `Payment captured` to stderr with the amount and currency. Stdout receives two JSON Lines records, with a timestamp for each event. This example uses a representative timestamp.

```jsonl
{"ts":"2026-12-30T14:00:00Z","level":"info","kind":"event","target":"shop.payment","msg":"Payment captured","fields":{"channel":"app","amount_cents":925,"currency":"EUR","duration_ms":41}}
{"ts":"2026-12-30T14:00:00Z","level":"info","kind":"event","target":"shop.payment","msg":"Receipt issued","fields":{"channel":"audit","receipt_id":"rc_51"}}
```

`console` leaves stdout free. `json` leaves stderr free. `data` uses console logging alongside an application result on stdout, `payment-result=accepted`. `explain` writes an explanation without binding the stream outputs.

## Configure color and console filters

Use `hemogram.use_color(.Auto)` once when configuring `Streams`. Auto applies color only on terminal stderr when `NO_COLOR` is unset or empty and `TERM` differs from `dumb`. `.Always` and `.Never` choose explicit behavior. Only the text level is colored. Both formats escape control characters in user-provided strings.

The host reads `BLOOD_LOG` once. When unset, the payment host retains its configured info default and debug override for `shop.payment`. When present, it replaces the console policy using Blood's filter parser. Empty, unrecognized, and namespace-only directives retain Blood's default info level for targets without a valid matching rule. The JSON and audit routes retain their policies.

```sh
BLOOD_LOG='warn,shop.payment.gateway=debug' sh tests/streams/run.sh --example both
```

This command leaves both JSON records on stdout and hides the console payment. Use `Plan.with_sink_filter` to apply the parsing behavior to a named destination.

## JSON field types and delivery failures

Every line is one JSON object. `ts` uses RFC 3339, `level` gives the level name, `kind` gives the event kind, and `msg` contains the original message. `target` is omitted when empty. `fields.channel` contains the trusted channel and the remaining `fields` entries are the route's allowed values. Integer literals preserve their full signed or unsigned precision on the wire. Finite floats remain numeric, NaN and infinities become `null`, and Booleans remain `true` or `false`. Consumers that need the full integer range should use a parser with exact 64-bit integer support.

Correlated records include `trace_id` and `span_id`. A span lifecycle record includes `parent_id` when available. Completed spans also include `duration_ns` and `status`. [Span guide](spans.md)

Each destination serializes complete writes. A full nonblocking pipe or closed pipe can refuse a delivery. Hemogram continues with healthy destinations, and the payment example exits with status `1` when `Stats.failed_writes()` is nonzero.
