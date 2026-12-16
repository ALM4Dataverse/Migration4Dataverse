# Migration step configuration

Migration definitions are executable PowerShell `.m4d` files that assign one root `$Migration` hashtable. Native hashtables are the simplest way to define the graph. The definitions are not a standalone JSON or SSIS package. A migration is a graph of steps whose rows flow one way from sources through optional processing to targets; steps cannot form a loop.

Put the graph, named connections, run defaults, and optional lifecycle hooks in the `.m4d` file, then run it with the recommended CLI:

```sh
m4d run ./migration.m4d
```

The file defines `$Migration` and does not call the runner. Advanced PowerShell users can invoke the same file with [`Invoke-M4dMigration`](./cmdlets/invoke-migration.md).

> [!NOTE]
> Put live connection objects in `$Migration.Connections` (or create them in `PreRun` on `$context.Connections`), not in the step definitions. When calling `Invoke-M4dMigration` directly from PowerShell, you can pass the connection map separately with `-Connections`. This keeps credentials and runtime objects separate from the configuration used for run history and resume checks.

## A small migration

```powershell
$steps = @(
    @{
        Id = 'AccountsSource'
        Type = 'source'
        Inputs = @()
        Source = @{
            Type = 'file'
            Format = @{ Type = 'csv' }
            ConnectionId = 'files'
            Path = 'accounts.csv'
            Key = 'SourceId'
        }
    }
    @{
        Id = 'MapAccounts'
        Type = 'transform'
        Inputs = @('AccountsSource')
        Script = {
            param($row)
            @{
                new_sourceid = [string]$row.SourceId
                name = ([string]$row.Name).Trim()
            }
        }
    }
    @{
        Id = 'AccountsTarget'
        Type = 'target'
        Inputs = @('MapAccounts')
        Target = @{
            Type = 'dataverse'
            ConnectionId = 'crm'
            Table = 'account'
            Operation = 'Upsert'
            Options = @{ MatchOn = ,@('new_sourceid') }
        }
    }
)

$connections = @{
    files = [System.IO.DirectoryInfo]'/data/import'
    crm = $dataverseConnection
}

$Migration = @{
    Steps = $steps
    Connections = $connections
    RunOptions = @{
        DatabasePath = './migration.sqlite3'
        RunName = 'Account import'
    }
}
```

Save this as `migration.m4d`. Run it with `m4d run ./migration.m4d`; explicit CLI options override matching `RunOptions` defaults. Advanced PowerShell use is `Invoke-M4dMigration -Path ./migration.m4d`. In this example, `Options.MatchOn = ,@('new_sourceid')` passes one alternate-key group to the Dataverse target; see [Dataverse target matching](./connectors/targets/dataverse.md#operations-and-matching) for multiple groups.

## Node contract

Each node has a unique step `Id`, a `Type`, and an `Inputs` array. The step `Id` names the step in `Inputs` and in logs; do not confuse it with a row's optional `Id` field, which is record data. `Inputs` names the node or nodes that provide rows; it does not automatically join multiple inputs. A valid migration flows one way from a root source or root callback to a target or terminal callback without loops.

| Type | Inputs | Additional configuration |
|---|---|---|
| `source` | None for a root reader, or keyed source inputs | `Source`; optionally `DependsOn` for completion-only barriers. |
| `transform` | Exactly one | Inline `Script`, or a supported database-backed `Transform`. Transform steps are optional. |
| `filter` | Exactly one | Inline `Script`; truthy output retains the row. Filter steps are optional. |
| `append` | Two or more | Concatenates the input streams without matching or deduplicating rows. |
| `join` | Exactly two, ordered child/left then parent/right | `JoinType`, aliases, and ordered key pairs. |
| `target` | Exactly one | `Target`. A target can feed a `join`, or a matching SQLite/DuckDB `transform` in `whole_dataset` mode as a completion barrier. |
| `callback` | Root or one or more | Root callbacks also define `ReadBatches`; every callback defines `ExecuteBatch`. |

Every referenced step ID must exist. A node may have multiple consumers. `sort` and `merge` are not supported step types and are rejected during configuration validation.

## Shared step properties

| Property | Required | Description |
|---|---:|---|
| `ErrorRateThresholdPercent` | No | Inclusive maximum cumulative failed-row percentage for this step, from `0` to `100`. It overrides `Invoke-M4dMigration -MaxErrorRatePercent` (or `m4d run --max-error-rate-percent`); both default to `0`, which preserves stop-on-row-error behavior. |

The error rate is calculated from failed rows divided by succeeded plus failed rows across completed batches in that step. A threshold accepts row-level errors only; exhausted source-reader, handler, and infrastructure exceptions remain fatal. Downstream receives only dependency payloads explicitly emitted by the step; a handler that reports partial success must emit only the successful rows it intends downstream to process. Accepted errors remain visible and the run finishes as `CompletedWithErrors`.

## Source dependencies

`Inputs` declares row flow. Use a keyed source input when a source row refers to one or more parent **source** rows. Use a `join` node to combine a child stream with a source or Dataverse target stream. Use `DependsOn` only when a source or join must wait for another step to finish without receiving its rows.

```powershell
Inputs = @(
    @{
        Job = 'OrdersSource'
        Keys = @{ Child = 'OrderId'; Parent = 'OrderId' }
        RowsPerParent = 2
    }
)
```

The full rules for null keys, unmatched parents, fixed child counts, join ordering, and completion barriers are in the [dependency guide](./concepts/dependencies.md).

## Transform and Filter semantics

A `transform` step is optional and changes rows; a `filter` step is optional and keeps or drops rows. Both require exactly one upstream step in `Inputs`.

- A Transform `Script` receives one input row as `$row` and may emit zero, one, or multiple record objects. No output drops the row; multiple outputs expand it.
- A Filter `Script` uses PowerShell output truthiness. A truthy result passes the original row unchanged; no output or a falsey result drops it.
- A row's `Id` field is record data, separate from the step's `Id`. A source's `Source.Id` property names a source field to copy into each row's `Id` (commonly the target record GUID). Unless a Transform output supplies `Id`, it keeps the input row's `Id`. A Filter passes the row through unchanged, including its `Id`.
- Scripts run as source text in isolated PowerShell sessions. They do not capture variables from the caller's interactive scope.

Transforms come in three styles:

| Transform style | Configuration | Behavior |
|---|---|---|
| PowerShell script | `Script`, with no `Transform` map | Runs once per input row. |
| Managed SQLite or DuckDB | `Transform` with `Type = 'sqlite'` or `Type = 'duckdb'`; no `ConnectionId` | Creates a database in `.migration-transforms` beside the migration database, keyed by provider, run ID, and step ID. Supports a per-row PowerShell `Script` with a connection, DuckDB per-row SQL, per-batch SQL, and whole-dataset SQL. |
| Dataverse | `Transform = @{ Type = 'dataverse'; ConnectionId = 'crm' }` plus `Script` | Runs a PowerShell script per row against a Dataverse connection; the script receives `($row, $connection)`. |

For a managed SQLite or DuckDB database, `Transform.InitializeSql` runs on the database before any source records or target batches are processed; make it safe to rerun when resuming. `Transform.CommandTimeoutSeconds` defaults to `30`; `0` disables the timeout. SQL transforms use one read-only `SELECT` or `WITH` statement and preserve row lineage. In whole-dataset mode, set `Inputs` to one matching SQLite or DuckDB Target step, omit `ConnectionId` and `Path` from that staging Target, omit `ConnectionId` from the Transform, set `Transform.Key` to the stable result key, and optionally set `Transform.ExpectedRecordCount` (`CountQuery` is not supported in this mode). See [SQL transforms](./concepts/sql-transforms.md) for modes, parameter binding, the per-batch input table, and lineage columns.

## Source properties

Every source has a `Source` hashtable. See the [source connector index](./connectors/sources/README.md) for connector-specific settings.

| Property | Required | Description |
|---|---:|---|
| `Type` | Yes | `file`, `sqlite`, `duckdb`, `sqlserver`, `postgresql`, `mysql`, `oracle`, `azureblob`, `s3`, `adlsgen2`, `gcs`, `http`, `odata`, `salesforce`, `sharepoint`, `hubspot`, `zendesk`, `servicenow`, `mongodb`, `dataverse`, or `custom`. |
| `Format` | File and object-storage sources | Required descriptor with `Type` (`jsonl`, `csv`, `parquet`, `excel`, `binary`, or `custom`) and optional format `Options`. Custom formats can also declare `Extensions`, source `Identity`, and a `Read` scriptblock; see [object storage and custom formats](./connectors/object-storage.md#custom-formats). |
| `ConnectionId` | Yes | Key in the connection map: `$Migration.Connections` in the `.m4d` file (optionally filled by `PreRun`), or `-Connections` when calling `Invoke-M4dMigration` from PowerShell. File and SQLite/DuckDB sources expect a `DirectoryInfo` or `FileInfo`; SQL Server, PostgreSQL, MySQL, and Oracle expect a matching ADO.NET `DbConnection`; object-storage sources expect the provider client; HTTP sources expect a `Uri`, absolute URL string, or `HttpClient`; Salesforce, SharePoint, HubSpot, Zendesk, and ServiceNow sources expect an authenticated `HttpClient`; MongoDB sources expect an `IMongoClient` or `IMongoDatabase`. The [connection types table](./concepts/connections-and-callbacks.md#connection-types) lists the canonical runtime values. |
| `Path` | File, object-storage, and HTTP sources | File sources use an exact filename relative to the source directory; object-storage sources use an object prefix; HTTP sources use a URL or relative path. Omit it for a `FileInfo`, SQL database, API source, MongoDB, or Dataverse source. An optional custom-source path is passed to the callback; omitted means an empty string. |
| `Key` | Yes | Stable field used to order and checkpoint source rows. Root source keys must be non-empty, unique, and strictly increasing. Dataverse uses case-insensitive ordinal order. |
| `Id` | No | Source field copied to each row's `Id` field, commonly the target record GUID. This is separate from the step's `Id`. |
| `ExpectedRecordCount` | No | Positive expected row count. It takes precedence over a connector's count provider and is checked when reading completes. |
| `Options` | No | Connector/provider-specific options. Format settings belong in `Format.Options`; file sources do not accept storage `Options`. See the linked source guide. |
| `ResolveBinaryReference` | CSV, JSON Lines, or Parquet | Optional scriptblock to resolve a field declared in `Format.Options.BinaryColumns`; see [binary values and sidecar files](./concepts/binary-values-and-sidecars.md). |
| `Partitions` | Dataverse root source | Explicit parallel query partitions; each partition has a stable `Id` and optional `Options` overrides. See the [Dataverse source guide](./connectors/sources/dataverse.md#parallel-source-partitions). |
| `Custom` | Custom source | Callback definition; see [custom sources](./connectors/sources/custom.md). |

For row-linked child sources, rows are staged and ordered by their parent relationships; the source file itself need not be sorted by those parent keys. Parent source keys must be unique. See [recovery and replay](./concepts/recovery-and-replay.md) for stable-source requirements.

## Target properties

Every target has a `Target` hashtable. See the [target connector index](./connectors/targets/README.md) for connector-specific settings.

| Property | Required | Description |
|---|---:|---|
| `Type` | Yes | `dataverse`, `file`, `sqlite`, `duckdb`, `sqlserver`, `postgresql`, `mysql`, `oracle`, `azureblob`, `s3`, `adlsgen2`, `gcs`, `sharepoint`, `mongodb`, or `custom`. |
| `Format` | File and object-storage targets | Required descriptor with `Type` (`jsonl`, `csv`, `parquet`, `binary`, or `custom`) and optional format `Options`. Custom formats can also declare `Extensions`, `ContentType`, and a `Write` scriptblock; see [object storage and custom formats](./connectors/object-storage.md#custom-formats). |
| `ConnectionId` | Yes, except managed staging targets | Key in the connection map: `$Migration.Connections` in the `.m4d` file (optionally filled by `PreRun`), or `-Connections` when calling `Invoke-M4dMigration` from PowerShell. File and SQLite/DuckDB targets expect a `DirectoryInfo` or `FileInfo`; SQL Server, PostgreSQL, MySQL, and Oracle expect a matching ADO.NET `DbConnection`; object-storage targets expect the provider client; SharePoint targets expect an authenticated Graph `HttpClient`; MongoDB targets expect an `IMongoClient` or `IMongoDatabase`. SQLite or DuckDB staging targets used by a whole-dataset transform omit `ConnectionId` because the engine manages their database. See the [connection types table](./concepts/connections-and-callbacks.md#connection-types). |
| `Path` | File and object-storage targets | Exact filename relative to the target directory, or the object key/prefix for object storage. Binary filesystem targets publish one file; binary object-storage targets append each record's key to the prefix. Omit it for a `FileInfo`, SQL database, MongoDB, SharePoint, or Dataverse target. Whole-dataset database staging targets omit both `ConnectionId` and `Path`. An optional custom-target path is exposed as `Context.TargetPath`; omitted means an empty string. |
| `Table` | Dataverse, SQL database, and MongoDB targets | Dataverse logical table, SQL table, or MongoDB collection name. |
| `Operation` | No | Defaults to `Upsert` for Dataverse and `Write` for other targets. SQL database targets ignore it and use `KeyColumns` to choose upsert vs insert-only. |
| `BatchSize` | No | Positive fixed target override. Non-Dataverse targets otherwise inherit `Invoke-M4dMigration -BatchSize` (CLI `--batch-size`); Dataverse targets default independently to 10 and are limited to 1,000 rows. |
| `MaxConcurrency` | Dataverse only | Optional positive per-target concurrency cap. When omitted, the target uses its connection's recommended identity budget. |
| `Options` | No | Connector/provider-specific settings, such as database schema/key definitions, object-storage prefix/bucket, HTTP pagination, MongoDB filter/key columns, or Dataverse matching keys. Format settings belong in `Format.Options`; file targets do not accept storage `Options`. See the linked connector guides. |
| `CreateBinaryReference` | CSV, JSON Lines, or Parquet | Optional scriptblock to choose a relative sidecar path for top-level binary fields; see [binary values and sidecar files](./concepts/binary-values-and-sidecars.md). |
| `Custom` | Custom target | Callback definition; see [custom targets](./connectors/targets/custom.md). |

## Callback nodes

Callback steps are an advanced integration hook for custom batch readers or batch handlers. A root callback has no `Inputs` and defines `ReadBatches` and `ExecuteBatch`. A dependent callback has one or more `Inputs` and defines only `ExecuteBatch`.

`ReadBatches` receives a checkpoint object, the resolved source connection, and a cursor; it returns at most one work batch per call, and no output ends the reader. `ExecuteBatch` receives a stored batch object plus the resolved source and target connections, and must emit exactly one batch result object. Set optional `SourceConnectionId` and `TargetConnectionId` on the step to resolve those connections from `$Migration.Connections` (or PowerShell `-Connections`); an unset connection is `$null`.

For row-level retry, a callback can report the exact failed input rows with zero-based record indexes so an operator can edit and retry only those rows; see [recovery and replay](./concepts/recovery-and-replay.md#repairing-failed-work) and the [callback node reference](./reference.md#callback-node-reference). A callback can also return dependency output with `RequiredBatchIds` to wait for additional parent batches; this is an explicit batch wait rule, not a record join. See [dependencies](./concepts/dependencies.md#callback-multi-parent-prerequisites).

The exact type names, members, payload rules, and debug-stage fields are listed in the [callback node reference](./reference.md#callback-node-reference).

## Connection map and history

Connection IDs resolve against the connection map. In a `.m4d` file, define values in `$Migration.Connections` or create them in `PreRun`; when calling `Invoke-M4dMigration` from PowerShell, `-Connections` supplies the map separately. Reusing an ID shares the same runtime object; database connection IDs must resolve consistently to the same provider and database path. A typed Dataverse source or target may use one connection object or an array of `ServiceClient` objects:

```powershell
$connections = @{
    crm = @($crmAsUserA, $crmAsUserB)
}
```

The array is a per-run pool for typed Dataverse Sources and Targets; the same `ConnectionId` shares the pool across both. It is not supported for other connector types, callbacks, or Dataverse transforms. Pool members must target the same organization and use the same `MaxRetryCount`. Connections for the same Dataverse user identity share one concurrency budget, based on the connection's recommended degree of parallelism (falling back to 4); requests are distributed to identities with capacity and wait when all are full. Pooled `Cds4Sql` sources must set `MaxDegreeOfParallelism = 1`. See the [Dataverse source](./connectors/sources/dataverse.md#connection-pools-and-request-balancing) and [Dataverse target](./connectors/targets/dataverse.md#connections-and-request-balancing) guides for user-facing behavior, and the [developer architecture guide](./dev/architecture.md) for internals.

The caller owns SQL database, object-storage, HTTP, MongoDB, custom, and Dataverse connection creation, credentials, lifetime, and disposal; the engine disposes only its temporary pool wrapper and any client it creates from a URI. File targets stage batches and atomically publish output before the run is marked successful; object-storage and SharePoint binary targets stage records locally and upload files during finalization. SQLite and DuckDB transform connections are engine-owned and are stored under `.migration-transforms` beside the migration database.

The store records a sanitized snapshot of the graph and safe connection properties for run history and configuration previews. Redaction is best-effort; do not put credentials or secrets in step definitions. See [`Get-M4dMigrationRun`](./cmdlets/get-migration-run.md), the [dashboard guide](./cmdlets/migration-dashboard.md), and [connections and callbacks](./concepts/connections-and-callbacks.md).
