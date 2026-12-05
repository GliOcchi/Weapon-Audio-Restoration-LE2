$ErrorActionPreference='Stop'
$project=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$r=Join-Path $project 'work/rebuild'
$env:ME3_LIBRARIES=(Resolve-Path (Join-Path $project '../LE1 Weapon Audio Restoration/work/tools/M3-10.0.1-140')).Path
Add-Type -Path (Join-Path $env:ME3_LIBRARIES 'SevenZipSharp.dll')
[SevenZip.SevenZipBase]::SetLibraryPath((Join-Path $env:ME3_LIBRARIES '7z64.dll'))
$output=Join-Path $project 'Private build/Weapon Audio Restoration LE2 0.2.7z'
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($output)) | Out-Null
$stage=Join-Path $r 'addons'
$files=[Collections.Generic.Dictionary[string,string]]::new()
foreach($part in 'Core','MWP','CERW'){$files.Add("$part\moddesc.ini",(Join-Path $stage "$part/moddesc.ini"))}
$files.Add('Core\MergeMods\CoreAudio.m3m',(Join-Path $stage 'Core/MergeMods/CoreAudio.m3m'))
foreach($row in (Get-Content -Raw (Join-Path $r 'package-validation.json') | ConvertFrom-Json)){
 $name=$row.module+'\DLC_MOD_WAR2_'+$row.module+'\CookedPCConsole\'+[IO.Path]::GetFileName($row.file)
 $path=Join-Path $stage $name
 if((Get-FileHash $path).Hash -ne $row.outputHash){throw "Staging differed from validated package $name"}
 $files.Add($name,$path)
}
foreach($part in 'Core','MWP','CERW'){
 $dlc="$part\DLC_MOD_WAR2_$part"
 foreach($file in @('PCConsoleTOC.bin','CookedPCConsole\Mount.dlc','CookedPCConsole\BIOEngine.ini')){
  $name="$dlc\$file";$files.Add($name,(Join-Path $stage $name))
 }
 $pri=@{Core=29170;MWP=29171;CERW=29172;UOP=29173}[$part]
 foreach($lang in 'INT','DEU','ESN','FRA','ITA','JPN','POL','RUS'){
  $name="$dlc\CookedPCConsole\DLC_${pri}_$lang.tlk";$files.Add($name,(Join-Path $stage $name))
 }
}
foreach($key in @($files.Keys)){
 $directory=[IO.Path]::GetDirectoryName($key)
 while($directory){
  if(!$files.ContainsKey($directory)){$files.Add($directory,[System.Management.Automation.Language.NullString]::Value)}
  $directory=[IO.Path]::GetDirectoryName($directory)
 }
}
$c=[SevenZip.SevenZipCompressor]::new()
$c.ArchiveFormat='SevenZip';$c.CompressionLevel='None';$c.CompressionMethod='Copy';$c.CustomParameters.Add('s','off')
$c.CompressFileDictionary($files,$output,'',$null)
$z=[SevenZip.SevenZipExtractor]::new($output)
try{
 if($z.ArchiveFileData.Count -ne $files.Count){throw 'Unexpected archive inventory'}
 foreach($e in $z.ArchiveFileData){if($e.IsDirectory){continue};$s=[IO.MemoryStream]::new();try{
  $z.ExtractFile($e.Index,$s);$s.Position=0
  if((Get-FileHash -InputStream $s).Hash -ne (Get-FileHash -LiteralPath $files[$e.FileName]).Hash){throw "Archive mismatch $($e.FileName)"}
 } finally{$s.Dispose()}}
}finally{$z.Dispose()}
dotnet (Join-Path $project 'tools/MergeProbe/bin/Debug/net8.0/MergeProbe.dll') archive $output
if($LASTEXITCODE){throw 'Native archive validation failed'}
"ARCHIVE_VERIFIED files=$($files.Count) path=$output"
