$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\work\avenger-prototype'))
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$base=$open.Invoke($null,@('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\BioGame\CookedPCConsole\SFXGame.pcc',$null,$false,$false,$null))
$first=$open.Invoke($null,@([string](Join-Path $root 'native-first-pass.pcc'),$null,$false,$false,$null))
$second=$open.Invoke($null,@([string](Join-Path $root 'merge-test-target\BioGame\CookedPCConsole\SFXGame.pcc'),$null,$false,$false,$null))
try {
 $changed=[System.Collections.Generic.List[object]]::new()
 $repeat=[System.Collections.Generic.List[object]]::new()
 foreach($e in $base.Exports){
  $f=$first.GetUExport($e.UIndex);$g=$second.GetUExport($e.UIndex)
  if($f.InstancedFullPath -ne $e.InstancedFullPath -or $g.InstancedFullPath -ne $e.InstancedFullPath){throw "Export order changed: $($e.UIndex)"}
  $baseHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($e.Data))
  $firstHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($f.Data))
  $secondHash=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($g.Data))
  if($baseHash -ne $firstHash){$changed.Add(@{index=$e.UIndex;path=$e.InstancedFullPath;class=$e.ClassName})}
  if($firstHash -ne $secondHash){$repeat.Add(@{index=$e.UIndex;path=$e.InstancedFullPath;class=$e.ClassName})}
 }
 $added=@();for($i=$base.ExportCount+1;$i -le $first.ExportCount;$i++){$e=$first.GetUExport($i);$added+=@{index=$i;path=$e.InstancedFullPath;class=$e.ClassName}}
 $repeatAdded=@();for($i=$base.ExportCount+1;$i -le $first.ExportCount;$i++){$x=$first.GetUExport($i);$y=$second.GetUExport($i);if($x.InstancedFullPath -ne $y.InstancedFullPath -or -not [System.Linq.Enumerable]::SequenceEqual([byte[]]$x.Data,[byte[]]$y.Data)){$repeatAdded+= $x.InstancedFullPath}}
 @{baseCount=$base.ExportCount;firstCount=$first.ExportCount;secondCount=$second.ExportCount;changed=$changed;repeatChanged=$repeat;added=$added;repeatAddedChanged=$repeatAdded} | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $root 'native-merge-diff.json') -Encoding utf8
 "BASE_CHANGED=$($changed.Count) FIRST_ADDED=$($added.Count) REPEAT_CHANGED=$($repeat.Count) REPEAT_ADDED_CHANGED=$($repeatAdded.Count) COUNTS=$($first.ExportCount)/$($second.ExportCount)"
} finally {$base.Dispose();$first.Dispose();$second.Dispose()}
