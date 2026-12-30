# Bounded capture and diagnostics

Create a caller-owned `hemogram.Memory.Buffer` with record and byte limits, then bind it as a named output before the router. For example, `provide { hemogram.Streams(false), hemogram.Memory("history", buffer), hemogram.Router(plan) }` binds `history` and leaves the stream destinations available. Give each operation its own buffer when its history must be isolated.

The buffer keeps already projected, owned records. At capacity, it evicts the oldest entries until the new record fits. A record larger than the entire budget is rejected before any eviction. Either limit set to zero disables retention. The byte charge includes fixed record and field storage and the byte lengths of owned names, messages, keys, and text values. The queue's allocation overhead and caller-held snapshots have their own memory costs.

`snapshot()` returns a cloned ordered view. `drain()` transfers all retained entries in order and empties the buffer. `clear()` discards them. These operations preserve the loss counts from `stats()`. Call `close()` once after all providers using that buffer have finished.

## Counters

`hemogram.Stats.snapshot()` gives one row per configured destination in order of its first appearance in the plan. `attempts`, `successes`, and `failures` describe completed synchronous callbacks. Filtered routes never enter those counters. `hemogram.Stats.failed_writes()` is the total rejected synchronous callbacks.

`buffer.stats()` reports `retained_records`, `retained_bytes`, `evicted`, `oversized`, and `disabled` at one point in time. A successful capture can evict older entries. An oversized or disabled rejection also counts as a failed synchronous write.

## Replay a failed operation

Use the operation's outcome to choose between clearing and draining. For failed work, read the buffer's eviction count, drain once, and send each retained record through the diagnostics policy.

```blood
for record in history.drain() {
    hemogram.Replay.send(record, "diagnostics", "history")
}
```

The last argument names the source capture destination to exclude. The diagnostics route selects its own fields from those already stored. It keeps original event times and span metadata. A disabled diagnostics route emits nothing. [Concurrent capture and replay tests](../src/memory_tests.blood)
