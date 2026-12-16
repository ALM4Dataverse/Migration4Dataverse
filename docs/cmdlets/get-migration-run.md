# Get-M4dMigrationRun

Lists persisted migration runs or returns one run, including its status, steps, saved configuration snapshot, and connection snapshots.

## Parameters

| Parameter | Required | Default / validation | Description |
|---|---:|---|---|
| `-DatabasePath` | Yes | Non-empty path | Path to the migration database (SQLite file) used by `Invoke-M4dMigration` and the dashboard. |
| `-RunId` | No | All recent runs | Return one run by its stable run ID. |
| `-Limit` | No | `50`; range `1..1000` | Maximum number of runs when listing history. Ignored when `-RunId` is supplied. |

## Examples

```powershell
Get-M4dMigrationRun -DatabasePath './state/migration.sqlite3'
Get-M4dMigrationRun -DatabasePath './state/migration.sqlite3' -Limit 100
Get-M4dMigrationRun -DatabasePath './state/migration.sqlite3' -RunId $runId
```

```sh
m4d get-run --database-path ./state/migration.sqlite3 --limit 100
m4d get-run --database-path ./state/migration.sqlite3 --run-id <run-id>
```

## Common returned fields

Each result describes one run. The most useful fields for scripts include:

| Field | Meaning |
|---|---|
| `RunId`, `RunName` | Stable run identifier and human-readable name. |
| `Status` | `Running`, `Completed`, `CompletedWithErrors`, `Failed`, or `Cancelled`. Runs that finish after accepting row errors or an operator-approved continuation have status `CompletedWithErrors`. |
| `CreatedUtc`, `UpdatedUtc` | When the run started and when its saved state last changed. |
| `PendingBatches`, `InFlightBatches`, `SucceededBatches`, `BatchesWithErrors` | Batch counts for the run. |
| `SucceededRows`, `FailedRows` | Row counts for the run. |
| `Steps` | Per-step status and progress: pending and in-flight batches, input rows processed, pending, in-flight, filtered, and failed rows, uncountable batch counts, unaccepted error counts, continuation status, timings and throughput, and the expected input total when it is final and known. A source's configured or provider-resolved expected count is shown as its expected total. |
| `Failure` | Run-level failure details, such as a source-reader failure, when present. |
| `DebugCaptureEnabled`, `DebugCaptureRetentionDays` | Whether row capture was enabled and its retention period. |
| `SchedulerLeaseExpiresUtc` | Expiry of the active scheduler claim when a run currently holds one; the dashboard uses this to identify a stalled run. |
| `Configuration`, `ConnectionInstances` | Sanitized step/connection snapshot and the safe connection properties observed at run start and completion. |

`Get-M4dMigrationRun` is read-only. Use the [migration dashboard](./migration-dashboard.md) for the interactive run selector, graph, batch drill-down, and configuration preview.

## Advanced note

The cmdlet emits `MigrationRunSummary` objects; the database table layout behind them is internal. Full step and connection properties are included when the run was created by a compatible version of `Invoke-M4dMigration`. Common credential and secret property names are redacted, but redaction is best-effort. Older runs remain listable but do not gain configuration data that was not saved at the time. Connection snapshots record safe properties observed at run start and completion, not live object references.
