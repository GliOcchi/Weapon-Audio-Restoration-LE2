$ErrorActionPreference='Stop'
. (Join-Path $PSScriptRoot 'repair_weapon_exports.ps1')
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../work/rebuild'))
$game='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME2'
$rows=Get-Content (Join-Path $root 'inventory.json') -Raw | ConvertFrom-Json
$routes=@{}
foreach($job in (Get-Content (Join-Path $root 'routes.json') -Raw | ConvertFrom-Json)){$routes[$job.cls]=$job}
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
function Open-Package([string]$path){$open.Invoke($null,@($path,$null,$false,$false,$null))}
$clone=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryCloner].GetMethods() | Where-Object Name -eq CloneEntry | Select-Object -First 1
$baseline=Open-Package "$game/BioGame/CookedPCConsole/SFXWeapon_AssaultRifles.pcc"
$refpath='Wwise_Weapons_Standard.Play_weapon_assaultrifle_fire_player'
$original=$baseline.FindExport($refpath)
# Start from the validated distribution and update replicas of the same fully qualified classes.
$plan=@{}
$coreClasses=@{}
foreach($entry in (Get-Content (Join-Path $root 'baseline-0.3.2/package-validation.json') -Raw | ConvertFrom-Json)){
 $plan[$entry.file]=$entry
 if($entry.module -eq 'Core'){foreach($class in $entry.classes){$coreClasses[$class]=$true}}
}
# These MWP packages also carry vanilla defaults handled by the same pass.
$libraryRoot='E:/Modlists/ME3Tweaks/ME3TweaksModManager/mods/LE2/Modern Weapon Pack'
$mwpClasses=@{
 'SFXWeapon_GethPrimeCannon.pcc'='SFXGameContentDLC_Tajfun19.Default__SFXHeavyWeapon_GethPrimeCannon'
 'SFXWeapon_ClcSMG.pcc'='SFXGameContentDLC_Tajfun12.Default__SFXWeapon_ClcSMG'
}
foreach ($package in $mwpClasses.Keys) {
 $relative="DLC_EXP_MdrnWpn\CookedPCConsole\$package"
 $libraryFile=Join-Path $libraryRoot $relative
 $plan["BioGame\DLC\$relative"]=@{module='MWP';inputHash=(Get-FileHash -LiteralPath $libraryFile).Hash;classes=@($mwpClasses[$package])}
}
$validation=@()
foreach($row in $rows){
 if($row.game -ne 'ME2'){continue}
 $file=$row.file
 $rel=[IO.Path]::GetRelativePath($game,$file)
 $entry=$plan[$rel]
 if(!$entry){
  if($rel -notlike 'BioGame\DLC\DLC_EXP_MdrnWpn\*'){continue}
  if(!@($row.classes | Where-Object {$coreClasses.ContainsKey($_.name)}).Count){continue}
  $libraryFile=Join-Path $libraryRoot $rel.Substring('BioGame\DLC\'.Length)
  $entry=@{module='MWP';inputHash=(Get-FileHash -LiteralPath $libraryFile).Hash;classes=@()}
 }
 if((Get-FileHash -LiteralPath $file).Hash -ne $entry.inputHash){throw "Source changed: $file"}
 $part=$entry.module
 $matched=@($row.classes | Where-Object {$_.name -in $entry.classes -or $coreClasses.ContainsKey($_.name)})
 $out=Join-Path $root "distribution/$part/Files/$rel"
 [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($out)) | Out-Null
 $p=Open-Package $file
 try{
  $basis=$p.FindExport($refpath)
  if(!$basis){
   $cache=[LegendaryExplorerCore.Packages.PackageCache]::new()
   $options=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.RelinkerOptionsPackage]::new($cache)
   $options.ImportExportDependencies=$true
   $options.GenerateImportsForGlobalFiles=$true
   $options.PortExportsAsImportsWhenPossible=$false
   $parent=$p.FindExport('Wwise_Weapons_Standard')
   if(!$parent){$parent=[LegendaryExplorerCore.Packages.ExportCreator]::CreatePackageExport($p,[LegendaryExplorerCore.Unreal.NameReference]::new('Wwise_Weapons_Standard',0),$null,$null,$cache,$true,$false)}
   $mode=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter+PortingOption]::AddSingularAsChild
   $issues=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter]::ImportAndRelinkEntries($mode,$original,$p,$parent,$true,$options,[ref]$basis)
   if($issues.Count){throw "Event import failed $file"}
  }
  foreach($c in $matched){
   $job=$routes[$c.name.Split('.')[-1]];$e=$p.FindExport($c.name);$props=$e.GetProperties()
   foreach($key in $job.routes.psobject.Properties.Name){
    $want=$job.routes.$key
    $event=$p.FindExport("Wwise_Weapons_Standard."+$want.name)
    if(!$event){
     $event=$clone.MakeGenericMethod($basis.GetType()).Invoke($null,@($basis,$null,$true,[int]::MaxValue))
     $event.ObjectName=[LegendaryExplorerCore.Unreal.NameReference]::new($want.name,0)
     $binary=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($event,$null,$null)
     $binary.WwiseEventID=[uint32]$want.id
     $event.WriteBinary($binary,$null)
    }
    if($want.stop){
     $ending=$clone.MakeGenericMethod($basis.GetType()).Invoke($null,@($basis,$null,$true,[int]::MaxValue))
     $ending.ObjectName=[LegendaryExplorerCore.Unreal.NameReference]::new($want.stop.name,0)
     $endingBinary=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($ending,$null,$null)
     $endingBinary.WwiseEventID=[uint32]$want.stop.id
     $ending.WriteBinary($endingBinary,$null)
    }
    $prop=$props | Where-Object {$_.Name.Name -eq $key}
    $prop.Value=$event.UIndex
   }
   $e.WriteProperties($props)
  }
  if($file -like '*SFXWeapon_GethSMG2.pcc'){
   $options=[LegendaryExplorerCore.UnrealScript.UnrealScriptOptionsPackage]::new()
   $options.GamePathOverride=$game
   $lib=[LegendaryExplorerCore.UnrealScript.FileLib]::new($p,$false)
   if(!$lib.Initialize($options,$false)){throw 'Could not initialize MWP script library'}
   $cl=$p.FindExport('SFXGameContentDLC_Tajfun14.SFXWeapon_GethSMG')
   foreach($patch in 'WARLoopEmitter','WARStopFireLoop','WeaponPlayWwiseEvent','EndFire','ForceEndFire','Destroyed'){
    $script=Get-Content -LiteralPath (Join-Path $PSScriptRoot ("geth-loop/"+$patch+".uc")) -Raw
    $log=[LegendaryExplorerCore.UnrealScript.UnrealScriptCompiler]::AddOrReplaceInClass($cl,$script,$lib,$options)
    if($log.HasErrors){throw "Geth SMG $patch compile failed: $($log.AllErrors -join ' ') $log"}
   }
   $lib.Dispose()
  }
  Repair-WarWeaponExports $p
  [LegendaryExplorerCore.Packages.PackageSaver]::Save($p,$out)
 }finally{$p.Dispose()}
 $chk=Open-Package $out
 try{
  foreach($c in $matched){$job=$routes[$c.name.Split('.')[-1]];$e=$chk.FindExport($c.name);foreach($key in $job.routes.psobject.Properties.Name){
   $want=$routes[$c.name.Split('.')[-1]].routes.$key
   $prop=$e.GetProperties() | Where-Object {$_.Name.Name -eq $key}
   $event=$chk.GetEntry($prop.Value)
   $bin=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($event,$null,$null)
   if($bin.WwiseEventID -ne $want.id -or $event.ObjectName.Name -ne $want.name){throw "Reopen event mismatch $file"}
   $refs=$event.GetProperties() | Where-Object {$_.Name.Name -eq 'References'}
   $relationships=$refs[0].Properties | Where-Object {$_.Name.Name -eq 'Relationships'}
   $bank=$relationships.Properties | Where-Object {$_.Name.Name -eq 'Bank'}
   if($chk.GetEntry($bank.Value).InstancedFullPath -ne 'Wwise_Weapons_Standard.Wwise_Weapons_Standard'){throw "Unexpected native bank $file"}
  }}
 }finally{$chk.Dispose()}
 $validation+=@{file=$rel;module=$part;classes=@($matched.name);inputHash=(Get-FileHash -LiteralPath $file).Hash;outputHash=(Get-FileHash -LiteralPath $out).Hash}
}
$baseline.Dispose()
$validation | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $root 'package-validation.json')
"Verified $($validation.Count) weapon packages"
