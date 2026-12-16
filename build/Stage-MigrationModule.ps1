[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version,

    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repositoryRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$moduleSourceDirectory = Join-Path $repositoryRoot 'src/Migration4Dataverse'
$engineOutputDirectory = Join-Path $repositoryRoot 'src/Migration4Dataverse.Engine/bin/Release/net10.0'

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $repositoryRoot 'artifacts/Migration4Dataverse'
}
$OutputPath = [System.IO.Path]::GetFullPath($OutputPath)

$engineAssemblyPath = Join-Path $engineOutputDirectory 'Migration4Dataverse.Engine.dll'
if (-not (Test-Path -LiteralPath $engineAssemblyPath -PathType Leaf)) {
    throw "The Release engine output was not found at '$engineAssemblyPath'. Build Migration4Dataverse.slnx in Release configuration first."
}

$manifestSourcePath = Join-Path $moduleSourceDirectory 'Migration4Dataverse.psd1'
$moduleSourcePath = Join-Path $moduleSourceDirectory 'Migration4Dataverse.psm1'
$licenseSourcePath = Join-Path $repositoryRoot 'LICENSE'
foreach ($sourcePath in @($manifestSourcePath, $moduleSourcePath, $licenseSourcePath)) {
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "Required module source file '$sourcePath' was not found."
    }
}

if (Test-Path -LiteralPath $OutputPath) {
    Remove-Item -LiteralPath $OutputPath -Recurse -Force
}

$libraryDirectory = Join-Path $OutputPath 'lib/net10.0'
$null = New-Item -ItemType Directory -Path $libraryDirectory -Force

Copy-Item -LiteralPath $manifestSourcePath -Destination (Join-Path $OutputPath 'Migration4Dataverse.psd1')
Copy-Item -LiteralPath $moduleSourcePath -Destination (Join-Path $OutputPath 'Migration4Dataverse.psm1')
Copy-Item -LiteralPath $licenseSourcePath -Destination (Join-Path $OutputPath 'LICENSE')
Get-ChildItem -LiteralPath $engineOutputDirectory -Force |
    Copy-Item -Destination $libraryDirectory -Recurse -Force

$stagedManifestPath = Join-Path $OutputPath 'Migration4Dataverse.psd1'
$manifestContent = Get-Content -LiteralPath $stagedManifestPath -Raw
$manifestVersionPattern = [regex]::new("(?m)^\s*ModuleVersion\s*=\s*'[^']*'")
if ($manifestVersionPattern.Matches($manifestContent).Count -eq 0) {
    throw "Could not find ModuleVersion in '$stagedManifestPath'."
}

function Set-ManifestMetadata {
    param(
        [Parameter(Mandatory)][string]$Content,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Value
    )

    $metadataPattern = "(?m)^(\s*)$([regex]::Escape($Name))\s*=\s*'[^']*'"
    $metadataMatches = [regex]::Matches($Content, $metadataPattern)
    if ($metadataMatches.Count -ne 1) {
        throw "Expected exactly one '$Name' entry in the staged manifest."
    }
    $metadataMatch = $metadataMatches[0]
    $escapedValue = $Value.Replace("'", "''")
    return $Content.Substring(0, $metadataMatch.Index) +
        "$($metadataMatch.Groups[1].Value)$Name = '$escapedValue'" +
        $Content.Substring($metadataMatch.Index + $metadataMatch.Length)
}

$updatedManifestContent = $manifestVersionPattern.Replace(
    $manifestContent,
    "    ModuleVersion = '$Version'",
    1)
$updatedManifestContent = Set-ManifestMetadata -Content $updatedManifestContent -Name 'ProjectUri' -Value "https://alm4dataverse.github.io/migration4dataverse/v$Version/"
$updatedManifestContent = Set-ManifestMetadata -Content $updatedManifestContent -Name 'LicenseUri' -Value 'https://github.com/ALM4Dataverse/Migration4Dataverse/blob/main/LICENSE'
$updatedManifestContent = Set-ManifestMetadata -Content $updatedManifestContent -Name 'ReleaseNotes' -Value "https://github.com/ALM4Dataverse/Migration4Dataverse/releases/tag/v$Version"
Set-Content -LiteralPath $stagedManifestPath -Value $updatedManifestContent -NoNewline -Encoding utf8

$stagedManifest = Import-PowerShellDataFile -LiteralPath $stagedManifestPath
if ($stagedManifest.ModuleVersion -ne $Version) {
    throw "The staged manifest version '$($stagedManifest.ModuleVersion)' does not match '$Version'."
}
if ($stagedManifest.PrivateData.PSData.ProjectUri -ne "https://alm4dataverse.github.io/migration4dataverse/v$Version/") {
    throw "The staged manifest ProjectUri is not the versioned documentation site URL."
}
if ($stagedManifest.PrivateData.PSData.LicenseUri -ne 'https://github.com/ALM4Dataverse/Migration4Dataverse/blob/main/LICENSE') {
    throw "The staged manifest LicenseUri is not the ALM4Dataverse license URL."
}
if ($stagedManifest.PrivateData.PSData.ReleaseNotes -ne "https://github.com/ALM4Dataverse/Migration4Dataverse/releases/tag/v$Version") {
    throw "The staged manifest ReleaseNotes is not the versioned release URL."
}

$requiredDependency = @($stagedManifest.RequiredModules) |
    Where-Object { $_ -is [hashtable] -and $_.ModuleName -eq 'Rnwood.Dataverse.Data.PowerShell' } |
    Select-Object -First 1
if ($null -eq $requiredDependency -or $requiredDependency.ModuleVersion -ne '3.3.0') {
    throw 'The staged manifest must require Rnwood.Dataverse.Data.PowerShell 3.3.0 or later.'
}

Write-Information "Staged Migration4Dataverse $Version at '$OutputPath'." -InformationAction Continue
Write-Output $OutputPath
