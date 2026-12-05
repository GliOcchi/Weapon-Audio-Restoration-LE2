param([string]$SourceStartup, [string]$BuildRoot)
$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=if($BuildRoot){(Resolve-Path -LiteralPath $BuildRoot).Path}else{Join-Path $PSScriptRoot '../work/rebuild'}
$base='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$srcPath=if ($SourceStartup) { (Resolve-Path -LiteralPath $SourceStartup).Path } else { "$base/ME2/BioGame/CookedPCConsole/Startup_INT.pcc" }
$dest=Join-Path $root 'merge'
[IO.Directory]::CreateDirectory($dest) | Out-Null
$src=$open.Invoke($null,@($srcPath,$null,$false,$false,$null))
$name='Wwise_Weapons_Standard.Wwise_Weapons_Standard'
$asset=$src.FindExport($name)
$bin=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($asset,$null,$null)
$original=Get-ChildItem (Join-Path $PSScriptRoot '../../LE1 Weapon Audio Restoration/work/le2-comparison-20261120/vanilla-standard') -Filter '*.bnk' | Select-Object -First 1
if(![Linq.Enumerable]::SequenceEqual([byte[]]$bin.BnkFile,[IO.File]::ReadAllBytes($original.FullName))){throw 'Installed source bank diverged from baseline'}
$payload=[IO.File]::ReadAllBytes([IO.Path]::GetFullPath((Join-Path $root 'Standard-WAR.bnk')))
[LegendaryExplorerCore.Unreal.BinaryConverters.WwiseBank]::WriteBankRaw($payload,$asset)
$out=[IO.Path]::GetFullPath((Join-Path $dest 'WeaponAudio.pcc'))
$dst=[LegendaryExplorerCore.Packages.MEPackageHandler]::CreateAndOpenPackage($out,[LegendaryExplorerCore.Packages.MEGame]::LE2,$false)
$cache=[LegendaryExplorerCore.Packages.PackageCache]::new()
$options=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.RelinkerOptionsPackage]::new($cache)
$options.ImportExportDependencies=$true
$options.GenerateImportsForGlobalFiles=$true
$options.PortExportsAsImportsWhenPossible=$false
$mode=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter+PortingOption]::AddSingularAsChild
# Only the native bank payload is the merge source. The target retains its original outer.
$asset.idxLink=0
$added=$null
$issues=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter]::ImportAndRelinkEntries($mode,$asset,$dst,$null,$true,$options,[ref]$added)
if($issues.Count){throw 'Invalid bank import'}
[LegendaryExplorerCore.Packages.PackageSaver]::Save($dst,$out)
$src.Dispose();$dst.Dispose()
@{game='LE2';files=@(@{filename='Startup_INT.pcc';applytoalllocalizations=$true;changes=@(@{entryname=$name;assetupdate=@{assetname='WeaponAudio.pcc';entryname='Wwise_Weapons_Standard'}})})} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dest 'CoreAudio.json')
$env:ME3_LIBRARIES=(Resolve-Path (Join-Path $PSScriptRoot '../../LE1 Weapon Audio Restoration/work/tools/M3-10.0.1-140')).Path
$dll=(Resolve-Path (Join-Path $PSScriptRoot '../../LE1 Weapon Audio Restoration/tools/Inspector/bin/Debug/net8.0/Inspector.dll')).Path
dotnet $dll compilemerge ([IO.Path]::GetFullPath((Join-Path $dest 'CoreAudio.json')))
if($LASTEXITCODE){throw 'Compilation failed'}
