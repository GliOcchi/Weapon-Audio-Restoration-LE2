$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=Join-Path $PSScriptRoot '../work/rebuild'
$base='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$live="$base/ME2/BioGame/CookedPCConsole/SFXGame.pcc"
$ref=Join-Path $root '../avenger-prototype/script-test/BioGame/CookedPCConsole/SFXGame.pcc'
$out=Join-Path $root 'repair/SFXGame.pcc'
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out)) | Out-Null
function Open-LiveFile($path){$open.Invoke($null,@([IO.Path]::GetFullPath($path),$null,$false,$false,$null))}
$p=Open-LiveFile $live
$q=Open-LiveFile $ref
$function='SFXWeapon.PlayOwnedFireEffects'
$names=@('LE2WAR_Avenger_Player_Bank','LE2WAR_Avenger_NPC_Bank','LE2WAR_Avenger_Player_Fire','LE2WAR_Avenger_NPC_Fire')
$tail=@($p.Exports | Select-Object -Last 4)
if(($tail.InstancedFullPath -join '|') -cne ($names -join '|')){throw 'Unexpected installed export tail'}
$expected=$names+@('SFXWeapon_AssaultRifle','SFXGameContent_Inventory')
if((($p.Names | Select-Object -Last 6) -join '|') -cne ($expected -join '|')){throw 'Unexpected installed name tail'}
# The reference is the pre-script fixture. Its original names and exports precede all four fixture assets.
for($i=0;$i -lt $q.NameCount-4;$i++){if($q.Names[$i] -cne $p.Names[$i]){throw "Different original name index $i"}}
for($i=1;$i -le $q.ExportCount-4;$i++){if($q.GetUExport($i).InstancedFullPath -cne $p.GetUExport($i).InstancedFullPath){throw "Different original export index $i"}}
$clean=[Collections.Generic.List[string]]::new()
for($i=0;$i -lt $p.NameCount-6;$i++){$clean.Add($p.Names[$i])}
$p.FindExport($function).Data=$q.FindExport($function).Data
[LegendaryExplorerCore.Unreal.BinaryConverters.EntryPruner]::TrashEntries($p,[LegendaryExplorerCore.Packages.IEntry[]]$tail)
$p.RemoveTrailingTrash()
$p.restoreNames($clean)
[LegendaryExplorerCore.Packages.PackageSaver]::Save($p,[IO.Path]::GetFullPath($out))
$p.Dispose()
$c=Open-LiveFile $out
$before=Open-LiveFile $live
if($c.ExportCount -ne $before.ExportCount-4 -or $c.NameCount -ne $clean.Count -or $c.ImportCount -ne $before.ImportCount){throw 'Counts changed unexpectedly'}
foreach($exp in $c.Exports){
 $basis=if($exp.InstancedFullPath -eq $function){$q.FindExport($function)}else{$before.GetUExport($exp.UIndex)}
 if($exp.InstancedFullPath -cne $basis.InstancedFullPath -or ![Linq.Enumerable]::SequenceEqual([byte[]]$exp.Data,[byte[]]$basis.Data)){throw "Unexpected changed export $($exp.InstancedFullPath)"}
}
if($c.Names -match 'LE2WAR_Avenger'){throw 'Leftover legacy name'}
"VERIFIED clean exports=$($c.ExportCount) imports=$($c.ImportCount) names=$($c.NameCount)"
$c.Dispose();$before.Dispose();$q.Dispose()
