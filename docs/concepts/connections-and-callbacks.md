# Connections and callbacks

Runtime connection values stay separate from step definitions. In a `.m4d` file, define them in `$Migration.Connections` or create or replace them in `PreRun` through `$context.Connections`. When calling `Invoke-M4dMigration` from PowerShell, you can instead pass the connection map separately with `-Connections`. Source and Target steps refer to entries by `ConnectionId`. Never place credentials, secrets, or live runtime objects in step configuration.

For Dataverse, create and authenticate the connection with `Rnwood.Dataverse.Data.PowerShell`. Migration4Dataverse supplies that connection to the module's source and target cmdlets; it does not replace the module's authentication or connection management. See the [Dataverse source](../connectors/sources/dataverse.md) and [Dataverse target](../connectors/targets/dataverse.md) guides for adapter details, and upstream [`Get-DataverseConnection`](https://github.com/ALM4Dataverse/Rnwood.Dataverse.Data.PowerShell/blob/main/Rnwood.Dataverse.Data.PowerShell/docs/Get-DataverseConnection.md), the [connections concept](https://github.com/ALM4Dataverse/Rnwood.Dataverse.Data.PowerShell/blob/main/docs/core-concepts/connections.md), and the [authentication guide](https://github.com/ALM4Dataverse/Rnwood.Dataverse.Data.PowerShell/blob/main/docs/getting-started/authentication.md) for full Dataverse connection options.

## Connection types

| Connector | Expected runtime connection |
|---|---|
| JSONL, CSV, Parquet source or target | `System.IO.DirectoryInfo` directory root or `System.IO.FileInfo` exact file |
| SQLite source or target | `FileInfo` naming the database, or `DirectoryInfo` plus a relative step `Path` |
| DuckDB source or target | `FileInfo` naming the database, or `DirectoryInfo` plus a relative step `Path` |
| SQL Server source or target | `Microsoft.Data.SqlClient.SqlConnection` |
| PostgreSQL source or target | `Npgsql.NpgsqlConnection` |
| MySQL source or target | `MySqlConnector.MySqlConnection` |
| Oracle source or target | `Oracle.ManagedDataAccess.Client.OracleConnection` |
| Azure Blob source or target | `BlobContainerClient` or `BlobServiceClient` |
| Amazon S3 source or target | `IAmazonS3` |
| ADLS Gen2 source or target | `DataLakeFileSystemClient` or `DataLakeServiceClient` |
| Google Cloud Storage source or target | `StorageClient` |
| HTTP or OData source | `Uri`, absolute URL string, or `HttpClient` |
| Salesforce, SharePoint, HubSpot, Zendesk, ServiceNow source | Authenticated `HttpClient` |
| SharePoint target | Authenticated Graph `HttpClient` |
| MongoDB source or target | `IMongoClient` or `IMongoDatabase` |
| SQLite or DuckDB Transform | No caller connection; the engine creates a run-and-step-specific database beside the migration database |
| Dataverse source or target | Connection object supported by `Rnwood.Dataverse.Data.PowerShell` |
| Custom source or target | Any non-null caller-provided object |

## Ownership and lifetime

- File and SQLite/DuckDB connectors use a `DirectoryInfo` plus a relative `Path`, or a `FileInfo` naming the exact file and omitting `Path`. The engine creates and owns SQLite/DuckDB database connections and loads their providers automatically.
- SQL database connectors use caller-supplied ADO.NET connections. The engine opens and closes them as needed but does not dispose caller connections or clients. Target writes on the same connection are serialized.
- Object-storage connectors use provider clients; HTTP sources use a `Uri`, URL string, or `HttpClient`; MongoDB uses an `IMongoClient` or `IMongoDatabase`. The caller owns these objects and their credentials.
- File and object-storage targets publish one complete output after the migration succeeds. Object-storage and SharePoint binary targets stage records locally and upload during finalization.
- SQLite and DuckDB transforms do not accept `ConnectionId`; their managed databases are isolated by provider, run ID, and step ID. Whole-dataset staging shares the transform's managed database. `Transform.InitializeSql` runs before any source records or target batches and should be safe to rerun when resuming.
- Custom connector callbacks execute in isolated PowerShell sessions created by the migration engine, not in the caller's interactive scope. Import modules with `ModulesToImport` or a custom connector's `Modules`; pass state through the supplied connection, callback arguments, or cursor rather than relying on interactive variables.

Dataverse source and target steps automatically load `Rnwood.Dataverse.Data.PowerShell` into those isolated sessions. The resolved connection is supplied to `Get-DataverseRecord` or `Invoke-DataverseSql`; do not set a separate connection in source `Options`.

Callback output is part of the protocol. Source callbacks emit one page object, and custom target callbacks emit exactly one Boolean `true` after a successful write. Diagnostics should use a non-output stream such as `Write-Verbose`; extra success-stream output is treated as invalid callback output.
