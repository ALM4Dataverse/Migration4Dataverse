# Recovery and replay

Migration4Dataverse saves run progress in the migration database (a SQLite file). If a migration is interrupted, fails, or has records you need to repair, you can resume or rerun it without starting over. Every recovery workflow follows the same pattern:

1. Inspect the saved run and its failures.
2. Queue a recovery action if needed: edit and retry one row, replay failed batches, or approve continuing past a failed step.
3. Rerun the same migration with the same run ID and a compatible definition.

You can do each step from the standalone CLI (`m4d ...`) or from PowerShell with the module; the CLI and PowerShell commands make the same changes.

## Same run ID and compatible definition

A run is identified by its `DatabasePath` and `RunId`. Supplying the same run ID resumes that run; supplying a different run ID starts a new run. On the CLI, use `--database-path` and `--run-id`; in PowerShell, use `-DatabasePath` and `-RunId`. Values in `RunOptions` are defaults, and explicit CLI options or cmdlet parameters override them.

A run is tied to its `RunName` and to its step definitions. The engine records a compatibility fingerprint for the run (the step hash). Changing scripts, paths, connection IDs, modules, helper scripts, lifecycle hooks, or other step configuration can make the saved run incompatible with the new definition. When resuming:

- Use the same `.m4d` file, the same run ID, and the same run name (if you set the name outside the file).
- Keep the same named connections and target destinations.
- Keep source data and key order stable so the reader can continue reliably. Custom readers and API sources may re-read earlier pages on resume, but records already stored in pending batches are reused rather than duplicated. Return records in stable order by `Source.Key` and make callbacks deterministic and replayable.
- For partitioned Dataverse sources, keep partition IDs, filters, and query behavior unchanged; changing the partition set is not compatible with the saved cursor.
- If you intentionally change the definition, start a new run ID and reconcile any external writes made by the old run.

PowerShell callers that supply `StepHash` explicitly own the compatibility decision. For internal checkpoint cursor fields, WAL behavior, and lease timing, see the [developer architecture guide](../dev/architecture.md).

## Row-error thresholds and step continuation

By default, any row error fails the run. You can accept a limited number of row errors with a cumulative per-step percentage threshold: set `m4d run --max-error-rate-percent` (or `Invoke-M4dMigration -MaxErrorRatePercent`) for the whole run, and override it for one step with `ErrorRateThresholdPercent` in the step definition. Both default to `0`, which keeps stop-on-row-error behavior. The value can be from `0` to `100`.

The rate is failed rows divided by succeeded plus failed rows across completed batches for that step. A batch that is accepted remains `CompletedWithErrors`; downstream only receives dependency outputs emitted by its handler, and the final run status is `CompletedWithErrors`. Source-reader, exhausted handler, and infrastructure exceptions do not count toward the row-error rate and remain fatal unless an operator explicitly approves continuing past that step.

## Repairing failed work

The dashboard and the inspection commands show the same persisted failures. You can choose a recovery action from the dashboard or with the commands below; neither executes work. Each action records a decision for the next rerun.

### Inspect failures

`m4d get-error` (PowerShell: `Get-M4dMigrationError`) lists run-level failures, such as source-reader errors, and failed batches. Batch error records include recorded outcomes and any exactly attributed input-row errors and payloads.

```sh
m4d get-error --database-path ./migration.sqlite3 --run-id error-recovery-demo \
  --step-id Transform
```

```powershell
Get-M4dMigrationError -DatabasePath './migration.sqlite3' -RunId 'error-recovery-demo' `
    -StepId 'Transform'
```

Use `--limit` and `--offset` (`-Limit` and `-Offset`) to page failed batch results for a step. `m4d get-retry-history` (`Get-M4dMigrationRetryHistory`) lists prior batch attempts preserved when failed batches were queued for replay.

### Edit and retry one row

Row-only retry is available when a step reports an exact input row for an error. Per-record PowerShell `transform` and `filter` exceptions are captured with their zero-based input index. A callback can report the same mapping through its batch result's row errors; see the [callback node reference](../reference.md#callback-node-reference). The row payload must be a JSON object.

Editing and queueing a row creates a one-record batch at the same failed step with the edited payload. It does not rerun upstream steps or successful sibling rows. Dependency outputs already emitted for successful siblings remain held until the attributed errors are repaired or explicitly accepted; after a successful row retry, those outputs and the retried row's outputs can proceed downstream. The retry preserves the row's stored lineage references and does not advance a source-reader checkpoint.

From the CLI, read the failed row from `m4d get-error`, edit its JSON payload, queue the corrected row, then rerun the same migration with the same run ID:

```sh
# 1. Inspect the failure. Use the reported stepId, batchId, and recordIndex below.
m4d get-error --database-path ./migration.sqlite3 --run-id error-recovery-demo \
  --step-id Transform

# 2. Queue the corrected row payload.
m4d invoke-recovery --database-path ./migration.sqlite3 --run-id error-recovery-demo \
  --step-id Transform --batch-id <batch-id> --record-index 0 \
  --payload-json '{"SourceId":"transform-row","RecordId":"00000000-0000-0000-0000-000000000001","Name":"corrected value"}'

# 3. Rerun the same definition with the same run ID to execute the queued retry.
m4d run ./migration-job.m4d --database-path ./migration.sqlite3 \
  --run-id error-recovery-demo
```

The PowerShell equivalent:

```powershell
$batchError = Get-M4dMigrationError -DatabasePath './migration.sqlite3' `
    -RunId 'error-recovery-demo' -StepId 'Transform' |
    Where-Object Scope -eq 'Batch' | Select-Object -First 1
$rowError = $batchError.RowErrors | Where-Object CanRetry | Select-Object -First 1
$payload = $rowError.PayloadJson | ConvertFrom-Json -AsHashtable
$payload.Name = 'corrected value'
$payloadJson = ConvertTo-Json -InputObject $payload -Depth 100 -Compress

Invoke-M4dMigrationRecovery -DatabasePath './migration.sqlite3' `
    -RunId 'error-recovery-demo' -StepId $batchError.StepId `
    -BatchId $batchError.BatchId -RecordIndex $rowError.RecordIndex `
    -PayloadJson $payloadJson
Invoke-M4dMigration -Path './migration-job.m4d' `
    -DatabasePath './migration.sqlite3' -RunId 'error-recovery-demo'
```

Row-only retry is unavailable when an error cannot be mapped safely to one input row. This includes source-reader failures, whole-batch handler or infrastructure failures, and target connector failures without per-record attribution (including bulk target errors). Use failed-batch replay or step continuation for those errors instead.

### Replay failed batches

Queue all currently failed batches for a step, or for the run when no step is specified, for replay. Replaying a batch preserves prior attempts, errors, and outcomes in retry history, resets current attempts, and leaves the batch pending for the next rerun.

```sh
m4d invoke-recovery --database-path ./migration.sqlite3 --run-id <run-id> \
  --retry-failed-batches
m4d run ./migration-job.m4d --database-path ./migration.sqlite3 --run-id <run-id>
```

```powershell
Invoke-M4dMigrationRecovery -DatabasePath './migration.sqlite3' -RunId '<run-id>' `
    -RetryFailedBatches
Invoke-M4dMigration -Path './migration-job.m4d' `
    -DatabasePath './migration.sqlite3' -RunId '<run-id>'
```

### Continue past a failed step

For an unresolved fatal error, an operator can approve continuing downstream past one selected step. This does not retry the step. The scheduler drains persisted pending work, skips further enumeration for an approved source-reader failure, and releases only dependency outputs already emitted by the step. Unread source rows and failed records are not reconstructed. The approval is stored per run and step; the dashboard preserves the original run failure details when a continued run finishes with errors.

```sh
m4d invoke-recovery --database-path ./migration.sqlite3 --run-id <run-id> \
  --step-id Source --continue-after-failure
m4d run ./migration-job.m4d --database-path ./migration.sqlite3 --run-id <run-id>
```

```powershell
Invoke-M4dMigrationRecovery -DatabasePath './migration.sqlite3' -RunId '<run-id>' `
    -StepId 'Source' -ContinueAfterFailure
Invoke-M4dMigration -Path './migration-job.m4d' `
    -DatabasePath './migration.sqlite3' -RunId '<run-id>'
```

### Rules for recovery actions

- Queueing an action does not execute it. The action requires a `Failed` or `Cancelled` run with no other scheduler currently active for that run ID, and it takes effect when you rerun with the same run ID and a compatible definition.
- Replaying or retrying a row can repeat side effects already performed by that step. Reconcile external effects and use idempotent handlers where possible.
- A changed definition that produces a different step hash requires a new run ID.
- The dashboard provides these same recovery actions but does not hold the live connections needed to start a scheduler, so always rerun the migration to apply the queued work.

## At-least-once external effects

Migration4Dataverse provides durable recovery, not exactly-once external side effects. A worker can complete an external write and fail before its completion is committed to the SQLite database. Cancellation, expired work claims, and retries may therefore execute the same batch again.

> [!WARNING]
> Design external writes to be idempotent or provide a reconciliation strategy. SQLite cannot atomically commit a transaction with a remote Dataverse write or custom callback side effect.

- Use upsert or another idempotent write operation where possible.
- Custom targets must deduplicate or safely overwrite by stable batch identity.
- Keep source data and step definitions stable while resuming.
- A run with unaccepted terminal failed batches cannot be resumed as though those batches succeeded. Queue all failed batches for replay, queue an edited exact row for retry, or approve continuing past one failed step, then reconcile external effects before rerunning.

Run-level failures record their phase and step when known, exception type, message, details, and attempts. Errors that occur before the run is created (for example, graph validation or source-count resolution) remain invocation errors and cannot appear in run history. The dashboard shows persisted run failures and failed-batch details and can export batch outcomes as JSON; exports may contain business data.

## Database sharing and cancellation

Each migration database has one local owner process for Migration4Dataverse store access. Multiple distinct run IDs can execute concurrently through that owner; the same run ID is protected by a per-run scheduler claim so two schedulers cannot own it at once. If separate PowerShell processes share a database, start [`Start-M4dMigrationDatabaseServer`](../cmdlets/migration-database-server.md) in a dedicated process first.

Cancelling a run returns in-flight work to a recoverable pending state when possible. A later run with the same run ID can resume pending work; a run whose former worker still holds an expired claim safely ignores that stale worker's result. For transaction boundaries, WAL concurrency, and claim internals, see the [developer architecture guide](../dev/architecture.md).
