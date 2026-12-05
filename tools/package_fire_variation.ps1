param([Parameter(Mandatory)][string]$Build)

$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot
$Build = (Resolve-Path -LiteralPath $Build).Path
$work = (Resolve-Path -LiteralPath (Join-Path $project 'work')).Path
if (!$Build.StartsWith($work + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Expected a private build under work' }
$libraries = Join-Path $work 'manager143/tools/M3'
$runner = Join-Path (Split-Path $project) 'mem to M3TO/work/runner/bin/out/Runner.dll'
$source = Join-Path $project 'Private build/Weapon Audio Restoration LE2 1.2.1.7z'
$inputSha256 = '8410655133E59B14739D11813B83D6D9F6D5988D71C5A41B63CC79A605F96D45'
if ((Get-FileHash -LiteralPath $source).Hash -ne $inputSha256) { throw 'Unexpected installer baseline' }

Add-Type -Path (Join-Path $libraries 'SevenZipSharp.dll')
[SevenZip.SevenZipBase]::SetLibraryPath((Join-Path $libraries '7z64.dll'))
Add-Type -Path (Join-Path $libraries 'LegendaryExplorerCore.dll')
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([Threading.Tasks.TaskScheduler]::Default,$null,$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE2'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll((Join-Path $libraries 'oo2core_8_win64.dll'))
$open = [LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() |
    Where-Object { $_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string] } |
    Select-Object -First 1

function Expand-Mod($archive, $directory) {
    if (Test-Path -LiteralPath $directory) { throw "Destination exists: $directory" }
    $extractor = [SevenZip.SevenZipExtractor]::new($archive)
    try { $extractor.ExtractArchive($directory) } finally { $extractor.Dispose() }
}

function Get-FileMap($root) {
    $map = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -File) {
        $map.Add([IO.Path]::GetRelativePath($root, $file.FullName), (Get-FileHash -LiteralPath $file.FullName).Hash)
    }
    return $map
}

function Patch-Tools {
    dotnet $runner patchtools @args
    if ($LASTEXITCODE) { throw "Merge tool failed: $args" }
}

function Read-Bank($file) {
    $package = $open.Invoke($null, @([string]$file, $null, $true, $false, $null))
    try {
        $export = $package.FindExport('Wwise_Weapons_Standard')
        if ($export.ClassName -ne 'WwiseBank' -or $package.ExportCount -ne 1) { throw 'Unexpected standalone merge asset' }
        return ,([LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($export, $null, $null)).BnkFile
    } finally { $package.Dispose() }
}

$pack = Join-Path $Build 'package'
[IO.Directory]::CreateDirectory($pack) | Out-Null
$before = Join-Path $pack 'before'
$stage = Join-Path $pack 'staging'
Expand-Mod $source $before
Copy-Item -LiteralPath $before -Destination $stage -Recurse
$mod = Join-Path $stage 'Weapon Audio Restoration'
$merges = Join-Path $mod 'MergeMods'
$variants = [ordered]@{CoreAudio='standard'; N8Cadence='n8'}
foreach ($name in $variants.Keys) {
    $editable = Join-Path $pack $name
    $check = Join-Path $pack "$name-check"
    $merge = Join-Path $merges "$name.m3m"
    Patch-Tools decompile $merge $editable
    $manifest = (Get-ChildItem -LiteralPath $editable -Filter '*.json').FullName
    $definition = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    if ($definition.game -ne 'LE2' -or $definition.files.Count -ne 1 -or $definition.files[0].filename -ne 'Startup_INT.pcc' -or
        !$definition.files[0].applytoalllocalizations -or $definition.files[0].changes.Count -ne 1) {
        throw "Unexpected merge manifest: $manifest"
    }
    $asset = Join-Path $editable $definition.files[0].changes[0].assetupdate.assetname
    $variant = $variants[$name]
    $report = Get-Content -LiteralPath (Join-Path $Build "$variant/variation.json") -Raw | ConvertFrom-Json
    $replacement = Join-Path $Build "$variant/Standard-WAR.bnk"
    if ((Get-FileHash -LiteralPath $replacement).Hash -ne $report.bankSha256 -or
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]](Read-Bank $asset))) -ne $report.sourceSha256) {
        throw "Wrong source or replacement bank for $name"
    }
    $package = $open.Invoke($null, @([string]$asset, $null, $true, $false, $null))
    try {
        $export = $package.FindExport('Wwise_Weapons_Standard')
        [LegendaryExplorerCore.Unreal.BinaryConverters.WwiseBank]::WriteBankRaw([IO.File]::ReadAllBytes($replacement), $export)
        [LegendaryExplorerCore.Packages.PackageSaver]::Save($package, $asset)
    } finally { $package.Dispose() }
    Patch-Tools compile $manifest
    Copy-Item -LiteralPath ([IO.Path]::ChangeExtension($manifest, '.m3m')) -Destination $merge
    Patch-Tools decompile $merge $check
    $readback = (Get-ChildItem -LiteralPath $check -Filter '*.json').FullName
    $changes = (Get-Content -LiteralPath $readback -Raw | ConvertFrom-Json) | ConvertTo-Json -Depth 10 -Compress
    if ($changes -cne ($definition | ConvertTo-Json -Depth 10 -Compress)) { throw "Merge manifest changed for $name" }
    $assetReadback = Join-Path $check (Split-Path $asset -Leaf)
    if (![Linq.Enumerable]::SequenceEqual([byte[]](Read-Bank $assetReadback), [IO.File]::ReadAllBytes($replacement))) {
        throw "Packed bank mismatch for $name"
    }
    "BANK_MERGE_OK $name"
}

$baseline = Get-FileMap $before
$candidate = Get-FileMap $stage
$changed = @($baseline.Keys | Where-Object {$baseline[$_] -ne $candidate[$_]} | Sort-Object)
if ($baseline.Count -ne 144 -or $candidate.Count -ne 144 -or
    ($changed -join '|') -ne 'Weapon Audio Restoration\MergeMods\CoreAudio.m3m|Weapon Audio Restoration\MergeMods\N8Cadence.m3m') {
    throw "Unexpected release differences: $changed"
}
$archive = Join-Path $Build 'Weapon Audio Restoration LE2 - Shot Variations.7z'
if (Test-Path -LiteralPath $archive) { throw 'Candidate archive already exists' }
$paths = [Collections.Generic.Dictionary[string,string]]::new()
foreach ($item in Get-ChildItem -LiteralPath $stage -Recurse) {
    $relative = [IO.Path]::GetRelativePath($stage, $item.FullName)
    if ($item.PSIsContainer) { $paths.Add($relative, [System.Management.Automation.Language.NullString]::Value) }
    else { $paths.Add($relative, $item.FullName) }
}
$compressor = [SevenZip.SevenZipCompressor]::new()
$compressor.ArchiveFormat = 'SevenZip'
$compressor.CompressionLevel = 'None'
$compressor.CompressionMethod = 'Copy'
$compressor.CustomParameters.Add('s','off')
$compressor.CompressFileDictionary($paths, $archive, '', $null)
$final = Join-Path $pack 'readback'
Expand-Mod $archive $final
$roundtrip = Get-FileMap $final
if ($roundtrip.Count -ne $candidate.Count -or @($candidate.Keys | Where-Object {$candidate[$_] -ne $roundtrip[$_]}).Count) {
    throw 'Final archive readback differs'
}
"ARCHIVE_ROUNDTRIP $($roundtrip.Count) files"
Get-FileHash -LiteralPath $archive | Select-Object -ExpandProperty Hash
