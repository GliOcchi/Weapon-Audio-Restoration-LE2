param(
    [Parameter(Mandatory)][string]$InputPackage,
    [Parameter(Mandatory)][string]$OutputPackage,
    [Parameter(Mandatory)][uint32]$EventId
)
$ErrorActionPreference = 'Stop'
$gamePath = 'E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME2'
$games = [LegendaryExplorerCore.Packages.MEGame[]]@('LE2')
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([Threading.Tasks.TaskScheduler]::Default,$null,$null,$games,$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll((Join-Path $gamePath 'Binaries/Win64/oo2core_8_win64.dll'))
$open = [LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() |
    Where-Object { $_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string] } |
    Select-Object -First 1
$class = 'SFXGameContentDLC_Tajfun15.Default__SFXWeapon_Hornet'
$eventPath = 'Wwise_Weapons_Standard.Play_LE2WAR_SFXWeapon_SMG_Hornet_player'
$source = $open.Invoke($null,@([string]$InputPackage,$null,$false,$false,$null))
try {
    $event = $source.FindExport($eventPath)
    $weapon = $source.FindExport($class)
    $ref = $weapon.GetProperties() | Where-Object Name -eq 'PlayerFireSound'
    if (!$event -or $ref.Value -ne $event.UIndex) { throw 'Modern Hornet is not using the expected WAR player route' }
    $binary = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($event,$null,$null)
    if ($binary.WwiseEventID -ne 2198040288) { throw 'Modern Hornet has an unexpected original Wwise event ID' }
    $before = @($source.Exports | ForEach-Object {
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$_.Data))
    })
    $binary.WwiseEventID = $EventId
    $event.WriteBinary($binary,$null)
    [LegendaryExplorerCore.Packages.PackageSaver]::Save($source,$OutputPackage)
    $check = $open.Invoke($null,@([string]$OutputPackage,$null,$false,$false,$null))
    try {
        $updated = $check.FindExport($eventPath)
        $readback = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($updated,$null,$null)
        if ($readback.WwiseEventID -ne $EventId -or $check.ExportCount -ne $before.Count -or
            [LegendaryExplorerCore.Diagnostics.PackageDiags]::GetBadForcedExportLeaves($check).Count) {
            throw 'Modern Hornet failed native round-trip validation'
        }
        $changed = @(for ($i = 0; $i -lt $before.Count; $i++) {
            if ($before[$i] -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$check.Exports[$i].Data))) {
                $check.Exports[$i].UIndex
            }
        })
        if ($changed.Count -ne 1 -or $changed[0] -ne $updated.UIndex) { throw 'Unexpected export data changes in Modern Hornet' }
    } finally { $check.Dispose() }
} finally { $source.Dispose() }
