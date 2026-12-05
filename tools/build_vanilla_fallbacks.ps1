$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$rebuild = Join-Path $project 'work/rebuild'
$out = Join-Path $rebuild 'vanilla-fallbacks'
$lib = (Resolve-Path (Join-Path $project '../LE1 Weapon Audio Restoration/work/tools/M3-10.0.1-140')).Path
$env:ME3_LIBRARIES = $lib
Add-Type -Path (Join-Path $lib 'LegendaryExplorerCore.dll')
$game = 'E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME2'
$le2 = [LegendaryExplorerCore.Packages.MEGame]::LE2
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([Threading.Tasks.TaskScheduler]::Default,$null,$null,[LegendaryExplorerCore.Packages.MEGame[]]@($le2),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll((Join-Path $game 'Binaries/Win64/oo2core_8_win64.dll'))
$open = [LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() |
    Where-Object { $_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string] } |
    Select-Object -First 1
$rules = Get-Content -Raw -LiteralPath (Join-Path $out 'rules.json') | ConvertFrom-Json -AsHashtable
$events = [ordered]@{}
foreach ($weapon in $rules.Values) {
    foreach ($event in $weapon.Values) {
        foreach ($route in $event.Values) {
            if ($events.Contains($route.event) -and $events[$route.event] -ne $route.id) { throw "Conflicting event $($route.event)" }
            $events[$route.event] = $route.id
        }
    }
}
$basisFile = Join-Path $game 'BioGame/CookedPCConsole/SFXWeapon_AssaultRifles.pcc'
$assetFile = Join-Path $out 'WAR2_VanillaEvents.pcc'
$source = $open.Invoke($null,@([string]$basisFile,$null,$false,$false,$null))
$destination = [LegendaryExplorerCore.Packages.MEPackageHandler]::CreateAndOpenPackage($assetFile,$le2,$false)
try {
    $basis = $source.FindExport('Wwise_Weapons_Standard.Play_weapon_assaultrifle_fire_player')
    $importer = [LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter]
    $mode = [LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter+PortingOption]::AddSingularAsChild
    $cache = [LegendaryExplorerCore.Packages.PackageCache]::new()
    $options = [LegendaryExplorerCore.Packages.CloningImportingAndRelinking.RelinkerOptionsPackage]::new($cache)
    $options.ImportExportDependencies = $true
    $options.GenerateImportsForGlobalFiles = $true
    $options.PortExportsAsImportsWhenPossible = $false
    $template = $null
    $issues = $importer::ImportAndRelinkEntries($mode,$basis,$destination,$null,$true,$options,[ref]$template)
    if ($issues.Count -or $template -isnot [LegendaryExplorerCore.Packages.ExportEntry]) { throw 'Could not port the native event metadata' }
    $template.SetForcedExportFlag($false)
    $clone = [LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryCloner].GetMethods() |
        Where-Object Name -eq CloneEntry | Select-Object -First 1
    $clone = $clone.MakeGenericMethod($template.GetType())
    $entry = $null
    foreach ($name in $events.Keys) {
        $entry = if ($entry) { $clone.Invoke($null,@($template,$null,$true,[int]::MaxValue)) } else { $template }
        $entry.ObjectName = [LegendaryExplorerCore.Unreal.NameReference]::new($name,0)
        $binary = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($entry,$null,$null)
        $binary.WwiseEventID = [uint32]$events[$name]
        $entry.WriteBinary($binary,$null)
    }
    [LegendaryExplorerCore.Packages.PackageSaver]::Save($destination,$assetFile)
} finally {
    $destination.Dispose()
    $source.Dispose()
}

$check = $open.Invoke($null,@([string]$assetFile,$null,$false,$false,$null))
try {
    $nonEvents = @($check.Exports | Where-Object ClassName -ne 'WwiseEvent')
    if ($check.ExportCount - $nonEvents.Count -ne $events.Count -or
        @($nonEvents | Where-Object { $_.ClassName -ne 'Package' -or $_.InstancedFullPath -ne 'Wwise_Weapons_Standard' }).Count) {
        throw 'Unexpected exports in the fallback event package'
    }
    foreach ($name in $events.Keys) {
        $entry = $check.FindExport($name)
        $binary = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($entry,$null,$null)
        if ($entry.ClassName -ne 'WwiseEvent' -or $binary.WwiseEventID -ne $events[$name] -or $entry.idxLink -ne 0) {
            throw "Round trip failed for Wwise event $name"
        }
        $refs = $entry.GetProperties() | Where-Object { $_.Name.Name -eq 'References' }
        $relationships = $refs[0].Properties | Where-Object { $_.Name.Name -eq 'Relationships' }
        $bank = $relationships.Properties | Where-Object { $_.Name.Name -eq 'Bank' }
        if ($bank.Value -ge 0 -or $check.GetEntry($bank.Value).InstancedFullPath -ne 'Wwise_Weapons_Standard.Wwise_Weapons_Standard') {
            throw "Incorrect startup bank dependency for $name"
        }
    }
} finally { $check.Dispose() }

$manifest = @{
    game = 'LE2'
    files = @(@{
        filename = 'SFXGame.pcc'
        changes = @(@{
            entryname = 'SFXWeapon.WeaponPlayWwiseEvent'
            scriptupdate = @{ scriptfilename = 'WeaponPlayWwiseEvent.uc' }
        })
    })
}
$json = Join-Path $out 'VanillaFireRouting.json'
$manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $json
$inspector = (Resolve-Path (Join-Path $project '../LE1 Weapon Audio Restoration/tools/Inspector/bin/Debug/net8.0/Inspector.dll')).Path
dotnet $inspector compilemerge $json
if ($LASTEXITCODE) { throw 'Fallback merge build failed' }
$mapping = @('[SFXGame.SFXEngine]')
foreach ($name in $events.Keys) {
    $mapping += ('+DynamicLoadMapping=(ObjectName="WAR2_VanillaEvents.{0}",SeekFreePackageName="WAR2_VanillaEvents")' -f $name)
}
$mapping | Set-Content -LiteralPath (Join-Path $out 'DynamicLoadMapping.ini') -Encoding ascii
"Verified $($events.Count) fallback Wwise event exports"
