param(
    [Parameter(Mandatory)][string]$InputPackage,
    [Parameter(Mandatory)][string]$OutputPackage
)
$ErrorActionPreference = 'Stop'
$gamePath = 'E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME2'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([Threading.Tasks.TaskScheduler]::Default,$null,$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE2'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll((Join-Path $gamePath 'Binaries/Win64/oo2core_8_win64.dll'))
$open = [LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() |
    Where-Object { $_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string] } |
    Select-Object -First 1

$class = 'SFXGameContentDLC_Tajfun20.Default__SFXHeavyWeapon_Typhoon'
$warEvent = 'Wwise_Weapons_Standard.Play_LE2WAR_SFXWeapon_AssaultRifle_LMG_GUN02_npc'
$modernEvent = 'Wwise_Weapon_DLC_TyphoonNew.Play_weapon_fire_TyphoonTajfun_nonplayer'
$source = $open.Invoke($null,@([string]$InputPackage,$null,$false,$false,$null))
try {
    $weapon = $source.FindExport($class)
    $props = $weapon.GetProperties()
    $ref = $props | Where-Object { $_.Name.Name -eq 'FireSound' }
    $original = $source.FindExport($modernEvent)
    if (!$ref -or !$original -or $source.GetEntry($ref.Value).InstancedFullPath -ne $warEvent) {
        throw 'Unexpected Typhoon NPC firing route'
    }
    $event = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($original,$null,$null)
    if ($event.WwiseEventID -ne 123737254) { throw 'Unexpected Modern Typhoon NPC event ID' }

    $before = @($source.Exports | ForEach-Object {
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$_.Data))
    })
    $ref.Value = $original.UIndex
    $weapon.WriteProperties($props)
    [LegendaryExplorerCore.Packages.PackageSaver]::Save($source,$OutputPackage)

    $check = $open.Invoke($null,@([string]$OutputPackage,$null,$false,$false,$null))
    try {
        $default = $check.FindExport($class)
        $ref = $default.GetProperties() | Where-Object { $_.Name.Name -eq 'FireSound' }
        if ($check.GetEntry($ref.Value).InstancedFullPath -ne $modernEvent -or
            $check.ExportCount -ne $before.Count -or
            [LegendaryExplorerCore.Diagnostics.PackageDiags]::GetBadForcedExportLeaves($check).Count) {
            throw 'Modern Typhoon failed native round-trip validation'
        }
        $changed = @(for ($i = 0; $i -lt $before.Count; $i++) {
            if ($before[$i] -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$check.Exports[$i].Data))) {
                $check.Exports[$i].UIndex
            }
        })
        if ($changed.Count -ne 1 -or $changed[0] -ne $default.UIndex) { throw 'Unexpected Typhoon export changes' }
    } finally { $check.Dispose() }
} finally { $source.Dispose() }
