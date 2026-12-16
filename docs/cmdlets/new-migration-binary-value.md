# New-M4dMigrationBinaryValue

Creates a file-backed binary value for use in a migration source callback or mapping. Binary values are staged outside the migration database; only a small, versioned reference is stored in migration batches.

## Syntax

```powershell
New-M4dMigrationBinaryValue -FilePath <string> -StagingRoot <string> [-FileName <string>] [-ContentType <string>]
New-M4dMigrationBinaryValue -InputStream <Stream> -StagingRoot <string> [-FileName <string>] [-ContentType <string>]
New-M4dMigrationBinaryValue -Bytes <byte[]> -StagingRoot <string> [-FileName <string>] [-ContentType <string>]
New-M4dMigrationBinaryValue -Base64 <string> -StagingRoot <string> [-FileName <string>] [-ContentType <string>]
```

The engine supplies a staging root to callbacks and scripts through a context object. How you reach it depends on where you are creating the binary value:

| Where you create the value | Callback/script parameters | Staging root expression |
|---|---|---|
| Custom source `Callback` | `param($Connection, $Cursor, $PageSize, $StepId, $Path, $BinaryContext)` | `$BinaryContext.StagingRoot` |
| Transform `Script` with no transform connection | `param($row, $BinaryContext)` | `$BinaryContext.StagingRoot` |
| Transform `Script` with a connection (`Transform` type `sqlite`, `duckdb`, or `dataverse`) | `param($row, $connection, $BinaryContext)` | `$BinaryContext.StagingRoot` |
| Custom target `Callback` | `param($Connection, $Records, $Context)` | `$Context.BinaryStagingRoot` |

For example, a plain transform that stages a decoded value can use:

```powershell
Script = {
    param($row, $BinaryContext)
    New-M4dMigrationBinaryValue -Base64 $row.ContentBase64 -StagingRoot $BinaryContext.StagingRoot `
        -FileName 'attachment.pdf'
}
```

Older custom source callbacks that declare only the original five parameters before `$BinaryContext` continue to work; see [upgrade notes](../upgrade-notes.md#custom-source-callbacks) if you are updating one to create binary values.

## Streaming and transformations

`-FilePath` and `-InputStream` copy content to staging with a stream; they do not hold the complete file in memory. `-Bytes` and `-Base64` accept already-materialized values.

The returned `MigrationBinaryValue` supports:

| Member | Description |
|---|---|
| `OpenRead()` | Open a readable stream over the staged bytes. |
| `CreateWriter(FileName, ContentType)` | Create a staged output stream for a mapped or modified value; call `Complete()` to produce a new value. |
| `EncodeBase64()` / `DecodeBase64()` | Encode or decode to another staged value without keeping the complete value in memory. Decoding preserves the file name and content type metadata. |
| `OpenBase64Read()` | Read the Base64 representation as a stream. |
| `ToBase64String()` | Return a Base64 string. This intentionally materializes a string and is best reserved for APIs that require it. |
| `DetectMimeType()` | Inspect a small prefix, then use the file extension when available. |
| `[MigrationBinaryValue]::SerializeJson(value, stagingRoot)` / `DeserializeJson(type)` | Serialize JSON directly to a staged stream or deserialize from the staged stream. |

Returning a binary value unchanged from a mapping passes the same content and metadata along. To replace it, create a writer, stream the new bytes into it, and return the value from `Complete()`. Staged values remain available while a run may be resumed after failure or cancellation; successful non-preview runs remove their run-specific staging directory.

> [!IMPORTANT]
> A failed or cancelled run's binary staging files are local to the machine and filesystem used by `Invoke-M4dMigration`. Resume the run with access to the same staging directory; do not remove it before the run is complete.
