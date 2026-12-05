$ErrorActionPreference='Stop'
$lib='D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
Add-Type -Path $lib
$games=[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3')
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default, [Action[string]]{param($message) [Console]::Error.WriteLine($message)}, $null, $games, $false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME3\Binaries\Win64\oo2core_8_win64.dll')
$source='E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME3\BioGame\CookedPCConsole\SFXWeapon_AssaultRifle_Avenger.pcc'
$fixture=Join-Path $PSScriptRoot '..\work\avenger-prototype\SFXWeapon_AssaultRifles.pcc'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object { $_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string] } | Select-Object -First 1
$sourcePackage=$open.Invoke($null,@($source,$null,$false,$false,$null))
$destPackage=$open.Invoke($null,@([IO.Path]::GetFullPath($fixture),$null,$false,$false,$null))
try {
 $cache=[LegendaryExplorerCore.Packages.PackageCache]::new()
 $options=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.RelinkerOptionsPackage]::new($cache)
 $options.ImportExportDependencies=$true
 $options.GenerateImportsForGlobalFiles=$false
 $options.PortExportsAsImportsWhenPossible=$false
 $option=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter+PortingOption]::AddSingularAsChild
 $sourceEvent=$sourcePackage.FindExport('Wwise_Weapons_P_Avenger.Wwise_Weapons_P_Avenger')
 if($null -eq $sourceEvent){throw 'Source event missing'}
 $output=$null
 $warnings=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter]::ImportAndRelinkEntries($option,$sourceEvent,$destPackage,$null,$true,$options,[ref]$output)
 "Event: $($output.InstancedFullPath)"
 "Relinker findings: $($warnings.Count)"
 $warnings | ForEach-Object { $_.ToString() }
 "Exports: $($destPackage.ExportCount)"
 $base=$destPackage.FindExport("Wwise_Weapons_Standard.Play_weapon_assaultrifle_fire_player")
 $binary=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($base,$null,$null)
 "BASE_BINARY_EVENT_ID=$($binary.WwiseEventID) BASE_LINKS=$($binary.Links.Count)"
 $output.GetProperties() | ForEach-Object { "PROPERTY $($_.Name) $($_.GetType().Name) $($_.ToString())" }
 $destPackage.Exports | Where-Object {$_.ClassName -eq "WwiseBank" -and $_.InstancedFullPath -match "Avenger"} | ForEach-Object {"BANK $($_.InstancedFullPath)"}
} finally { $sourcePackage.Dispose(); $destPackage.Dispose() }






