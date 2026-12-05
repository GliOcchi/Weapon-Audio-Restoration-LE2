$ErrorActionPreference='Stop'
$lib='D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
Add-Type -Path $lib
$games=[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3')
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($message) [Console]::Error.WriteLine($message)},$null,$games,$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\work\avenger-prototype'))
$before=$open.Invoke($null,@([string](Join-Path $root 'SFXWeapon_AssaultRifles.pcc'),$null,$false,$false,$null))
$after=$open.Invoke($null,@([string](Join-Path $root 'Avenger-routed-fixture.pcc'),$null,$false,$false,$null))
try {
 $changed=@();$missing=@();$added=@()
 foreach($ex in $before.Exports){$other=$after.FindExport($ex.InstancedFullPath);if($null -eq $other){$missing+=$ex.InstancedFullPath;continue};if([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ex.Data)) -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($other.Data))){$changed+=$ex.InstancedFullPath}}
 foreach($ex in $after.Exports){if($null -eq $before.FindExport($ex.InstancedFullPath)){$added+=@{path=$ex.InstancedFullPath;class=$ex.ClassName}}}
 Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public static class ShaderByteDiff {
 public static string Summarize(byte[] before, byte[] after) {
  if (before.Length != after.Length) return "length differs";
  int groups=0, violations=0;
  var deltas=new Dictionary<long,int>();
  for(int i=0;i<before.Length;) {
   if(before[i]==after[i]) {i++; continue;}
   int start=i;
   while(i<before.Length && before[i]!=after[i]) i++;
   int length=i-start;
   if(length>4 || start+4>before.Length) {violations++;continue;}
   long delta=(long)BitConverter.ToUInt32(after,start)-BitConverter.ToUInt32(before,start);
   if(!deltas.ContainsKey(delta)) deltas[delta]=0;
   deltas[delta]++; groups++;
  }
  var parts=new List<string>();
  foreach(var kv in deltas) parts.Add(kv.Key+":"+kv.Value);
  return "groups="+groups+" violations="+violations+" deltas="+string.Join(",",parts);
 }
}
"@
 $old=$before.FindExport('SeekFreeShaderCache').Data
 $new=$after.FindExport('SeekFreeShaderCache').Data
 [ShaderByteDiff]::Summarize($old,$new)
 'Shader export offset delta: '+($after.FindExport('SeekFreeShaderCache').DataOffset - $before.FindExport('SeekFreeShaderCache').DataOffset)

 $report=@{changed=$changed;missing=$missing;added=$added;beforeExportCount=$before.ExportCount;afterExportCount=$after.ExportCount}
 $report | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'export-diff.json') -Encoding utf8
 if($missing.Count -or $changed.Count -ne 1 -or $changed[0] -ne 'SFXGameContent_Inventory.Default__SFXWeapon_AssaultRifle' -or $added.Count -ne 4){throw 'Unexpected package export diff'}
 'EXPORT_DIFF_OK'
} finally {$before.Dispose();$after.Dispose()}


