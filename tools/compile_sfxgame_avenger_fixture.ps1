$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\work\avenger-prototype'))
$gameRoot=Join-Path $root 'script-test'
$package=Join-Path $gameRoot 'BioGame\CookedPCConsole\SFXGame.pcc'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$pk=$open.Invoke($null,@([string]$package,$null,$false,$false,$null))
try {
 $before=@{}
 foreach($ex in $pk.Exports){$before[$ex.UIndex]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ex.Data))}
 $options=[LegendaryExplorerCore.UnrealScript.UnrealScriptOptionsPackage]::new()
 $options.GamePathOverride=$gameRoot
 $lib=[LegendaryExplorerCore.UnrealScript.FileLib]::new($pk,$false)
 if(-not $lib.Initialize($options,$false)){throw 'FileLib initialization failed'}
 $target=$pk.FindExport('SFXWeapon.PlayOwnedFireEffects')
 $source=Get-Content -LiteralPath (Join-Path $root 'PlayOwnedFireEffects.uc') -Raw
 $result=[LegendaryExplorerCore.UnrealScript.UnrealScriptCompiler]::CompileFunction($target,$source,$lib,$options)
 $result.Item2.ToString() | Set-Content -LiteralPath (Join-Path $root 'sfxgame-compile.log') -Encoding utf8
 if($result.Item2.HasErrors -or $null -eq $result.Item1){throw 'Script compilation failed; see sfxgame-compile.log'}
 $changed=@()
 foreach($ex in $pk.Exports){if($before[$ex.UIndex] -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($ex.Data))){$changed+=$ex.InstancedFullPath}}
 $changed | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $root 'sfxgame-compile-changes.json') -Encoding utf8
 if($changed.Count -ne 1 -or $changed[0] -ne 'SFXWeapon.PlayOwnedFireEffects'){throw "Unexpected compile changes: $($changed -join ', ')"}
 $output=Join-Path $root 'SFXGame-script-fixture.pcc'
 if(Test-Path -LiteralPath $output){throw 'Output exists'}
 [LegendaryExplorerCore.Packages.PackageSaver]::Save($pk,[string]$output)
 'SFXGAME_COMPILE_OK'
} finally {$pk.Dispose()}
