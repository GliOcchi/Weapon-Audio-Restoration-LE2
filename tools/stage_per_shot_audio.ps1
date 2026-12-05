param(
    [Parameter(Mandatory)][string]$InputPackage,
    [Parameter(Mandatory)][string]$OutputPackage,
    [Parameter(Mandatory)][ValidateSet('Hurricane','Hornet')][string]$Weapon
)
$ErrorActionPreference = 'Stop'
$gamePath = 'E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME2'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([Threading.Tasks.TaskScheduler]::Default,$null,$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE2'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll((Join-Path $gamePath 'Binaries/Win64/oo2core_8_win64.dll'))
$open = [LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() |
    Where-Object { $_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string] } |
    Select-Object -First 1

if ($Weapon -eq 'Hornet') {
    $classPath = 'SFXGameContentDLC_Tajfun15.SFXWeapon_Hornet'
    $firingEvents = 'Sound == PlayerFireSound'
} else {
    $classPath = 'SFXGameContentDLC_Tajfun5.SFXWeapon_Hurricane'
    $firingEvents = 'Sound == PlayerFireSound || Sound == FireSound'
}
$fireDispatch = "$classPath.WeaponPlayWwiseEvent"
$script = @"
public simulated function WeaponPlayWwiseEvent(WwiseEvent Sound, optional float NoiseLoudness, optional vector SoundLoc)
{
    local bool bPlaySuppressedShot;
    bPlaySuppressedShot = bSuppressAudio && Sound != None && ($firingEvents);
    if (bPlaySuppressedShot)
    {
        bSuppressAudio = false;
        NoiseLoudness = 0.0;
    }
    Super.WeaponPlayWwiseEvent(Sound, NoiseLoudness, SoundLoc);
    if (bPlaySuppressedShot)
    {
        bSuppressAudio = true;
    }
}
"@

$options = [LegendaryExplorerCore.UnrealScript.UnrealScriptOptionsPackage]::new()
$options.GamePathOverride = $gamePath
$package = $open.Invoke($null,@([string]$InputPackage,$null,$false,$false,$null))
try {
    $class = $package.FindExport($classPath)
    if (!$class -or !$package.FindExport("$classPath.FireAmmunition") -or $package.FindExport($fireDispatch)) {
        throw "Unexpected $Weapon class layout"
    }
    $before = @($package.Exports | ForEach-Object {
        [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$_.Data))
    })
    $lib = [LegendaryExplorerCore.UnrealScript.FileLib]::new($package,$false)
    try {
        if (!$lib.Initialize($options,$false)) { throw "Could not initialize $Weapon script library" }
        $log = [LegendaryExplorerCore.UnrealScript.UnrealScriptCompiler]::AddOrReplaceInClass($class,$script,$lib,$options)
        if ($log.HasErrors) { throw "$Weapon firing audio compile failed: $($log.AllErrors -join ' ') $log" }
    } finally { $lib.Dispose() }
    [LegendaryExplorerCore.Packages.PackageSaver]::Save($package,$OutputPackage)

    $check = $open.Invoke($null,@([string]$OutputPackage,$null,$false,$false,$null))
    try {
        $function = $check.FindExport($fireDispatch)
        $updated = $check.FindExport($classPath)
        if (!$function -or $function.idxLink -ne $updated.UIndex -or
            [LegendaryExplorerCore.Diagnostics.PackageDiags]::GetBadForcedExportLeaves($check).Count) {
            throw "$Weapon firing audio failed native round-trip validation"
        }
        $classObject = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($updated,$null,$null)
        $binding = @($classObject.LocalFunctionMap | Where-Object { $_.Key.Name -eq 'WeaponPlayWwiseEvent' })
        if ($binding.Count -ne 1 -or $binding[0].Value -ne $function.UIndex) { throw "$Weapon override is absent from the function map" }
        for ($i = 0; $i -lt $before.Count; $i++) {
            $export = $check.Exports[$i]
            if ($export.UIndex -eq $updated.UIndex) { continue }
            $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([byte[]]$export.Data))
            if ($before[$i] -eq $hash) { continue }
            if ($export.ClassName -eq 'ShaderCache') {
                # Package growth relocates the shader offsets. Compare at a common origin.
                $oldCache = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($package.Exports[$i],$null,$null)
                $newCache = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($export,$null,$null)
                if ([Linq.Enumerable]::SequenceEqual([byte[]]$oldCache.ToBytes($package,0),[byte[]]$newCache.ToBytes($check,0))) {
                    continue
                }
            }
            if ($export.InstancedFullPath -eq "$classPath.FireAmmunition") {
                # Adding an override can relink the existing class child list.
                $oldFunction = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($package.Exports[$i],$null,$null)
                $newFunction = [LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($export,$null,$null)
                $oldFunction.Next = $newFunction.Next
                if ([Linq.Enumerable]::SequenceEqual([byte[]]$oldFunction.ToBytes($package,0),[byte[]]$newFunction.ToBytes($check,0))) {
                    continue
                }
            }
            throw "Unexpected $Weapon export change: $($export.InstancedFullPath)"
        }
    } finally { $check.Dispose() }
} finally { $package.Dispose() }
