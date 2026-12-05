$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=Join-Path $PSScriptRoot '../work/rebuild'
$base='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
foreach($path in @("$base/ME2/BioGame/CookedPCConsole/SFXGame.pcc",(Join-Path $root '../avenger-prototype/script-test/BioGame/CookedPCConsole/SFXGame.pcc'))){
 $p=$open.Invoke($null,@([IO.Path]::GetFullPath($path),$null,$false,$false,$null))
 $p.ExportCount;$p.NameCount;$p.Exports | Select-Object -Last 12 | ForEach-Object {$_.UIndex.ToString()+' '+$_.InstancedFullPath}
 $p.Names | Select-Object -Last 14
 $p.GetType().GetMethods() | Where-Object Name -match 'Trash|Remove|NameList|ReplaceName|RestoreName' | ForEach-Object ToString
 $p.Dispose()
}
