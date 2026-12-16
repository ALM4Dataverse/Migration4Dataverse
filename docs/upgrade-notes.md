# Upgrade notes

Short notes for behavior that changed after earlier preview releases.

## Custom source callbacks

Current custom source `Callback` scriptblocks receive a sixth argument, `$BinaryContext`, whose `StagingRoot` property is the folder to pass to [`New-M4dMigrationBinaryValue`](./cmdlets/new-migration-binary-value.md) when creating file-backed binary values. Existing callbacks that declare only the original five parameters (`$Connection`, `$Cursor`, `$PageSize`, `$StepId`, `$Path`) continue to work. Add `$BinaryContext` as the sixth parameter when an upgraded callback needs to create binary values from its connection data. New callbacks should declare all six parameters; see the [custom PowerShell source guide](./connectors/sources/custom.md).
