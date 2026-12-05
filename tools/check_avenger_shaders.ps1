$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root='D:\Mods\Codex\Mass Effect\LE2 Weapon Audio Restoration\work\avenger-prototype'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$a=$open.Invoke($null,@([string](Join-Path $root 'SFXWeapon_AssaultRifles.pcc'),$null,$false,$false,$null))
$b=$open.Invoke($null,@([string](Join-Path $root 'Avenger-remapped-fixture.pcc'),$null,$false,$false,$null))
try {
 $left=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($a.FindExport('SeekFreeShaderCache'),$null,$null)
 $right=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($b.FindExport('SeekFreeShaderCache'),$null,$null)
 if($left.Shaders.Count -ne $right.Shaders.Count){throw 'Shader count changed'}
 $failures=@()
 $leftEntries=@($left.Shaders.GetEnumerator())
 $rightEntries=@($right.Shaders.GetEnumerator())
 for($i=0;$i -lt $left.Shaders.Count;$i++){
  $x=$leftEntries[$i].Value;$y=$rightEntries[$i].Value
  if($x.Guid -ne $y.Guid -or $x.ShaderType.ToString() -ne $y.ShaderType.ToString() -or $x.Frequency -ne $y.Frequency -or $x.ParameterMapCRC -ne $y.ParameterMapCRC -or $x.InstructionCount -ne $y.InstructionCount -or [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($x.ShaderByteCode)) -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($y.ShaderByteCode))){$failures+=$i}
 }
 @{count=$left.Shaders.Count;failures=$failures;leftMaterialMaps=$left.MaterialShaderMaps.Count;rightMaterialMaps=$right.MaterialShaderMaps.Count} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $root 'shader-semantic-check.json') -Encoding utf8
 if($failures.Count -or $left.MaterialShaderMaps.Count -ne $right.MaterialShaderMaps.Count){throw 'Shader semantic mismatch'}
 "SHADER_BYTECODE_OK $($left.Shaders.Count)"
} finally {$a.Dispose();$b.Dispose()}
