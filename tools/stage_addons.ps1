$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=Join-Path $PSScriptRoot '../work/rebuild'
$base='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$v=Get-Content (Join-Path $root 'package-validation.json') -Raw | ConvertFrom-Json
$used=@(Get-ChildItem "$base/ME2/BioGame/DLC" -Recurse -Filter Mount.dlc |
 Where-Object { $_.Directory.Parent.Name -notmatch '^x?DLC_MOD_WAR2_(Core|MWP|CERW)$' } |
 ForEach-Object {[LegendaryExplorerCore.GameFilesystem.MountFile]::new($_.FullName).MountPriority})
foreach($part in 'Core','MWP','CERW'){
 $priority=@{Core=29170;MWP=29171;CERW=29172;UOP=29173}[$part]
 if($used -contains $priority){throw "Mount priority already in use $priority"}
 $id=8619000+$priority
 $name="DLC_MOD_WAR2_$part"
 $partDir=Join-Path $root "addons/$part"
 $dir=Join-Path $partDir "$name/CookedPCConsole"
 [IO.Directory]::CreateDirectory($dir) | Out-Null
 foreach($row in $v | Where-Object module -eq $part){
  $from=Join-Path $root ("distribution/$part/Files/"+$row.file)
  if((Get-FileHash $from).Hash -ne $row.outputHash){throw 'Source package mismatch'}
  Copy-Item -LiteralPath $from -Destination (Join-Path $dir ([IO.Path]::GetFileName($row.file))) -Force
 }
 $title=@{Core='Core';MWP='Modern Weapon Pack';CERW='Cerberus Weapons';UOP='Unofficial LE2 Patch'}[$part]
 $mount=[LegendaryExplorerCore.GameFilesystem.MountFile]::new([LegendaryExplorerCore.Packages.MEGame]::LE2)
 $mount.MountPriority=$priority;$mount.ME2Only_DLCFolderName=$name;$mount.ME2Only_DLCHumanName="Weapon Audio Restoration - $title";$mount.TLKID=$id
 $mount.MountFlags=[LegendaryExplorerCore.GameFilesystem.MountFlag]::new(0,$true)
 $mount.WriteMountFile((Join-Path $dir 'Mount.dlc'))
 $strings=[Collections.Generic.List[LegendaryExplorerCore.TLK.TLKStringRef]]::new()
 $strings.Add([LegendaryExplorerCore.TLK.TLKStringRef]::new($id,"Weapon Audio Restoration - $title",1,-1))
 $zipper=[LegendaryExplorerCore.TLK.ME2ME3.HuffmanCompression]::new()
 $zipper.LoadInputData($strings)
 foreach($lang in 'INT','DEU','ESN','FRA','ITA','JPN','POL','RUS'){
  $tlk=Join-Path $dir "DLC_${priority}_$lang.tlk"
  $zipper.SaveToFile($tlk)
  if([LegendaryExplorerCore.TLK.ME2ME3.ME2ME3TalkFile]::new($tlk).FindDataById($id,$false,$true,$true,$true) -ne "Weapon Audio Restoration - $title"){throw 'Bad TLK'}
 }
 "[Core.System]`r`n!CookPaths=CLEAR`r`n+SeekFreePCPaths=..\BIOGame\DLC\$name\CookedPC`r`n`r`n[Engine.DLCModules]`r`n$name=$priority`r`n`r`n[DLCInfo]`r`nVersion=0`r`nFlags=0`r`nName=$id" | Set-Content (Join-Path $dir 'BIOEngine.ini') -Encoding ascii
 $toc=[LegendaryExplorerCore.Unreal.TOCCreator]::CreateDLCTOCForDirectory([IO.Path]::GetDirectoryName($dir),'LE2')
 [IO.File]::WriteAllBytes((Join-Path ([IO.Path]::GetDirectoryName($dir)) 'PCConsoleTOC.bin'),$toc.ToArray());$toc.Dispose()
 $req=@{Core='';MWP='requireddlc=DLC_MOD_WAR2_Core;DLC_EXP_MdrnWpn';CERW='requireddlc=DLC_MOD_WAR2_Core;DLC_MOD_CERW';UOP='requireddlc=DLC_MOD_WAR2_Core;DLC_MOD_LE2PATCH'}[$part]
 $merge=''
 if($part -eq 'Core'){
  $md=Join-Path $partDir 'MergeMods';[IO.Directory]::CreateDirectory($md) | Out-Null
  Copy-Item -LiteralPath (Join-Path $root 'merge/CoreAudio.m3m') -Destination $md -Force
  $merge="`r`n[BASEGAME]`r`nmoddir=.`r`nmergemods=CoreAudio.m3m"
 }
 "[ModManager]`r`ncmmver=10`r`n[ModInfo]`r`ngame=LE2`r`nmodname=Weapon Audio Restoration - $title`r`nmoddev=Local`r`nmoddesc=Private LE3 firing audio rebuild for the inspected LE2 packages.`r`nmodver=0.2`r`n$req`r`n[CUSTOMDLC]`r`nsourcedirs=$name`r`ndestdirs=$name`r`n$merge" | Set-Content (Join-Path $partDir 'moddesc.ini') -Encoding ascii
}
