$ErrorActionPreference='Stop'
$lib='D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
Add-Type -Path $lib
$games=[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3')
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($message) [Console]::Error.WriteLine($message)},$null,$games,$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME3\Binaries\Win64\oo2core_8_win64.dll')
$source='E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME3\BioGame\CookedPCConsole\SFXWeapon_AssaultRifle_Avenger.pcc'
$fixture=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\work\avenger-prototype\SFXWeapon_AssaultRifles.pcc'))
$target=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\work\avenger-prototype\Avenger-remapped-fixture.pcc'))
if(Test-Path -LiteralPath $target){throw 'Output already exists'}
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$src=$open.Invoke($null,@($source,$null,$false,$false,$null))
$dst=$open.Invoke($null,@($fixture,$null,$false,$false,$null))
try {
 $cache=[LegendaryExplorerCore.Packages.PackageCache]::new()
 $options=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.RelinkerOptionsPackage]::new($cache)
 $options.ImportExportDependencies=$true
 $options.GenerateImportsForGlobalFiles=$false
 $options.PortExportsAsImportsWhenPossible=$false
 $mode=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter+PortingOption]::AddSingularAsChild
 $clone=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryCloner].GetMethods() | Where-Object {$_.Name -eq 'CloneEntry'} | Select-Object -First 1
 $base=$dst.FindExport('SFXGameContent_Inventory.Default__SFXWeapon_AssaultRifle')
 $baseProps=$base.GetProperties()
 $routes=@(
  @{suffix='Player'; bank='Wwise_Weapons_P_Avenger.Wwise_Weapons_P_Avenger'; sourceId=2655001727; basis='Wwise_Weapons_Standard.Play_weapon_assaultrifle_fire_player'; property='PlayerFireSound'},
  @{suffix='NPC'; bank='Wwise_Weapons_NP_Avenger.Wwise_Weapons_NP_Avenger'; sourceId=1158331171; basis='Wwise_Weapons_Standard.Play_weapon_assaultrifle_fire'; property='FireSound'}
 )
 $result=@()
 foreach($route in $routes){
  $srcBank=$src.FindExport($route.bank)
  if($null -eq $srcBank){throw "Missing bank $($route.bank)"}
  $newBank=$null
  $issues=[LegendaryExplorerCore.Packages.CloningImportingAndRelinking.EntryImporter]::ImportAndRelinkEntries($mode,$srcBank,$dst,$null,$true,$options,[ref]$newBank)
  if($issues.Count){throw "Import issues: $($issues -join ', ')"}
  $newBank.ObjectName=[LegendaryExplorerCore.Unreal.NameReference]::new(('LE2WAR_Avenger_'+$route.suffix+'_Bank'),0)
  $sourceBinary=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($srcBank,$null,$null)
  $remappedPath=Join-Path (Split-Path $target) ('remapped-banks\'+$route.suffix.ToLowerInvariant()+'.bnk')
  $remapped=[IO.File]::ReadAllBytes($remappedPath)
  [LegendaryExplorerCore.Unreal.BinaryConverters.WwiseBank]::WriteBankRaw($remapped,$newBank)
  $targetBinary=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($newBank,$null,$null)
  if($null -eq $targetBinary.BnkFile -or -not [System.Linq.Enumerable]::SequenceEqual([byte[]]$remapped,[byte[]]$targetBinary.BnkFile)){throw 'Remapped bank bytes changed in import'}
  $basis=$dst.FindExport($route.basis)
  $method=$clone.MakeGenericMethod($basis.GetType())
  $event=$method.Invoke($null,@($basis,$null,$true,[int]::MaxValue))
  $event.ObjectName=[LegendaryExplorerCore.Unreal.NameReference]::new(('LE2WAR_Avenger_'+$route.suffix+'_Fire'),0)
  $props=$event.GetProperties()
  $references=$props | Where-Object {$_.Name.ToString() -eq 'References'} | Select-Object -First 1
  if($references.Count -ne 1){throw 'Unexpected platform count'}
  $relationship=$references[0].Properties | Where-Object {$_.Name.ToString() -eq 'Relationships'} | Select-Object -First 1
  $bankProperty=$relationship.Properties | Where-Object {$_.Name.ToString() -eq 'Bank'} | Select-Object -First 1
  if($null -eq $bankProperty){throw 'Missing bank property'}
  $bankProperty.Value=$newBank.UIndex
  $event.WriteProperties($props)
  $eventBinary=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($event,$null,$null)
  $eventBinary.WwiseEventID=[uint32]$route.sourceId
  $event.WriteBinary($eventBinary,$null)
  $targetProp=$baseProps | Where-Object {$_.Name.ToString() -eq $route.property} | Select-Object -First 1
  $targetProp.Value=$event.UIndex
  $result+=@{role=$route.suffix;event=$event.InstancedFullPath;eventId=$route.sourceId;bank=$newBank.InstancedFullPath;bankBytes=$targetBinary.BnkFile.Length}
 }
 $base.WriteProperties($baseProps)
 [LegendaryExplorerCore.Packages.PackageSaver]::Save($dst,$target)
 $result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path (Split-Path $target) 'remapped-route-summary.json') -Encoding utf8
 'PROTOTYPE_SAVED'
} finally {$src.Dispose();$dst.Dispose()}
