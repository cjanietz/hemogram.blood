# Asynchronous delivery

Use the optional `hemogram_async` workspace package for worker-backed destinations. Add [the adapter](../adapters/async/package.blood) alongside Hemogram and grant the host `.Scheduler` when using `std.tasks.PoolTasks`. The synchronous package continues to use the core grants documented in [Logging package boundaries](logging-boundaries.md).

## Bind and run a worker

Create one `hemogram_async.Queue` per destination with positive record and byte capacities, batch limits within those capacities, a flush interval, and a shutdown budget. Configure a named `hemogram_async.Queued` layer before the router. It handles that name and forwards other destinations. The transport receives a read borrow of each batch in admission order.

Start each queue's `run(name)` in a scoped fork, under the transport and scheduler providers. Stop all queues with the same absolute monotonic deadline before joining workers. Set the shared deadline within each queue's configured shutdown budget. Close each caller-owned queue after its worker has joined, and release transport resources after the last worker using them has joined.

The [worker tests](../adapters/async/src/worker_tests.blood) show a two-worker host, a controlled batch transport, explicit flush, and deadline shutdown.

## Interpret results

Success from `Queued` acknowledges ownership in memory. `Queue.stats()` reports offered and admitted records, rejection reasons, queued and in-flight work, high-water marks, and delivery outcomes. The record and byte budgets include in-flight batches. A full queue rejects the newest offer. A rejected offer also appears as a synchronous callback failure in the router. Upstream policy filtering produces no queue offer.

Batches become ready at the batch limits, when the oldest queued record reaches the flush interval, or when a caller requests a flush. `flush(deadline)` captures the current admission watermark and reports terminal outcomes through that cut. A timed-out flush reports the settled prefix already observed. The worker's own job cannot admit records through the same queue during a transport call. Bind transport diagnostics outside the queued destination.

`stop(deadline)` closes admission immediately. Pending work may drain until the effective deadline. Records still pending after the deadline are abandoned when the worker settles, and in-flight work occupies budget until its transport returns. A caller can use `flush(deadline)` to report unfinished work. A cooperative transport checks `queue.shutdown_deadline()` before further operations and bounds any in-flight call with its own timeout. Joining a blocked or non-cooperative transport can extend past the queue deadline.

## Verify the optional package

Prepare the pinned compiler and `log` input using the [development guide](development.md), then run the separately staged workload.

```sh
sh tests/async/run.sh
sh tests/async/run.sh --asan
sh tests/async/run.sh --ubsan
```
