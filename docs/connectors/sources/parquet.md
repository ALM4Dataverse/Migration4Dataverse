# Parquet source

The `file` source with `Format.Type = 'parquet'` reads the embedded Parquet schema and loads one row group at a time. The source rejects any row group exceeding `Format.Options.MaxSourceRowGroupRows`; records emitted to the migration graph must serialize as JSON objects. Use a `DirectoryInfo` connection with a relative `Path`, or a `FileInfo` connection to name the exact input file and omit `Path`.

## Configuration example

```powershell
Source = @{
    Type = 'file'
    Format = @{
        Type = 'parquet'
        Options = @{
            Columns = @('SourceId', 'DataverseId', 'Name')
            MaxSourceRowGroupRows = 100000
            TreatByteArrayAsString = $false
        }
    }
    ConnectionId = 'input-files'
    Path = 'customers.parquet'
    Key = 'SourceId'
    Id = 'DataverseId'
}
```

## Format options

Options are case-insensitive when deserialized. The source reads schema and column types from the Parquet file itself. Options marked **Shared** are also used when writing Parquet and have the same meaning; **Source** options apply only to reading.

| Option | Default | Applies to | Source behavior |
|---|---|---|---|
| `MaxSourceRowGroupRows` | `250000` | Source | Maximum accepted row group size. An oversized group fails. |
| `TreatByteArrayAsString` | `false` | Shared | Treat Parquet byte arrays as text when reading values. |
| `TreatBigIntegersAsDates` | `false` | Shared | Interpret large integer values as dates. |
| `UseDateOnlyTypeForDates` | `true` | Shared | Read dates as date-only values (`DateOnly`). |
| `Columns` | `null` | Source | Projection; omitted means all data fields. |
| `BinaryColumns` | `[]` | Source | String fields containing relative sidecar file references; each must be selected by `Columns`. |

Writer-only options (`CompressionMethod`, `CompressionLevel`, `TargetRowGroupSize`, `DictionaryEncodingThreshold`, `DictionaryEncodingSampleSize`, `SchemaByStep`) are listed on the [Parquet target page](../targets/parquet.md).

The source emits JSON-compatible objects and converts supported primitive and date values. Use `Columns` to limit the projected fields and reduce row size.

| Parquet logical value | Type in the PowerShell mapping |
|---|---|
| `string` | `System.String` |
| `json` | `System.String` containing the JSON text |
| `bool`, integer widths, `float`, `double`, `decimal` | `Boolean`, `Int64` for integers, and `Double` for fractional JSON numbers |
| `guid` | `System.String` |
| `date`, `datetime` | `System.DateTime` for ISO-formatted values after default PowerShell JSON parsing |
| `binary` | Base64 `System.String` after JSON transport |
| `BinaryColumns` reference | `System.String`, then `MigrationBinaryValue` in the source mapping |

Sidecar reference fields must have a Parquet string schema. See [binary values and sidecar files](../../concepts/binary-values-and-sidecars.md).
