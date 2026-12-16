# Start-M4dMigrationDatabaseServer

Use `Start-M4dMigrationDatabaseServer` when several local processes need to share one migration database (a SQLite file), for example a long-running migration, a separate dashboard, and an inspection script. It keeps a local coordinator running for the current operating-system user so those processes can safely read and update the same database. It is not a network database server and does not provide multi-user access or authorization.

## Use it

Start the coordinator in a dedicated PowerShell process and leave it running while other processes use the database:

```powershell
Start-M4dMigrationDatabaseServer -DatabasePath './state/migration.sqlite3'
```

| Parameter | Required | Default / validation | Description |
|---|---:|---|---|
| `-DatabasePath` | Yes | Non-empty path | Migration database (SQLite file) to share across local processes. |

Press Ctrl+C only after active runs and other clients have finished. Stopping the coordinator while a client is working interrupts its database calls; the run remains recoverable after you restart it.

Start this command before launching clients when you want a stable coordinator that is independent of any one dashboard or migration process. Otherwise, the first process that opens a database starts a coordinator implicitly in that process. That happens when `Invoke-M4dMigration`, `Start-M4dMigrationDashboard`, `Get-M4dMigrationRun`, `Clear-M4dMigrationTargetTuning`, or `New-M4dMigrationJobStore` first opens a database with no existing coordinator.

Multiple distinct run IDs can execute concurrently through the same database. Two processes still cannot own the same run ID at the same time; a run started with the same ID resumes the existing run.

## Advanced note

The coordinator is the only Migration4Dataverse process that opens the database file; other module processes send store operations to it over local inter-process communication. Schedulers, workers, live connection objects, and PowerShell callbacks stay in their own caller processes. The endpoint is local and restricted to the current operating-system user. See the [developer architecture guide](../dev/architecture.md) for storage and ownership internals.
