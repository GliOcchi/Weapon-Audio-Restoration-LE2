$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=Join-Path $PSScriptRoot '../work/rebuild'
$base='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$path=Join-Path $root '../avenger-prototype/archive-test-target/BioGame/CookedPCConsole/Startup_INT.pcc'
$p=$open.Invoke($null,@([IO.Path]::GetFullPath($path),$null,$false,$false,$null))
$name='Wwise_Weapons_Standard.Wwise_Weapons_Standard'
$e=$p.FindExport($name)
$bin=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($e,$null,$null)
if(![Linq.Enumerable]::SequenceEqual([byte[]]$bin.BnkFile,[IO.File]::ReadAllBytes([IO.Path]::GetFullPath((Join-Path $root 'Standard-WAR.bnk'))))) {throw 'Final bank payload mismatch'}
$q=$open.Invoke($null,@("$base/ME2/BioGame/CookedPCConsole/Startup_INT.pcc",$null,$false,$false,$null))
if($p.ExportCount -ne $q.ExportCount){throw 'Unexpected new startup exports'}
$before=$q.FindExport($name)
foreach($prop in 'Parent','Id'){
 $v=($e.GetProperties() | Where-Object {$_.Name.Name -eq $prop}).Value
 $orig=($before.GetProperties() | Where-Object {$_.Name.Name -eq $prop}).Value
 if($v -ne $orig){throw "Changed native bank $prop"}
}
foreach($item in $p.Exports){
 if($item.UIndex -ne $e.UIndex -and ![Linq.Enumerable]::SequenceEqual([byte[]]$item.Data,[byte[]]$q.GetUExport($item.UIndex).Data)){throw "Additional change $($item.InstancedFullPath)"}
}
$p.Dispose();$q.Dispose()
'Verified applied bank, native properties and all other startup export payloads'
