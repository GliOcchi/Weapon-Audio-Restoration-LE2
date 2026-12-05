param([Parameter(Mandatory)][string]$ManagerLibraries)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$env:ME3_LIBRARIES = (Resolve-Path -LiteralPath $ManagerLibraries).Path
Add-Type -Path (Join-Path $env:ME3_LIBRARIES 'LegendaryExplorerCore.dll')
Add-Type -Path (Join-Path $env:ME3_LIBRARIES 'SevenZipSharp.dll')
[SevenZip.SevenZipBase]::SetLibraryPath((Join-Path $env:ME3_LIBRARIES '7z64.dll'))

$work = Join-Path $project 'work/n8-patch'
$stageRoot = Join-Path $work ('stage-' + [guid]::NewGuid().ToString('N'))
$title = 'Weapon Audio Restoration - N8 Compatibility Patch'
$stage = Join-Path $stageRoot $title
$dlc = 'DLC_MOD_WAR2_N8Patch'
$priority = 29174
$tlkId = 8619000 + $priority
$gameDlc = 'E:/Programas/Steam/steamapps/common/Mass Effect Legendary Edition/Game/ME2/BioGame/DLC'
foreach ($file in Get-ChildItem -LiteralPath $gameDlc -Filter Mount.dlc -Recurse -File) {
    $mount = [LegendaryExplorerCore.GameFilesystem.MountFile]::new($file.FullName)
    if ($mount.MountPriority -eq $priority -and $file.Directory.Parent.Name -ne $dlc) {
        throw "DLC mount priority already in use: $($file.Directory.Parent.Name)"
    }
}

$dlcPath = Join-Path $stage $dlc
$cooked = (New-Item -ItemType Directory -Path (Join-Path $dlcPath 'CookedPCConsole') -Force).FullName
$mergePath = (New-Item -ItemType Directory -Path (Join-Path $stage 'MergeMods')).FullName
$optionPath = (New-Item -ItemType Directory -Path (Join-Path $stage 'Options/Modern/CookedPCConsole') -Force).FullName
Copy-Item -LiteralPath (Join-Path $work 'merge/CoreAudio.m3m') -Destination (Join-Path $mergePath 'N8Cadence.m3m')

$routes = Get-Content -Raw -LiteralPath (Join-Path $work 'routes.json') | ConvertFrom-Json
$hornet = $routes | Where-Object cls -eq 'Default__SFXWeapon_Hornet'
$hornetInput = Join-Path $project 'work/rebuild/addons/MWP/DLC_MOD_WAR2_MWP/CookedPCConsole/SFXWeapon_Hornet.pcc'
& (Join-Path $PSScriptRoot 'stage_n8_hornet.ps1') -InputPackage $hornetInput -OutputPackage (Join-Path $optionPath 'SFXWeapon_Hornet.pcc') -EventId $hornet.routes.PlayerFireSound.id

$mount = [LegendaryExplorerCore.GameFilesystem.MountFile]::new([LegendaryExplorerCore.Packages.MEGame]::LE2)
$mount.MountPriority = $priority
$mount.ME2Only_DLCFolderName = $dlc
$mount.ME2Only_DLCHumanName = $title
$mount.TLKID = $tlkId
$mount.MountFlags = [LegendaryExplorerCore.GameFilesystem.MountFlag]::new(0,$true)
$mount.WriteMountFile((Join-Path $cooked 'Mount.dlc'))
$strings = [Collections.Generic.List[LegendaryExplorerCore.TLK.TLKStringRef]]::new()
$strings.Add([LegendaryExplorerCore.TLK.TLKStringRef]::new($tlkId,$title,1,-1))
$zipper = [LegendaryExplorerCore.TLK.ME2ME3.HuffmanCompression]::new()
$zipper.LoadInputData($strings)
foreach ($lang in 'INT','DEU','ESN','FRA','ITA','JPN','POL','RUS') {
    $zipper.SaveToFile((Join-Path $cooked "DLC_${priority}_$lang.tlk"))
}
@"
[Core.System]
!CookPaths=CLEAR
+SeekFreePCPaths=..\BIOGame\DLC\$dlc\CookedPC
[Engine.DLCModules]
$dlc=$priority
[DLCInfo]
Version=0
Flags=0
Name=$tlkId
"@ | Set-Content -Encoding ascii -LiteralPath (Join-Path $cooked 'BIOEngine.ini')

$modernToc = Join-Path $stageRoot "toc/$dlc"
$null = New-Item -ItemType Directory -Path $modernToc -Force
Copy-Item -LiteralPath $cooked -Destination $modernToc -Recurse
Copy-Item -LiteralPath (Join-Path $optionPath 'SFXWeapon_Hornet.pcc') -Destination (Join-Path $modernToc 'CookedPCConsole')
$toc = [LegendaryExplorerCore.Unreal.TOCCreator]::CreateDLCTOCForDirectory($modernToc,'LE2')
try { [IO.File]::WriteAllBytes((Join-Path $stage 'Options/Modern/PCConsoleTOC.bin'),$toc.ToArray()) } finally { $toc.Dispose() }
$toc = [LegendaryExplorerCore.Unreal.TOCCreator]::CreateDLCTOCForDirectory($dlcPath,'LE2')
try { [IO.File]::WriteAllBytes((Join-Path $dlcPath 'PCConsoleTOC.bin'),$toc.ToArray()) } finally { $toc.Dispose() }

# Positive checks for the three WAR profiles that install the Modern Hornet.
$alts = foreach ($profile in 'Modern','KeepModern','KeepAll') {
    '(Condition=COND_ALL_DLC_PRESENT,ConditionalDLC="DLC_EXP_MdrnWpn;DLC_MOD_WAR2_Core[optionkey=[option=+' + $profile +
        ']]",ModOperation=OP_ADD_FOLDERFILES_TO_CUSTOMDLC,ModAltDLC=Options\Modern,ModDestDLC=' + $dlc +
        ',FriendlyName="Modern Hornet audio",Description="Apply when the installed WAR profile covers the Modern Hornet.",OptionKey=PatchHornet' + $profile + ',Hidden=true)'
}
@(
    '[ModManager]','cmmver=10','[ModInfo]','game=LE2',"modname=$title",'modver=1.0','moddev=Local',
    'moddesc=Install after N8 Weapons Remix 1.4 and Weapon Audio Restoration 1.0.1.',
    'requireddlc=DLC_MOD_N8_Weapons_Remix;DLC_MOD_WAR2_Core',
    '[BASEGAME]','moddir=.','mergemods=N8Cadence.m3m',
    '[CUSTOMDLC]',"sourcedirs=$dlc","destdirs=$dlc",('altdlc=(' + ($alts -join ',') + ')')
) | Set-Content -LiteralPath (Join-Path $stage 'moddesc.ini') -Encoding utf8

$files = [Collections.Generic.Dictionary[string,string]]::new()
foreach ($item in @(Get-Item -LiteralPath $stage) + @(Get-ChildItem -LiteralPath $stage -Recurse)) {
    $relative = [IO.Path]::GetRelativePath($stageRoot,$item.FullName)
    if ($item.PSIsContainer) { $files.Add($relative,[System.Management.Automation.Language.NullString]::Value) }
    else { $files.Add($relative,$item.FullName) }
}
$archive = Join-Path $stageRoot 'WAR LE2 - N8 Compatibility Patch.7z'
$zip = [SevenZip.SevenZipCompressor]::new()
$zip.ArchiveFormat = 'SevenZip'
$zip.CompressionLevel = 'None'
$zip.CompressionMethod = 'Copy'
$zip.CustomParameters.Add('s','off')
$zip.CompressFileDictionary($files,$archive,'',$null)
$reader = [SevenZip.SevenZipExtractor]::new($archive)
try {
    $entries = @($reader.ArchiveFileData | Where-Object {!$_.IsDirectory})
    if ($entries.Count -ne 15) { throw 'Unexpected archive contents' }
    foreach ($entry in $entries) {
        $stream = [IO.MemoryStream]::new()
        try {
            $reader.ExtractFile($entry.Index,$stream)
            $stream.Position = 0
            if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash -LiteralPath $files[$entry.FileName]).Hash) {
                throw "Archive mismatch: $($entry.FileName)"
            }
        } finally { $stream.Dispose() }
    }
} finally { $reader.Dispose() }
$probe = Join-Path $project 'tools/MergeProbe/bin/Debug/net8.0/MergeProbe.dll'
dotnet $probe archive $archive
if ($LASTEXITCODE) { throw 'Mod Manager archive validation failed' }
Write-Output "VERIFIED $archive"
