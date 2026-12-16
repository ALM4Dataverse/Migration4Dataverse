# SQL transforms

A `transform` step usually runs a short PowerShell script for each input row. When you need set-based processing, lookups, or a database connection while mapping rows, you can instead use a SQLite or DuckDB database managed by Migration4Dataverse, or run PowerShell against a Dataverse connection. This page explains those choices. The step property tables are in [migration step configuration](../configuration.md#transform-and-filter-semantics).

## Choose a transform style

| Style | Use it when | Configuration |
|---|---|---|
| PowerShell script | You want to map each row with PowerShell. | `Script = { param($row) ... }` |
| SQLite or DuckDB per-row script | You need a managed database connection while mapping each row. | `Transform = @{ Type = 'sqlite' }` (or `Type = 'duckdb'`), plus `Script = { param($row, $connection) ... }` |
| DuckDB per-row SQL | You want one prepared SQL statement run for each input row. | `Transform = @{ Type = 'duckdb'; Mode = 'per_row'; Sql = '...'; Parameters = [ordered]@{ ... } }` |
| Per-batch SQL | You want one set-based query over each bounded input batch. | `Transform = @{ Type = 'sqlite'; Mode = 'per_batch'; Sql = '...' }` (or use `Type = 'duckdb'`). |
| Whole-dataset SQL | You need all input rows staged before one query runs. | A matching staging SQLite/DuckDB `target` step, then `Transform = @{ Type = 'sqlite'; Mode = 'whole_dataset'; Key = '...'; Sql = '...' }` (or use `Type = 'duckdb'`). |
| Dataverse script | You need to query or update Dataverse while mapping rows. | `Transform = @{ Type = 'dataverse'; ConnectionId = 'crm' }`, plus `Script = { param($row, $connection) ... }` |

SQLite supports PowerShell scripts, per-batch SQL, and whole-dataset SQL. DuckDB supports PowerShell scripts, per-row SQL, per-batch SQL, and whole-dataset SQL. SQLite and DuckDB transforms do not take a `ConnectionId`; do not set one.

## Engine-managed SQLite and DuckDB databases

For a SQLite or DuckDB transform, Migration4Dataverse creates a database file in the `.migration-transforms` folder beside the migration database. The file is specific to the provider, run ID, and transform step ID, and the same run and step reuse it when you resume.

`Transform.InitializeSql` runs on that database before any source records or target batches are processed. Use it to create lookup or configuration tables. It runs again when a compatible run is resumed, so make it safe to rerun (for example with `CREATE TABLE IF NOT EXISTS` and deleting or replacing setup rows before inserting them).

`Transform.CommandTimeoutSeconds` controls engine-run initialization and SQL commands. The default is `30`; set `0` to disable the timeout.

### Per-row PowerShell with a connection

For a SQLite or DuckDB transform, `Script` receives the current row and the managed database connection:

```powershell
Script = {
    param($row, $connection)
    # Use $connection to query or update the managed database, then return output rows.
    $row
}
```

### DuckDB per-row SQL

Set `Mode = 'per_row'`, `Sql`, and an ordered `Parameters` hashtable. Each `Parameters` value names an input row field; entries fill the statement's positional `?` placeholders in order. For example:

```powershell
Transform = @{
    Type = 'duckdb'
    Mode = 'per_row'
    Sql = 'SELECT CAST(? AS VARCHAR) AS Id, upper(CAST(? AS VARCHAR)) AS Name'
    Parameters = [ordered]@{
        Id = 'Id'
        Name = 'Name'
    }
}
```

The statement runs once per input row. Result rows become transform output. A statement with no result set (for example an `UPDATE`) executes and passes the input row through unchanged.

### Per-batch SQL

Set `Mode = 'per_batch'` and `Sql`. For each bounded input batch, the engine stages the batch rows in the temporary table `__migration4dataverse_input`, runs `Sql`, and then removes the temporary table. `Sql` must be one read-only `SELECT` or `WITH` statement that returns a result set.

To preserve row lineage, include exactly one of these columns in the result:

- `__migration_parent_index` — the zero-based index of the single input row that produced the output row.
- `__migration_parent_indices` — a JSON array of zero-based input row indexes when an output row combines or expands input rows.

The engine removes the lineage column before passing records downstream, so it is not part of the emitted record. Each output row can refer to one or more indexes of input rows in the current batch.

SQLite and DuckDB differ in parameter binding:

| Provider | Parameters | Notes |
|---|---|---|
| SQLite | Named `Transform.Parameters` values referenced as `@name` in `Sql`. | For example `Parameters = @{ minimumLength = 4 }` can be used as `length(Name) >= @minimumLength`. |
| DuckDB | Ordered `Transform.Parameters` values bound to positional `?` placeholders in order. | Use an ordered hashtable such as `[ordered]@{ minimumLength = 4 }`; the first entry fills the first `?`, the second fills the second, and so on. |

Example SQLite per-batch transform:

```powershell
Transform = @{
    Type = 'sqlite'
    Mode = 'per_batch'
    Sql = @'
SELECT __migration_parent_index, Id, upper(Name) AS Name
FROM __migration4dataverse_input
ORDER BY Id
'@
}
```

### Whole-dataset SQL

Set `Mode = 'whole_dataset'` to stage the complete dataset in a managed database and query it as a source after staging finishes.

1. Add a SQLite or DuckDB `target` step with the matching `Type` as the transform's only `Inputs` step. Omit `ConnectionId` and `Path` from that staging target; configure its `Table`, schema, and keys like any other target.
2. Set the transform's `Inputs` to that target step. Omit `ConnectionId` from the transform.
3. Set `Transform.Key` to the stable, ordered result key and `Transform.Sql` to one read-only `SELECT` or `WITH` statement. The query reads the staged table(s) directly; it does not consume the target's batch payloads.

The target writes the completed staging table before the transform's query starts streaming. `Transform.CountQuery` is not supported in this mode because the staged input is not complete when the run starts. Set `Transform.ExpectedRecordCount` if the exact result row count is known.

SQLite uses named `Transform.Parameters`; DuckDB uses an ordered `Transform.Parameters` map with positional `?` placeholders. The matching source and target connector guides describe [SQLite source queries and parameters](../connectors/sources/sqlite.md), [SQLite target schema and keys](../connectors/targets/sqlite.md), [DuckDB source queries](../connectors/sources/duckdb.md), and [DuckDB target schema](../connectors/targets/duckdb.md).

## Dataverse transforms

Set `Transform = @{ Type = 'dataverse'; ConnectionId = 'crm' }` and provide a PowerShell `Script`. The connection resolves from the migration's connection map (`$Migration.Connections` in the `.m4d` file, or `-Connections` when calling `Invoke-M4dMigration` from PowerShell). `Script` receives `($row, $connection)`. The script can call module commands such as `Invoke-DataverseSql -Connection $connection -Sql ... -Parameters ...` for Cds4Sql queries or updates, and emit the record values that downstream steps should receive.

## Related topics

- [Migration step configuration](../configuration.md#transform-and-filter-semantics) — transform and filter behavior, filters, and row `Id` handling.
- [Connections and callbacks](./connections-and-callbacks.md) — connection ownership and lifetime.
- [Recovery and replay](./recovery-and-replay.md) — resuming runs and rerunning the same transform definition.
