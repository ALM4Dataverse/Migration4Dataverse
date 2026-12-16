# CSV target

The `file` target with `Format.Type = 'csv'` writes the complete step output to one CSV file. Batches are staged separately and combined in sequence after the migration succeeds, with at most one header row. Configure `Format.Options.ColumnsByStep` to define the output columns and their order for every CSV target step. Format option names are case-insensitive when deserialized.

## Configuration example

```powershell
Target = @{
    Type = 'file'
    Format = @{
        Type = 'csv'
        Options = @{
            ColumnsByStep = @{
                Customers = @('Id', 'name', 'category')
            }
            WriteHeaderRecord = $true
            NullValue = ''
            QuoteAllFields = $false
        }
    }
    ConnectionId = 'output-files'
    Path = 'customers.csv'
    Operation = 'Write'
}
```

## Format options

Defaults are shown below. Options marked **Shared** affect both CSV sources and CSV targets with the same meaning; **Target** options apply only when writing. Values written to CSV come from the mapped record values; type conversions such as `ColumnTypes` are configured on the [CSV source page](../sources/csv.md).

| Option | Default | Applies to | Target behavior |
|---|---|---|---|
| `Delimiter` | `,` | Shared | Field separator; must be non-empty. |
| `Quote` | `"` | Shared | One-character quote delimiter. |
| `Escape` | `"` | Shared | One-character escape character. |
| `Encoding` | `utf-8` | Shared | .NET encoding name; UTF encodings and installed code pages are supported. Invalid character sequences fail. |
| `EmitByteOrderMark` | `false` | Target | Emit the selected encoding's preamble when enabled. |
| `WriteHeaderRecord` | `true` | Target | Include one configured column-name header at the beginning of the output file. |
| `BinaryColumns` | `[]` (auto-detect) | Target | When set, restrict sidecar output to these top-level binary fields; each must be included in `ColumnsByStep`. |
| `NullValue` | `""` | Target | Text written for a null field. |
| `NewLine` | LF (`\n`) | Target | Output record separator. Allowed: LF, CR, CRLF. |
| `QuoteAllFields` | `false` | Target | Quote every output field. |
| `TrimOptions` | `None` | Target | Parser trim behavior: `None`, `Trim`, or `InsideQuotes`. |
| `ColumnsByStep` | `null` | Target | Required output schema: step ID maps to ordered output field names. |

Source-only options (`DetectEncodingFromByteOrderMarks`, `HasHeaderRecord`, `Headers`, `Columns`, `ColumnTypes`, `NullValues`, `EmptyFieldAsNull`, `Culture`, `IgnoreBlankLines`, `AllowComments`, `Comment`, `DetectColumnCountChanges`) are described on the [CSV source page](../sources/csv.md).

`ConnectionId` must resolve to a `DirectoryInfo` or `FileInfo`. With a directory, `Path` names the exact output file relative to that directory; with a `FileInfo`, omit `Path`. `Format.Options.ColumnsByStep` must contain a non-empty, unique column list for each step written by the CSV target. A missing target step entry fails finalization. The target serializes mapped records in the declared column order and atomically replaces its destination during the scheduler's completion phase; multiple file targets are not a cross-file transaction.

| Logical mapped value | CSV output behavior |
|---|---|
| Null | Written as `NullValue`. |
| Boolean, integer, number, text, GUID, date/time | Written as one escaped CSV text field using the value's JSON text; GUID and date/time values are text. |
| Object / array | Written as JSON text in one field. |
| `MigrationBinaryValue`, `byte[]`, readable `Stream` | Written as a relative sidecar reference (not Base64) when top-level in a selected column. |

See [binary values and sidecar files](../../concepts/binary-values-and-sidecars.md) for round-trip configuration.
