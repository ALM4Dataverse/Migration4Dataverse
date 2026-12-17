# Documentation

The self-contained CLI is the recommended way to install and run migrations. The PowerShell module and cmdlet references are for advanced interactive use and custom integrations. The developer guides describe repository internals.

## How it compares

Migration4Dataverse is one option for moving data into Dataverse. The best choice
depends on data size and complexity, who will maintain the migration, how much
transformation you need, and what tools and support your organization already uses.

| Approach | Good fit | Trade-offs to consider |
| --- | --- | --- |
| Migration4Dataverse | Dataverse migrations described in reviewable `.m4d` files, mixing files, databases, APIs, SaaS services, SharePoint, and Dataverse; custom PowerShell mappings; local run history and recovery; binary attachments | Early proof of concept, not production-ready; single-machine, not a distributed scale-out service; requires editing PowerShell definitions and testing; no visual designer; not full SSIS or KingswaySoft feature parity |
| Built-in Data Import Wizard or Configuration Migration Tool | Small, schema-matched transfers of reference or configuration data between environments | Limited filtering, transformation, ordering, and error handling for business data; not intended for large or complex data migrations |
| SSIS with a Dataverse connector such as KingswaySoft | Teams already using SQL Server or SSIS, visual ETL packages, existing enterprise support, or many ETL transformations | Requires SQL Server, SSIS, a suitable host, and connector licensing; large loads can still need tuning; another platform to operate |
| Scribe, Azure Data Factory, or another cloud ETL service | Visual mapping, managed or cloud execution, enterprise scheduling and monitoring, a supported commercial product | Service and licensing cost; a separate platform to configure and operate; custom Dataverse logic may still need scripts or extensions |
| A custom script or console application | A simple one-off move, or fully custom logic where you already have developers and a runtime | You build batching, dependency ordering, run history, retries, recovery, and binary-file handling yourself; effort grows with each project |

For complex or high-volume moves, an established ETL platform may fit better. For
small, one-off configuration transfers, the built-in import tools can be simpler.
Migration4Dataverse is aimed at teams that want a lightweight local engine whose
migration logic can be reviewed in Git and extended in PowerShell without compiling an
extension or operating SSIS.

## Common questions

### Is Migration4Dataverse ready for production migrations?

No. It is an early proof of concept, not a production-ready migration product. Test
migrations and recovery on a copy of your data in a non-production environment first,
and keep backups and an independent way to validate the target records.

### Do I need SSIS, SQL Server, an Azure subscription, or PowerShell installed?

No, to run a migration with the self-contained `m4d` CLI. The release bundles its
runtime and modules, and embedded SQLite and DuckDB provide local staging and SQL
processing. You do not need SSIS, a separate SQL Server, or an Azure-hosted service.
The prepared Dataverse example also runs a PowerShell setup script; that prerequisite
belongs to the setup script, not to the CLI. See the [CLI guide](./cli.md).

### Why not use the Configuration Migration Tool or Data Import Wizard?

For a small transfer of reference or configuration data where the source and target
schemas match, a built-in tool may be quicker and easier than writing a migration file.
They are not intended for large business-data migrations, and they offer less control
over filtering, transformations, dependency order, batching, and retryable failures.
Use Migration4Dataverse when those behaviors matter; use the simpler tool when they
do not.

### Why not use SSIS, KingswaySoft, Scribe, or Azure Data Factory?

They are established platforms with visual designers, broad connector catalogs,
enterprise operations, and commercial support. If your organization already uses one,
or needs distributed scale-out, a managed execution service, or vendor support, those
tools may be the better choice. Migration4Dataverse does not aim for full SSIS or
KingswaySoft feature parity. It offers a smaller, local, Git-friendly option for
Dataverse-focused migrations where PowerShell definitions and built-in recovery are a
good fit.

### Why not write a custom script or console application?

Writing your own migration is reasonable for a simple one-off job, and it gives you
total control. Migration4Dataverse still uses PowerShell for mappings and custom
steps, but it supplies the mechanics around them: bounded batching, dependency
coordination, persisted run history, retries, checkpoints, recovery commands, a local
dashboard, connector adapters, and streaming file or attachment handling. Choose the
custom script when the migration is small and self-contained; choose this engine when
you do not want to rebuild those mechanics for each migration.

### Is this a replacement for real-time integration?

No. Migration4Dataverse runs a defined batch migration from a `.m4d` file and keeps
local run state. It is not a real-time synchronization or integration service. For
ongoing record sync between systems, use an integration platform, connectors, or
another service designed for that purpose.

### Can it migrate millions of records or run across multiple machines?

It can stream large files and process records in bounded batches with parallel workers,
but one run is coordinated on one machine. It is not a distributed scale-out platform.
Test with a representative volume on a non-production environment, then tune
[batching and backpressure](./concepts/batching.md). If you need multi-machine
execution or high availability, use a platform designed for that instead.

### Do I need to know PowerShell?

You need to be comfortable editing a PowerShell hashtable. A starter file created by
`m4d new-file` shows the structure, and ordinary migrations can copy and adapt the
[examples](../examples/dataverse/example.m4d). Complex mappings, filters, and callbacks
are PowerShell script blocks, so they need basic PowerShell knowledge. If your team
needs a visual, no-code designer, choose a tool that provides one.

### Can it move data between two Dataverse environments or from other systems?

Yes, within its current connectors. A source can be Dataverse, local files, object
storage, SQL databases, MongoDB, SharePoint, HTTP/OData, Salesforce, HubSpot, Zendesk,
or ServiceNow; a target can be Dataverse, local files, object storage, SQL databases,
MongoDB, SharePoint, or a custom PowerShell callback. Some SaaS connectors are
source-only. See the [source](./connectors/sources/README.md) and
[target](./connectors/targets/README.md) connector lists for exact support.

### How do failures, reruns, and recovery work?

Each run records its state locally, including steps, batches, errors, and optional
captured rows. You can inspect a run, edit and retry a row, replay failed batches, or
resume the same run ID with the same migration definition. See
[recovery and replay](./concepts/recovery-and-replay.md) and the
[dashboard guide](./cmdlets/migration-dashboard.md) for the practical workflow and
important safety limits.

## Start here: CLI users

- [Standalone CLI](./cli.md) - download and run the self-contained executable, define a `.m4d` file, and use CLI commands.
- [Repository README](../README.md) - quick start, motivations, features, and runnable examples.

### Define a migration

- [Migration basics](./concepts/migration-basics.md) — what sources, transforms, filters, targets, and connections mean.
- [Step configuration](./configuration.md) — supported step types, storage connectors and independent file formats, common properties, connections, and callback shapes.
- [SQL transforms](./concepts/sql-transforms.md) — managed SQLite/DuckDB transform modes, parameter binding, staging tables, lineage columns, and Dataverse transforms.
- [Dependencies](./concepts/dependencies.md) — row flow, keyed source relationships, joins, and completion barriers.
- [Recovery and replay](./concepts/recovery-and-replay.md) — resuming runs, inspecting failures, editing or replaying failed work, and side-effect safety.
- [Connections and callbacks](./concepts/connections-and-callbacks.md) — connection types, ownership, and PowerShell callback rules.
- [Binary values and sidecar files](./concepts/binary-values-and-sidecars.md) — logical value types, streaming binary values, and structured-file attachment round-tripping.

### Choose connectors

- [File formats](./connectors/file-formats.md) — choose a file format independently from local file or object-storage access, including custom streaming formats.
- [Source connectors](./connectors/sources/README.md) — file and binary content, SQL database, object storage, HTTP/OData, Salesforce, SharePoint, HubSpot, Zendesk, ServiceNow, MongoDB, Dataverse, and custom readers.
- [Target connectors](./connectors/targets/README.md) — file and binary content, SQL database, object storage, SharePoint, MongoDB, Dataverse, and custom writers.
- [Dataverse source](./connectors/sources/dataverse.md) and [Dataverse target](./connectors/targets/dataverse.md) — Migration4Dataverse-specific behavior and links to the upstream command references.

### Run and monitor

- [Migration dashboard](./cmdlets/migration-dashboard.md) — open the dashboard, read progress, inspect failures, browse captured rows and lineage, and queue recovery actions.
- [Run inspection and recovery](./cmdlets/migration-inspection-and-recovery.md) — inspect persisted status, errors, and rows or queue recovery from the CLI or PowerShell.
- [Batching and backpressure](./concepts/batching.md) — tune batch sizes, concurrency, and queue limits for your data and services.

## Advanced PowerShell interface

Use the module when you want an interactive PowerShell workflow, custom orchestration, or direct cmdlet access:

- [Cmdlets and functions](./cmdlets/README.md) — command index.
- [Invoke-M4dMigration](./cmdlets/invoke-migration.md) — run, resume, preview, and debug capture.
- [New-M4dMigrationFile](./cmdlets/new-migration-file.md) — create a commented `.m4d` definition template.
- [PowerShell reference](./reference.md) — supported migration contract, organized by topic, including the callback node reference.
- [Upgrade notes](./upgrade-notes.md) — short notes for behavior that changed after earlier preview releases.

> [!NOTE]
> Dataverse query, write, authentication, and connection options belong to `Rnwood.Dataverse.Data.PowerShell`. The connector guides link to its cmdlet references and concepts instead of duplicating their full option lists.

## Developers and contributors

The C# engine is an internal implementation, not a supported public C# API. These guides are for people changing or testing this repository:

- [Developer documentation](./dev/README.md) — entry point for implementation material.
- [Engine overview](./dev/engine-overview.md) — internal scheduler, development, and test workflow.
- [Releasing](./dev/releasing.md) — module packaging, PowerShell Gallery publishing, and semantic-release workflow.
- [Architecture](./dev/architecture.md) — persistence, scheduling, recovery, and component boundaries.
- [Internal data-flow transformations](./dev/transformations/README.md) — the separate engine transformation pipeline, not `Invoke-M4dMigration` step types.
- [Feature plan](../PLAN.md) — implementation status and remaining work.
