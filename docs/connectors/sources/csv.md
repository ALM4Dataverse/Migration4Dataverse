# CSV source

The `file` source with `Format.Type = 'csv'` reads records incrementally using CSV parsing rules. The CSV file format is selected independently from filesystem access. Format option names are case-insensitive when deserialized. A `DirectoryInfo` connection supplies the root directory and requires a relative `Path`; a `FileInfo` names the exact input file and does not use `Path`.

## Configuration example

```powershell
Source = @{
    Type = 'file'
    Format = @{
        Type = 'csv'
        Options = @{
            Delimiter = ','
            HasHeaderRecord = $true
            Columns = @('SourceId', 'DataverseId', 'Name')
            ColumnTypes = @{ DataverseId = 'guid' }
            EmptyFieldAsNull = $true
        }
    }
    ConnectionId = 'input-files'
    Path = 'customers.csv'
    Key = 'SourceId'
    Id = 'DataverseId'
}
```

If `HasHeaderRecord` is false, declare the input column names using `Headers`. `Columns` projects the source to selected fields; omitted or null means all columns. `ColumnTypes` converts selected input fields. Null handling and culture affect parsing. Invalid encoding, malformed values, or inconsistent field counts fail the read.

The source detects the file's record separator (`LF`, `CRLF`, or `CR`) before parsing, independent of the operating system. This accepts CSV files produced by Windows tools such as `Export-Csv` even when the target writer's `NewLine` default is `LF`; `NewLine` controls writer output, not source parsing.

## Format options

Defaults are shown below. Options marked **Shared** affect both CSV sources and CSV targets with the same meaning (listed here because they control parsing too); **Source** options apply only when reading. `ColumnTypes` accepts `string` (default), `bool`/`boolean`, `byte`, `short`/`int16`, `int`/`int32`, `long`/`int64`, `float`/`single`, `double`, `decimal`, `guid`, `date`, `datetime`, `datetimeoffset`, `json`, and `binary`.

| Option | Default | Applies to | Source behavior |
|---|---|---|---|
| `Delimiter` | `,` | Shared | Field separator; must be non-empty. |
| `Quote` | `"` | Shared | One-character quote delimiter. |
| `Escape` | `"` | Shared | One-character escape character. |
| `Encoding` | `utf-8` | Shared | .NET encoding name; UTF encodings and installed code pages are supported. Invalid sequences fail rather than being replaced. |
| `DetectEncodingFromByteOrderMarks` | `true` | Source | Detect a source-file byte order mark. |
| `HasHeaderRecord` | `true` | Source | Read the first record as headers. When false, `Headers` is required. |
| `Headers` | `null` | Source | Declared names when the file has no header row. |
| `Columns` | `null` | Source | Projection; omitted means all input columns. |
| `ColumnTypes` | `{}` | Source | Case-insensitive field-to-type conversions. |
| `BinaryColumns` | `[]` | Source | Columns containing relative sidecar file references; each must be selected by `Columns`. |
| `NullValues` | `[]` | Source | Exact source values treated as null. |
| `EmptyFieldAsNull` | `false` | Source | Treat empty input fields as null. |
| `Culture` | `InvariantCulture` | Source | Culture used for culture-sensitive numeric and date conversions. |
| `IgnoreBlankLines` | `true` | Source | Ignore blank input lines. |
| `AllowComments` | `false` | Source | Enable comment-line handling. |
| `Comment` | `#` | Source | One-character comment marker. |
| `DetectColumnCountChanges` | `true` | Source | Fail if row field counts differ from the header or configuration. |
| `TrimOptions` | `None` | Source | CSV trim behavior: `None`, `Trim`, or `InsideQuotes`. |

Target-only options (`WriteHeaderRecord`, `EmitByteOrderMark`, `NewLine`, `NullValue`, `QuoteAllFields`, and `ColumnsByStep`) are listed on the [CSV target page](../targets/csv.md).

`Headers`, `Columns`, `BinaryColumns`, and each step-specific column list must contain unique, non-empty names.

| Logical source value | Type in the PowerShell mapping |
|---|---|
| Default field | `System.String` |
| `bool` / `boolean` | `System.Boolean` |
| Integer conversions | JSON integer, normally `System.Int64` in the mapping; the configured integer width is not preserved across the JSON batch boundary |
| `float`/`single`, `double`, `decimal` | JSON number, normally `System.Double` in the mapping |
| `guid` | `System.String` |
| `date`, `datetime`, `datetimeoffset` | `System.DateTime` for ISO-formatted values after default PowerShell JSON parsing |
| `json` | Hashtable / array / scalar matching the parsed JSON value |
| `binary` | Base64 `System.String` after JSON transport |
| `BinaryColumns` reference | `System.String`, then `MigrationBinaryValue` in the source mapping |

`Format.Options.BinaryColumns` fields are relative sidecar paths, not Base64. They must be present in `Format.Options.Columns` when it is configured and are kept as strings regardless of `ColumnTypes`; the source step then resolves them to file-backed values. See [binary values and sidecar files](../../concepts/binary-values-and-sidecars.md).
