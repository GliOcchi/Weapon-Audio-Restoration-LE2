$ErrorActionPreference='Stop'
Add-Type -Path 'D:\Mods\Codex\Mass Effect\LE1 Weapon Audio Restoration\work\tools\M3-10.0.1-140\LegendaryExplorerCore.dll'
[LegendaryExplorerCore.LegendaryExplorerCoreLib]::InitLib([System.Threading.Tasks.TaskScheduler]::Default,[Action[string]]{param($m) [Console]::Error.WriteLine($m)},$null,[LegendaryExplorerCore.Packages.MEGame[]]@('LE1','LE2','LE3'),$false)
[LegendaryExplorerCore.Compression.OodleHelper]::LoadOodleDll('E:\Programas\Steam\steamapps\common\Mass Effect Legendary Edition\Game\ME2\Binaries\Win64\oo2core_8_win64.dll')
$root=Join-Path $PSScriptRoot '../work/rebuild'
$base='E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game'
$open=[LegendaryExplorerCore.Packages.MEPackageHandler].GetMethods() | Where-Object {$_.Name -eq 'OpenMEPackage' -and $_.GetParameters()[0].ParameterType -eq [string]} | Select-Object -First 1
$rows=foreach($game in 'ME3','ME2'){
 $files=Get-ChildItem "$base/$game/BioGame" -Recurse -Filter 'SFX*Weapon*.pcc' | Where-Object {$_.Name -notmatch '(_LOC_|^SFXWeaponMods|^SFXWeaponImages)'}
 foreach($file in $files){
  $pkg=$open.Invoke($null,@($file.FullName,$null,$false,$false,$null))
  try{
   $bankFolder=Join-Path $root ("banks/"+$game+"/"+$file.Directory.Parent.Name+"/"+$file.BaseName)
   $evs=@();$cdos=@();$banks=@()
   foreach($e in $pkg.Exports){
    if($e.ClassName -eq 'WwiseEvent'){
     $bin=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($e,$null,$null)
     $evs+=@{name=$e.InstancedFullPath;id=if($game -eq 'ME3'){[uint32]([long]($e.GetProperties() | Where-Object {$_.Name.Name -eq 'Id'}).Value -band 4294967295)}else{[uint32]$bin.WwiseEventID}}
    }elseif($e.ClassName -eq 'WwiseBank'){
     $bin=[LegendaryExplorerCore.Unreal.BinaryConverters.ObjectBinary]::From($e,$null,$null)
     if($bin.BnkFile.Length -gt 0){
      [IO.Directory]::CreateDirectory($bankFolder) | Out-Null
      $bnk=Join-Path $bankFolder ($e.InstancedFullPath+'.bnk')
      [IO.File]::WriteAllBytes($bnk,$bin.BnkFile)
      $banks+=@{name=$e.InstancedFullPath;file=[IO.Path]::GetFullPath($bnk)}
     }
    }elseif($e.ObjectName.Name -match '^Default__SFX(Heavy)?Weapon'){
     $props=@{};$audio=@{}
     foreach($prop in $e.GetProperties()){if($prop -is [LegendaryExplorerCore.Unreal.ObjectProperty] -and $prop.Value -and $pkg.GetEntry($prop.Value).ClassName -eq 'WwiseEvent'){$audio[$prop.Name.Name]=$pkg.GetEntry($prop.Value).InstancedFullPath};if($prop.Name.Name -in 'FireSound','PlayerFireSound','NonPlayerFireSound','PlayerFireLowSound','PlayerFireMedSound','PlayerFireHighSound' -and $prop.Value){$props[$prop.Name.Name]=$pkg.GetEntry($prop.Value).InstancedFullPath}}
     $cdos+=@{name=$e.InstancedFullPath;pretty=($e.GetProperties() | Where-Object {$_.Name.Name -eq 'PrettyName'}).Value;super=$e.SuperClassName;audio=$audio;routes=$props}
    }
   }
   @{game=$game;file=$file.FullName;events=$evs;classes=$cdos;banks=$banks}
  }finally{$pkg.Dispose()}
 }
}
$rows | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $root 'inventory.json') -Encoding utf8
