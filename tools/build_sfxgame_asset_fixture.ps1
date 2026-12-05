$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\work\avenger-prototype'))
$srcPath=Join-Path $root 'Avenger-audio-assets.pcc'
$outPath=Join-Path $root 'merge-test-target\BioGame\CookedPCConsole\SFXGame-assets.pcc'
if(Test-Path -LiteralPath $outPath){throw 'Asset output already exists'}
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$src=$open.Invoke($null,@([string]$srcPath,$null,$false,$false,$null))
$dst=$open.Invoke($null,@([string](Join-Path $root 'merge-test-target\BioGame\CookedPCConsole\SFXGame.pcc'),$null,$false,$false,$null))
try {
 $cache=[LegendaryExplorerCore.Packages.PackageCache]::new()
 $options=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.RelinkerOptionsPackage]::new($cache)
 $options.ImportExportDependencies=$true
 $options.GenerateImportsForGlobalFiles=$true
 $options.PortExportsAsImportsWhenPossible=$false
 $mode=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter+PortingOption]::AddSingularAsChild
 foreach($name in @('LE2WAR_Avenger_Player_Bank','LE2WAR_Avenger_NPC_Bank','LE2WAR_Avenger_Player_Fire','LE2WAR_Avenger_NPC_Fire')) {
  $entry=$src.FindExport($name)
  if($null -eq $entry){throw "Missing $name"}
  $new=$null
  $issues=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter]::ImportAndRelinkEntries($mode,$entry,$dst,$null,$true,$options,[ref]$new)
  if($issues.Count){throw "Import issues for $name : $($issues -join ', ')"}
  "Imported $($new.InstancedFullPath) $($new.ClassName)"
 }
 [LegendaryExplorerCore.Packages.PackageSaver]::Save($dst,[string]$outPath)
 "ASSET_PACKAGE_SAVED $($dst.ExportCount) exports"
} finally {$src.Dispose();$dst.Dispose()}
