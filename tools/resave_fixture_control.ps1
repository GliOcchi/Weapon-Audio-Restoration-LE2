$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root='D:\Mods\Codex\Mass Effect\LE2 Weapon Audio Restoration\work\avenger-prototype'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$pk=$open.Invoke($null,@([string](Join-Path $root 'SFXWeapon_AssaultRifles.pcc'),$null,$false,$false,$null))
try {[LegendaryExplorerCore.Packages.PackageSaver]::Save($pk,[string](Join-Path $root 'unmodified-resave.pcc'))} finally {$pk.Dispose()}
