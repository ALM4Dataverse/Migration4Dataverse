# Batching and backpressure

Batching controls how many rows move through the migration at once and how much parallel work the run may start. The defaults suit small and medium migrations. Increase concurrency to use more available capacity, or lower the limits when a target is easily overloaded or the machine is short of memory.

## Settings and defaults

Set these on `m4d run` (or as `RunOptions` defaults in the `.m4d` file). Use the PowerShell parameter shown in parentheses when calling `Invoke-M4dMigration`.

| Setting | Default | What it controls | When to change it |
|---|---:|---|---|
| `BatchSize` (`-BatchSize`) | `10` | Rows in each batch for steps that do not set their own size. Non-Dataverse targets inherit this value unless they set `Target.BatchSize`. | Increase for many small rows to reduce per-batch overhead; reduce for large rows, slow targets, or large binary values. |
| `MaxDegreeOfParallelism` (`-MaxDegreeOfParallelism`) | `64` | Maximum number of batch handlers that may run at the same time. Must be a positive number; there is no fixed engine ceiling. | Increase when source and target have spare capacity; lower it to reduce load on a service, limit custom callback concurrency, or reduce memory use. |
| `MaxQueuedBatches` (`-MaxQueuedBatches`) | `64` | Pending plus in-flight batches across the run. When full, source readers wait (backpressure). | Raise if readers frequently wait while workers are idle on wide graphs; lower to bound queued work and memory. |
| `MaxQueuedBatchesPerStep` (`-MaxQueuedBatchesPerStep`) | `32` | Pending plus in-flight batches for one step, including reservations for its downstream work. | Lower it when one fast step fills the queue and starves other branches; raise it for a step that needs more buffering. |
| `MaxAttempts` (`-MaxAttempts`) | `5` | How many times a batch handler is attempted after an exception. | Raise for a flaky external service; usually leave it at the default. |

Additional per-step and per-target settings:

- A target can set `Target.BatchSize` to override the run's batch-size default.
- Dataverse targets default to fixed 10-row batches regardless of the run's `BatchSize` setting; `Target.BatchSize` can set another positive value up to 1,000.
- A custom target callback uses its configured `MaxConcurrency` (default `1`). Callbacks that share a target connection must use the same value, and it should not exceed `MaxDegreeOfParallelism`.
- `MaxErrorRatePercent` and per-step `ErrorRateThresholdPercent` control which row errors are accepted, not how batches are queued; both default to strict stop-on-error. See [recovery and replay](./recovery-and-replay.md#row-error-thresholds-and-step-continuation).

## Dataverse targets and connection pools

Dataverse targets process fixed batches of 10 rows unless `Target.BatchSize` sets another value (up to 1,000). They run within the connection's concurrency capacity. When a `ConnectionId` resolves to several Dataverse connections, the run spreads requests across those connections for users with available capacity, and `Target.MaxConcurrency` can impose a smaller per-target cap. `MaxDegreeOfParallelism` remains the overall worker ceiling.

For the user-facing pool rules and retry behavior, see the [Dataverse target guide](../connectors/targets/dataverse.md#connections-and-request-balancing) and [Dataverse source guide](../connectors/sources/dataverse.md#connection-pools-and-request-balancing). For internals, see the [developer engine overview](../dev/engine-overview.md).

## How batches flow

Source readers produce batches and persist them before workers pick them up. A successful parent batch releases dependent child work as soon as that completion is recorded. Consumers can therefore process batches while source readers are still producing data.

Dependent work that is ready to run is processed ahead of newly queued root batches. File targets stage each batch and publish one complete output file per target when the run finishes successfully; replacement is atomic per destination, but multiple target files are not committed as a cross-file transaction.

> [!NOTE]
> Queue limits bound scheduled work, not total process memory. PowerShell objects, serializers, connectors, and external libraries can allocate additional memory beyond what the queued batch counts suggest. If a run uses too much memory, reduce `BatchSize`, `MaxQueuedBatches`, `MaxQueuedBatchesPerStep`, or `MaxDegreeOfParallelism`. See [developer engine overview](../dev/engine-overview.md) for the exact scheduler behavior.
