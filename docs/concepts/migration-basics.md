# Migration basics

A migration moves rows from one place to another. You describe the steps and how rows flow between them in a `.m4d` file, then run that file with `m4d run`. The self-contained CLI is the recommended entry point; the PowerShell module is available for advanced interactive use.

```sh
m4d run ./migration-job.m4d
```

## The main parts

| Step | What it does |
|---|---|
| **Source** | Reads rows from a file, database, Dataverse, an API, or a custom reader. |
| **Transform** (optional) | Changes a row, such as renaming fields, converting values, or building a target-shaped record. A transform can emit no rows, one row, or several rows for each input row. |
| **Filter** (optional) | Decides whether a row continues. A passing row keeps its original values; a row with no output or a falsey result is dropped. |
| **Target** | Writes rows to a file, database, Dataverse, or another destination. |

The simplest migration is a source feeding a target directly; transforms and filters are optional. A simple flow might read a CSV file, clean each row, and write the result to Dataverse:

```text
Any source (file, database, API, or Dataverse) -> Source
  -> Transform (optional) -> Filter (optional)
  -> Target -> Any target (file, database, Dataverse, or custom writer)
```

Each step has an `Id`. Its `Inputs` names the step or steps that provide its rows. The flow does not have to be one straight line: a source can feed multiple steps, and dependencies or joins can coordinate related data. See [step configuration](../configuration.md) for the full supported graph and [dependencies](./dependencies.md) for row relationships, joins, and wait-for-completion behavior.

## Connections: where steps find data

A source or target's `ConnectionId` is a name that points to a runtime value in `$Migration.Connections` or one initialized by the file's `PreRun` hook. For example, a step may say `ConnectionId = 'files'`, while the connection map associates `files` with a directory. A Dataverse connection ID points to an authenticated connection object. In a `.m4d` file, put these values in `$Migration.Connections` or create them in `PreRun`; when calling `Invoke-M4dMigration` directly from PowerShell, you can pass the map separately with `-Connections`.

The kind of object a connector expects depends on the connector. These are the common cases; the [connection types table](./connections-and-callbacks.md#connection-types) lists every connector and its exact runtime value.

| Connector | Runtime connection you provide |
|---|---|
| Local files and SQLite/DuckDB | A directory (plus the step's relative `Path`) or a file. For SQLite and DuckDB, the engine creates and owns the database connection. |
| SQL Server, PostgreSQL, MySQL, Oracle | An openable ADO.NET connection for that database. |
| Cloud object storage | The provider's client object. |
| HTTP, OData, and SaaS sources | A base URI or an authenticated `HttpClient`, depending on the connector. |
| MongoDB | An `IMongoClient` or `IMongoDatabase`. |
| Dataverse | A connection created with `Rnwood.Dataverse.Data.PowerShell`. |
| Custom callback | Any non-null object your callback understands. |

This keeps migration definitions separate from live objects and credentials. A `.m4d` file can create these values in `PreRun` before the CLI starts the graph. The [Dataverse source](../connectors/sources/dataverse.md) and [Dataverse target](../connectors/targets/dataverse.md) guides explain how this project works with the upstream module.

## Where to go next

- [Step configuration](../configuration.md) — exact step properties and transform/filter behavior.
- [Source connectors](../connectors/sources/README.md) and [target connectors](../connectors/targets/README.md) — supported data sources and destinations.
- [SQL transforms](./sql-transforms.md) — managed SQLite/DuckDB and Dataverse transform options.
- [Connections and callbacks](./connections-and-callbacks.md) — runtime connection ownership and custom PowerShell callbacks.
- [Dependencies](./dependencies.md) — keyed relationships, joins, and step completion barriers.
- [Standalone CLI](../cli.md) — recommended way to run and monitor migrations.
- [PowerShell reference](../reference.md) — supported migration contract for advanced module use.
