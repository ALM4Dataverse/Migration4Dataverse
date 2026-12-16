# Migration dashboard

The local dashboard is a read-only window into your migration. Use it to follow a running migration, see per-step progress, inspect failures, and—when debug capture was enabled—browse captured rows and their lineage. It can also queue limited recovery actions for your next rerun: edit and retry one attributed row, replay failed batches, or approve continuing past a failed step.

The dashboard never starts, pauses, or stops a migration. Apart from those explicit recovery actions, which only save a decision for the next rerun, it is read-only and cannot change your data.

## Open the dashboard

### With a migration

The CLI `run` command starts the dashboard automatically using the migration's effective database path and resolved steps and connections, including connections initialized by `PreRun`. It prints the URL, runs the migration, and keeps the dashboard available after the migration completes until you press Ctrl+C. After you close it, the command returns the migration's exit code. Pressing Ctrl+C during the migration cancels the migration. Use `--no-dashboard` for automated or headless runs.

```sh
m4d run ./examples/dataverse/example-sequential.m4d
```

The dashboard lifecycle is managed by the CLI, not by the `.m4d` definition.

### Standalone

To inspect saved runs without starting a migration, start a standalone dashboard against the same migration database:

```sh
m4d start-dashboard --database-path ./state/migration.sqlite3
```

`start-dashboard` stays in the foreground until Ctrl+C, then stops the dashboard. The default URL is `http://127.0.0.1:5180`; use `--url` (`-Url` in PowerShell) to choose another loopback address and port.

From PowerShell, `Start-M4dMigrationDashboard` returns a handle whose `Url` property reports the listening address. Stop it with `Stop-M4dMigrationDashboard` in the same PowerShell process. The handle belongs to that process, so the CLI has no equivalent `stop-dashboard` action; use Ctrl+C to stop CLI dashboards.

```powershell
$dashboard = Start-M4dMigrationDashboard -DatabasePath './state/migration.sqlite3'
Write-Host "Open $($dashboard.Url)"
try {
    # Leave the dashboard open to inspect stored runs, or run a migration in this process.
    Read-Host 'Press Enter to stop the dashboard'
}
finally {
    Stop-M4dMigrationDashboard -Dashboard $dashboard
}
```

`Start-M4dMigrationDashboard` parameters:

| Parameter | Required | Default / validation | Description |
|---|---:|---|---|
| `-DatabasePath` | One of `-DatabasePath` or `-Steps` | Non-empty path | Migration database (SQLite file) whose stored runs are displayed. |
| `-Steps` | One of `-DatabasePath` or `-Steps` | Empty array | Step definitions to preview without running them; accepts the same objects as `Invoke-M4dMigration`. |
| `-Connections` | No | `$null` | Connection map used with `-Steps`. Cannot be supplied without steps. |
| `-Url` | No | `http://127.0.0.1:5180` | Loopback HTTP address and port for the dashboard. Non-loopback URLs are rejected. |

`Stop-M4dMigrationDashboard` takes the required `-Dashboard` handle returned by `Start-M4dMigrationDashboard`.

### Preview a configuration

The dashboard can show stored run history, an in-memory configuration preview, or both. Previewing does not execute scripts or connect to endpoints, and it does not create a run database.

```powershell
# Preview a configuration without executing it or creating a run database.
$dashboard = Start-M4dMigrationDashboard -Steps $steps -Connections $connections

# Show the supplied configuration alongside persisted run history.
$dashboard = Start-M4dMigrationDashboard -DatabasePath './state/migration.sqlite3' `
    -Steps $steps -Connections $connections
```

`-Steps` and `-Connections` accept the same objects as `Invoke-M4dMigration`. Configuration preview exists only for the dashboard process. When `Invoke-M4dMigration` runs, it saves a sanitized configuration snapshot with the run so completed runs can still show their original step properties and configured capacity.

## Read progress

- **Run overview:** choose a run to see its status, elapsed time, target rows, succeeded and error counts, and a rows-per-minute chart. The chart shows target output only, not source input. Estimated totals and completion time can change as more rows flow. If a run is still marked `Running` after its saved scheduler activity has expired, the dashboard identifies it as stalled and explains how to resume it with the same run ID and step definition.
- **Dependency graph:** follow the selected run's steps, their states, and their dependencies. Select a step to inspect it; the graph highlights the longest observed activity chain, which is a diagnostic view rather than a guaranteed critical path. Dataverse target nodes show batch size, degree of parallelism (DOP), connection activity, and observed retries or throttles when recorded.
- **Step table and inspector:** the table shows per-step status, row counts, batches, throughput, and timing. Select a step to open its inspector, which has tabs for captured rows and configuration. The expanded overview also shows timelines, upstream-blocking hotspots, scheduler capacity, CPU and memory charts, and live pool throughput for active Dataverse connection pools. These measurements include both migration and dashboard overhead in the hosting process; pool throughput samples exist only while the dashboard page is open and are not saved as run history.
- **Completed with errors:** runs that finish after accepting row errors under an error-rate threshold or after an approved step continuation are labeled `CompletedWithErrors`. Downstream receives only successful outputs emitted by the step; source rows not read before a reader failure are skipped when an operator continues past that source.

## Inspect failures and recover

Select a failed status or failed-batch count to open the failed-task dialog. For a run-level failure, the dashboard shows the failure phase, step when known, message, attempt count, and expandable exception details. The notice explains that the scheduler stopped the whole run, shows outstanding work, and warns that completed external writes are not rolled back. Source-reader errors can be inspected here even when no batch was created.

For failed batches, the dialog shows the full recorded error text, attempts, failed-row counts, and any exactly attributed input rows. From here you can:

- **Export failed batches:** export all currently failed batches for the selected step as JSON, including outcomes. Exports can contain business data.
- **Edit and retry one row:** when a failed Transform or Filter record, or a callback that reported its exact input row, has an attributed input row, you can edit that row's JSON and queue only the edited row for retry. This does not replay successful sibling rows or upstream steps. Emitted outputs for successful siblings stay held until the retry succeeds or the errors are explicitly accepted.
- **Replay failed batches:** for a failed or cancelled run, queue all failed batches for replay. Replay preserves prior attempts, errors, and outcomes and leaves the batches pending for the next run.
- **Continue past a failed step:** for a failed or cancelled run, approve continuing downstream from one selected failed step. Continuation does not retry the step; it skips the failed step's remaining failed or unread work and uses only outputs already emitted by it.

These actions only save an operator decision. They do not execute work. To apply queued work, rerun the same `.m4d` file with the same run ID and a compatible step definition (`Invoke-M4dMigration` from PowerShell, or `m4d run` from the CLI). Reconcile external effects before retrying, replaying, or continuing; see [recovery and replay](../concepts/recovery-and-replay.md).

## Captured rows and lineage

Row inspection requires debug capture to be enabled for the run with `Invoke-M4dMigration -EnableDebugCapture` (or the equivalent `RunOptions` setting). `Invoke-M4dMigration -WhatIf` previews also capture planned target inputs.

When capture is available, select a graph step to browse its captured inputs, transform outputs, and downstream rows by stage. Each stage has its own search, sorting, column filters, and column visibility controls; a toggle shows a payload as one JSON column. Selecting a row highlights its lineage and shows the captured values at each traced step on the graph. Captured binary values show their file name, media type, representation, and byte size instead of an internal staging path; you can compare file hashes across lineage stages and download the file on demand. Staged files can be unavailable after a successful run cleans them up.

Captured Dataverse source or target rows with a captured primary ID can be opened in the environment's default model-driven app. Captured snapshots expire according to the run's retention setting.

## Retention and local security

Debug snapshots are opt-in per run. Basic run, step, and batch metadata is always retained, but captured row payloads and lineage are kept only according to the retention setting. The default snapshot retention is 30 days; set `-DebugCaptureRetentionDays` from 1 to 3650 days when you run the migration. Expired snapshots are removed when the dashboard starts and when new snapshots are captured. Resume a run with the same debug-capture and retention settings.

The engine redacts JSON properties whose names look like credentials, passwords, secrets, tokens, authorization values, API keys, private keys, connection strings, or SAS values. This is a best-effort safeguard, not a guarantee that every sensitive value is recognized. SQLite is not encrypted by this feature. Do not enable capture unless storing that row data is approved.

The dashboard has no authentication and accepts only loopback connections; remote access, HTTPS, and multi-user authorization are not implemented. Run it only in a trusted local session, keep the port local, and protect the migration database with operating-system access controls. Failed-batch recovery changes durable migration state, and JSON exports can contain outcomes or business data. For sharing one database safely across local processes, see [`Start-M4dMigrationDatabaseServer`](./migration-database-server.md#start-m4dmigrationdatabaseserver).

For the callback debug-stage contract and the local HTTP API, see the [developer dashboard reference](../dev/dashboard.md). For the sample migration used in the screenshots, the [Dataverse example setup](../../examples/dataverse/Setup-Example.ps1) prepares the dataset and connection profile, and [`example-sequential.m4d`](../../examples/dataverse/example-sequential.m4d) imports it while the CLI dashboard shows progress:

```sh
m4d run ./examples/dataverse/example-sequential.m4d
```
