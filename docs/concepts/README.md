# Migration concepts

Start with [Migration basics](./migration-basics.md) for a plain-language explanation of sources, transforms, filters, targets, and connections. Use the [step configuration reference](../configuration.md) for exact properties, then use these guides for specific operational questions:

- [SQL transforms](./sql-transforms.md) — managed SQLite/DuckDB transform styles, staging tables, lineage, and Dataverse transforms.
- [Dependencies](./dependencies.md) — when rows flow, when steps wait, and how keyed source relationships and joins behave.
- [Batching and backpressure](./batching.md) — batch size, concurrency, and queue tuning for your data and services.
- [Binary values and sidecar files](./binary-values-and-sidecars.md) — common connector value types, file-backed binary transformations, and CSV/JSONL/Parquet attachment round-tripping.
- [Recovery and replay](./recovery-and-replay.md) — resuming runs, repairing failed work, and idempotent writes.
- [Connections and callbacks](./connections-and-callbacks.md) — runtime connection types, ownership, and embedded PowerShell callback rules.

For Dataverse-specific command options, these guides link to the upstream `Rnwood.Dataverse.Data.PowerShell` documentation.
