# Inspecting migration runs and recovering from errors

The standalone CLI (`m4d ...`) and the PowerShell commands expose the same persisted run, step, batch, error, row, and recovery data shown in the dashboard. Use the same migration database path and run ID that were supplied when the migration ran (`--database-path` / `--run-id` on the CLI; `-DatabasePath` / `-RunId` in PowerShell). The CLI is the recommended option for everyday inspection; PowerShell is available for scripts and integrations. In the examples below, `<run-id>` and other angle-bracket values are placeholders, and the PowerShell variables `$databasePath`, `$runId`, `$migrationPath`, and `$runName` stand for your values.

## Run and step state

`Get-M4dMigrationRun` (CLI: `m4d get-run`) lists recent runs or returns one run. Its `Steps` collection contains the state and progress shown in the dashboard graph, including pending and in-flight work, row counts, throughput samples, continuation status, and step-specific details. `Get-M4dMigrationStep` (CLI: `m4d get-step`) selects one step from a run.

```sh
m4d get-run --database-path ./state/migration.sqlite3 --limit 100
m4d get-run --database-path ./state/migration.sqlite3 --run-id <run-id>
m4d get-step --database-path ./state/migration.sqlite3 --run-id <run-id> --step-id Normalize
```

```powershell
$runs = Get-M4dMigrationRun -DatabasePath $databasePath -Limit 100
$run = Get-M4dMigrationRun -DatabasePath $databasePath -RunId $runId
$run.Steps | Format-Table Id, Type, IsComplete, PendingBatches, InFlightBatches,
    SucceededRows, FailedRows, UnacceptedErrorBatches
Get-M4dMigrationStep -DatabasePath $databasePath -RunId $runId -StepId 'Normalize'
```

`Get-M4dMigrationBatch` (CLI: `m4d get-batch`) lists recent batches for one step. `Get-M4dMigrationError` (CLI: `m4d get-error`) lists run-level failures, such as source-reader errors, and failed batches; batch error records include outcomes and any exactly attributed input-row errors and payloads. `Limit` and `Offset` (`--limit` and `--offset`) page the batch errors for each selected step.

```sh
m4d get-batch --database-path ./state/migration.sqlite3 --run-id <run-id> --step-id WriteAccounts
m4d get-error --database-path ./state/migration.sqlite3 --run-id <run-id>
m4d get-error --database-path ./state/migration.sqlite3 --run-id <run-id> --step-id Normalize
m4d get-error --database-path ./state/migration.sqlite3 --run-id <run-id> --step-id Normalize \
  --limit 100 --offset 100
```

```powershell
Get-M4dMigrationBatch -DatabasePath $databasePath -RunId $runId -StepId 'WriteAccounts'
Get-M4dMigrationError -DatabasePath $databasePath -RunId $runId
Get-M4dMigrationError -DatabasePath $databasePath -RunId $runId -StepId 'Normalize'
Get-M4dMigrationError -DatabasePath $databasePath -RunId $runId -StepId 'Normalize' `
    -Limit 100 -Offset 100
```

`Get-M4dMigrationRetryHistory` (CLI: `m4d get-retry-history`) lists prior batch attempts preserved when failed batches were queued for replay.

## Captured rows and configuration

Row inspection requires debug capture to have been enabled for the run. `Get-M4dMigrationDebugRow` (CLI: `m4d get-debug-row`) returns a searchable, sortable page with optional stage and column filters. `-Trace -LineageId` (`--trace --lineage-id`) follows captured lineage across steps; `-BatchId` (`--batch-id`) retrieves snapshots for a batch. Captured snapshots expire according to the run's retention setting.

```sh
m4d get-debug-row --database-path ./state/migration.sqlite3 --run-id <run-id> \
  --step-id WriteAccounts --stage-name TargetWriteInput --search ACME \
  --limit 100 --offset 0 --column-filters-json '{"Name":"ACME"}'
m4d get-debug-row --database-path ./state/migration.sqlite3 --run-id <run-id> \
  --trace --lineage-id <lineage-id>
```

```powershell
$page = Get-M4dMigrationDebugRow -DatabasePath $databasePath -RunId $runId `
    -StepId 'WriteAccounts' -StageName 'TargetWriteInput' -Search 'ACME' `
    -Limit 100 -Offset 0 -ColumnFilters @{ Name = 'ACME' }
$page.Items
Get-M4dMigrationDebugRow -DatabasePath $databasePath -RunId $runId `
    -Trace -LineageId $page.Items[0].LineageId
```

`Get-M4dMigrationDebugRowBinary` (`m4d get-debug-row-binary`) resolves a captured binary property to a `MigrationBinaryValue`, which can be read with its `OpenRead()` stream. `Get-M4dMigrationConfigurationPreview` (`m4d get-configuration-preview`) returns the same sanitized step and connection preview shown when `Start-M4dMigrationDashboard` is given `-Steps` and `-Connections`. `Get-M4dMigrationProcessMetric` (`m4d get-process-metric`) samples the current PowerShell process. `Get-M4dMigrationDataverseConnectionThroughput` (`m4d get-dataverse-connection-throughput --run-id <run-id>`) samples live Dataverse pool counters for a run; these counters are available only in the process that owns the active pools and are not saved as run history.

The dashboard visually arranges these objects as a graph and charts; the commands return the underlying state and captured data for filtering, scripting, and export.

## Queueing recovery actions

`Invoke-M4dMigrationRecovery` (CLI: `m4d invoke-recovery`) persists one operator decision. It does not execute a migration. In PowerShell it supports `-WhatIf` and `-Confirm`; after queueing an action, rerun the same `.m4d` file with the same run ID and compatible step definitions (`m4d run ./migration-job.m4d --database-path ... --run-id ...` or `Invoke-M4dMigration`).

Queue all failed batches for replay:

```sh
m4d invoke-recovery --database-path ./state/migration.sqlite3 --run-id <run-id> \
  --retry-failed-batches
m4d run ./migration-job.m4d --database-path ./state/migration.sqlite3 --run-id <run-id>
```

```powershell
Invoke-M4dMigrationRecovery -DatabasePath $databasePath -RunId $runId `
    -RetryFailedBatches -WhatIf
Invoke-M4dMigrationRecovery -DatabasePath $databasePath -RunId $runId `
    -RetryFailedBatches
Invoke-M4dMigration -Path $migrationPath -DatabasePath $databasePath `
    -RunName $runName -RunId $runId
```

Edit and queue one exactly attributed row. This is available for failed Transform, Filter, and callback rows when their handlers reported an exact input index. The edited JSON must be an object; successful sibling rows and upstream work are not replayed.

```sh
m4d invoke-recovery --database-path ./state/migration.sqlite3 --run-id <run-id> \
  --step-id Normalize --batch-id <batch-id> --record-index 0 \
  --payload-json '{"Name":"Corrected name"}'
m4d run ./migration-job.m4d --database-path ./state/migration.sqlite3 --run-id <run-id>
```

```powershell
$batchError = Get-M4dMigrationError -DatabasePath $databasePath -RunId $runId `
    -StepId 'Normalize' | Where-Object Scope -eq 'Batch' | Select-Object -First 1
$rowError = $batchError.RowErrors | Where-Object CanRetry | Select-Object -First 1
$payload = $rowError.PayloadJson | ConvertFrom-Json -AsHashtable
$payload.Name = 'Corrected name'
$payloadJson = ConvertTo-Json -InputObject $payload -Depth 100 -Compress
Invoke-M4dMigrationRecovery -DatabasePath $databasePath -RunId $runId `
    -StepId $batchError.StepId -BatchId $batchError.BatchId `
    -RecordIndex $rowError.RecordIndex -PayloadJson $payloadJson
Invoke-M4dMigration -Path $migrationPath -DatabasePath $databasePath `
    -RunName $runName -RunId $runId
```

Approve continuation past a failed step when the remaining unread or failed work should be skipped:

```sh
m4d invoke-recovery --database-path ./state/migration.sqlite3 --run-id <run-id> \
  --step-id Source --continue-after-failure
m4d run ./migration-job.m4d --database-path ./state/migration.sqlite3 --run-id <run-id>
```

```powershell
Invoke-M4dMigrationRecovery -DatabasePath $databasePath -RunId $runId `
    -StepId 'Source' -ContinueAfterFailure
Invoke-M4dMigration -Path $migrationPath -DatabasePath $databasePath `
    -RunName $runName -RunId $runId
```

Source-reader failures are shown as run-level errors. Batch-level failures, including unattributed target errors, can be replayed or continued past, but cannot use row-only retry. A row retry, replay, or continuation may repeat external side effects; reconcile them and use idempotent handlers where possible. See [recovery and replay](../concepts/recovery-and-replay.md) for the full execution and downstream behavior.

## Error behavior by step type

| Step type | How failures are reported | Recovery options |
|---|---|---|
| Source | Reader exceptions appear as run-level errors; source batches that fail in a handler appear as batch errors. | Retry failed batches when a batch exists; otherwise continue past the source step, which skips unread rows. |
| Transform | Per-record script exceptions include the failed input row and can coexist with successful sibling rows. | Edit and retry an exactly attributed row, replay failed batches, or continue past the step. |
| Filter | Per-record predicate exceptions are row-attributed; a normal false result is a filtered row, not an error. | Edit and retry an exactly attributed row, replay failed batches, or continue past the step. |
| Append | The engine concatenates input streams and has no user callback of its own. Errors from an upstream step remain attached to that upstream step; an append batch-processing failure is batch-level. | Replay failed batches or continue past the append step. |
| Join | The engine stages/indexes inputs and evaluates configured keys; unmatched keys are not errors. Source-reader or batch-processing failures are reported against the failing step. | Retry failed batches where available or continue past the failed step. |
| Target | Connector write failures are batch-level unless a handler explicitly reports safe per-row attribution. | Replay failed batches or continue past the target step; row-only retry is unavailable for unattributed bulk failures. |
| Callback | A callback can report exact input indices in its batch result row errors, or fail as a whole batch or source reader. | Edit and retry attributed rows; replay batch failures; continue past source-reader or step failures. |

## Offline recovery example

Run the offline [Transform recovery migration](../../examples/error-recovery/example.m4d) and [Filter recovery migration](../../examples/error-recovery/example-filter.m4d) to practice the workflow without an external service. Each creates its small input dataset if needed; the optional [setup script](../../examples/error-recovery/Setup-Example.ps1) resets both datasets. Use `m4d get-error` to inspect the intentional row failure, then `m4d invoke-recovery` to queue its corrected payload and rerun with the same `--run-id`. See [recovery and replay](../concepts/recovery-and-replay.md#repairing-failed-work) for the full CLI example.
