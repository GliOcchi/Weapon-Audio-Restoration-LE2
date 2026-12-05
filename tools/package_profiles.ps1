param([string]$ManagerLibraries, [switch]$SkipManagerChecks, [string]$ModDescriptor, [switch]$N8)
$ErrorActionPreference = 'Stop'
$version = '1.2'
$project = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$rebuild = Join-Path $project 'work/rebuild'
$fireFix = Join-Path $project 'work/hurricane-fix'
$audioBuild = Join-Path $fireFix 'standard'
$variant = if (!$N8) { ' - Standard bank' } else { '' }
if (!$ManagerLibraries) {
    $ManagerLibraries = (Resolve-Path (Join-Path $project '../LE1 Weapon Audio Restoration/work/tools/M3-10.0.1-140')).Path
}
$env:ME3_LIBRARIES = $ManagerLibraries
Add-Type -Path (Join-Path $ManagerLibraries 'LegendaryExplorerCore.dll')
Add-Type -Path (Join-Path $ManagerLibraries 'SevenZipSharp.dll')
[SevenZip.SevenZipBase]::SetLibraryPath((Join-Path $ManagerLibraries '7z64.dll'))
$build = Join-Path $project ('work/profiles/' + [guid]::NewGuid().ToString('N'))
$stage = Join-Path $build 'Weapon Audio Restoration'
$dlc = 'DLC_MOD_WAR2_Core'
$core = Join-Path $stage $dlc
$null = New-Item -ItemType Directory -Path $stage
Copy-Item -LiteralPath (Join-Path $rebuild "addons/Core/$dlc") -Destination $core -Recurse
$mergeDir = (New-Item -ItemType Directory -Path (Join-Path $stage 'MergeMods')).FullName
Copy-Item -LiteralPath (Join-Path $audioBuild 'merge/CoreAudio.m3m') -Destination $mergeDir
if ($N8) {
    if (!$ModDescriptor) { throw 'Integrated N8 support requires the release descriptor' }
    $n8Build = Join-Path $fireFix 'n8'
    Copy-Item -LiteralPath (Join-Path $n8Build 'merge/CoreAudio.m3m') -Destination (Join-Path $stage 'MergeMods/N8Cadence.m3m')
}
$fallback = Join-Path $rebuild 'vanilla-fallbacks'
Copy-Item -LiteralPath (Join-Path $fallback 'WAR2_VanillaEvents.pcc') -Destination (Join-Path $core 'CookedPCConsole')
Copy-Item -LiteralPath (Join-Path $fallback 'VanillaFireRouting.m3m') -Destination (Join-Path $stage 'MergeMods')
$engineIni = Join-Path $core 'CookedPCConsole/BIOEngine.ini'
Add-Content -LiteralPath $engineIni -Value ([Environment]::NewLine + (Get-Content -Raw -LiteralPath (Join-Path $fallback 'DynamicLoadMapping.ini')))
$baseToc = [LegendaryExplorerCore.Unreal.TOCCreator]::CreateDLCTOCForDirectory($core,'LE2')
try { [IO.File]::WriteAllBytes((Join-Path $core 'PCConsoleTOC.bin'),$baseToc.ToArray()) } finally { $baseToc.Dispose() }
$rows = Get-Content -Raw (Join-Path $rebuild 'package-validation.json') | ConvertFrom-Json
$typhoonRow = $rows | Where-Object { $_.module -eq 'MWP' -and [IO.Path]::GetFileName($_.file) -eq 'SFXWeapon_Typhoon.pcc' }
$typhoonInput = Join-Path $rebuild 'addons/MWP/DLC_MOD_WAR2_MWP/CookedPCConsole/SFXWeapon_Typhoon.pcc'
if (!$typhoonRow -or (Get-FileHash -LiteralPath $typhoonInput).Hash -ne $typhoonRow.outputHash) {
    throw 'Unexpected Modern Typhoon input'
}
$typhoonOverride = Join-Path $build 'SFXWeapon_Typhoon.pcc'
& (Join-Path $PSScriptRoot 'stage_typhoon_npc.ps1') -InputPackage $typhoonInput -OutputPackage $typhoonOverride
$typhoonRow.outputHash = (Get-FileHash -LiteralPath $typhoonOverride).Hash
$hurricaneRow = $rows | Where-Object { $_.module -eq 'MWP' -and [IO.Path]::GetFileName($_.file) -eq 'SFXWeapon_Hurricane.pcc' }
$hurricaneInput = Join-Path $rebuild 'addons/MWP/DLC_MOD_WAR2_MWP/CookedPCConsole/SFXWeapon_Hurricane.pcc'
if (!$hurricaneRow -or (Get-FileHash -LiteralPath $hurricaneInput).Hash -ne $hurricaneRow.outputHash) {
    throw 'Unexpected Modern Hurricane input'
}
$hurricaneOverride = Join-Path $build 'SFXWeapon_Hurricane.pcc'
& (Join-Path $PSScriptRoot 'stage_per_shot_audio.ps1') -InputPackage $hurricaneInput -OutputPackage $hurricaneOverride -Weapon Hurricane
$hurricaneRow.outputHash = (Get-FileHash -LiteralPath $hurricaneOverride).Hash
$routeRows = Get-Content -Raw (Join-Path $audioBuild 'routes.json') | ConvertFrom-Json -AsHashtable
$n8HornetProfiles = @('Modern','KeepModern','KeepAll')
if ($N8) {
    $hornetRow = $rows | Where-Object { $_.module -eq 'MWP' -and [IO.Path]::GetFileName($_.file) -eq 'SFXWeapon_Hornet.pcc' }
    $n8Routes = Get-Content -Raw -LiteralPath (Join-Path $n8Build 'routes.json') | ConvertFrom-Json
    $hornetRoute = $n8Routes | Where-Object cls -eq 'Default__SFXWeapon_Hornet'
    $hornetInput = Join-Path $rebuild 'addons/MWP/DLC_MOD_WAR2_MWP/CookedPCConsole/SFXWeapon_Hornet.pcc'
    if ((Get-FileHash -LiteralPath $hornetInput).Hash -ne $hornetRow.outputHash) { throw 'Unexpected Modern Hornet input' }
    $hornetRouted = Join-Path $build 'Hornet-N8-route.pcc'
    $hornetOverride = Join-Path $build 'SFXWeapon_Hornet.pcc'
    & (Join-Path $PSScriptRoot 'stage_n8_hornet.ps1') -InputPackage $hornetInput -OutputPackage $hornetRouted -EventId $hornetRoute.routes.PlayerFireSound.id
    & (Join-Path $PSScriptRoot 'stage_per_shot_audio.ps1') -InputPackage $hornetRouted -OutputPackage $hornetOverride -Weapon Hornet
}
$modern = 'DLC_EXP_MdrnWpn'
$cerberus = 'DLC_MOD_CERW'
$both = "$modern;$cerberus"
$profiles = @(
    [ordered]@{key='Vanilla'; name='Vanilla Only'; description='Restores audio for the base game and DLC weapons.'}
    [ordered]@{key='KeepModern'; name='Both Packs - Remove Cerberus Weapons Dupes'; description="Matches the Cerberus Weapons option 'Remove Cerberus Weapons'. Use Modern Harrier and Hornet audio."; req=$both; mods=@('CERW','MWP'); omit=@('SFXWeapon_AssaultRifle_Cerberus_Harrier.pcc','SFXWeapon_SMG_Cerberus_Hornet.pcc')}
    [ordered]@{key='KeepCerberus'; name='Both Packs - Remove Modern Weapon Pack Dupes'; description="Matches the Cerberus Weapons option 'Remove Modern Weapon Pack'. Use Cerberus Harrier and Hornet audio."; req=$both; mods=@('CERW','MWP'); omit=@('SFXWeapon_Harrier.pcc','SFXWeapon_Hornet.pcc')}
    [ordered]@{key='KeepAll'; name='Both packs - Keep Duplicates'; description="Matches the Cerberus option 'Do Nothing'. Restores audio for both versions of the Harrier and Hornet."; req=$both; mods=@('CERW','MWP')}
    [ordered]@{key='Cerberus'; name='Vanilla + Cerberus Weapons'; description='Includes Cerberus Weapons audio.'; req="$cerberus;-$modern"; mods=@('CERW')}
    [ordered]@{key='Modern'; name='Vanilla + Modern Weapon Pack'; description='Includes Modern Weapon Pack audio.'; req="$modern;-$cerberus"; mods=@('MWP')}
)
# The two compatibility INIs in Cerberus Weapons 1.2.1 are both 1656 bytes.
# Its unchanged INI is 495 bytes. Check the actual payload before using option metadata.
$alts = @()
$installedFiles = "BioGame\DLC\$cerberus\CookedPCConsole\BIOGame.ini;BioGame\DLC\$modern\CookedPCConsole\Mount.dlc"
foreach ($layout in @{FilteredBoth=1656;UnfilteredBoth=495}.GetEnumerator() | Sort-Object Name) {
    $alts += "(Condition=COND_SPECIFIC_SIZED_FILES,RequiredFileRelativePaths=$installedFiles,RequiredFileSizes=$($layout.Value);118,ModOperation=OP_NOTHING,FriendlyName=Modern Weapon Pack + Cerberus Weapons Installed,Description=Check installed weapon configuration.,OptionKey=$($layout.Key),Hidden=true)"
}
$cerberusOptionNames = @{1='Do Nothing'; 2='Remove Modern Weapon Pack'; 3='Remove Cerberus Weapons'}
foreach($id in 1..3){
    $alts += "(Condition=COND_ALL_DLC_PRESENT,ConditionalDLC=`"$modern;$cerberus[optionkey=[option=+$id]]`",ModOperation=OP_NOTHING,FriendlyName=$($cerberusOptionNames[$id]) option.,Description=Read installed option.,OptionKey=Recorded$id,Hidden=true)"
}
$alts += '(Condition=COND_MANUAL,ModOperation=OP_NOTHING,FriendlyName=Cerberus Weapons option could not be detected.,Description=Detect missing option metadata.,OptionKey=UnknownSetting,Hidden=true,DependsOnKeys=-Recorded1;-Recorded2;-Recorded3,DependsOnMetAction=ACTION_DISALLOW_SELECT_CHECKED,DependsOnNotMetAction=ACTION_DISALLOW_SELECT)'
# Mod Manager prints one line per visible dependency. Resolve compound checks
# in hidden options so the displayed requirements describe the selected setup.
$resolvedProfiles = @(
    @{key='ResolvedKeepCerberus'; name='Remove Modern Weapons option.'; dependsOn='+FilteredBoth;-Recorded3;-UnknownSetting'}
    @{key='ResolvedKeepAll'; name='Do Nothing option.'; dependsOn='+UnfilteredBoth;-UnknownSetting'}
)
foreach ($resolved in $resolvedProfiles) {
    $alts += "(Condition=COND_MANUAL,ModOperation=OP_NOTHING,FriendlyName=$($resolved.name),Description=Resolve the installed Cerberus Weapons option.,OptionKey=$($resolved.key),Hidden=true,DependsOnKeys=$($resolved.dependsOn),DependsOnMetAction=ACTION_DISALLOW_SELECT_CHECKED,DependsOnNotMetAction=ACTION_DISALLOW_SELECT)"
}
$alts += '(Condition=COND_MANUAL,ModOperation=OP_NOTHING,FriendlyName=Anything,Description=Vanilla Only is available for any weapon pack setup.,OptionKey=AnySetup,Hidden=true,CheckedByDefault=true)'
$profileGate = @{
    KeepAll='+UnfilteredBoth;+ResolvedKeepAll'
    KeepModern='+FilteredBoth;+Recorded3'
    KeepCerberus='+FilteredBoth;+ResolvedKeepCerberus'
}
$manifest = [ordered]@{}
foreach ($profile in $profiles) {
    $key = $profile.key
    $argsList = @(('FriendlyName="' + $profile.name + '"'),('Description="' + $profile.description + '"'),"OptionKey=$key",'OptionGroup="Weapon audio profile"')
    $payload = @()
    foreach ($row in $rows) {
        $file = [IO.Path]::GetFileName($row.file)
        if ($row.module -ne 'Core' -and ($row.module -notin $profile.mods -or $file -in $profile.omit)) { continue }
        $source = Join-Path $rebuild ("addons/{0}/DLC_MOD_WAR2_{0}/CookedPCConsole/{1}" -f $row.module, $file)
        if ($row -eq $typhoonRow) { $source = $typhoonOverride }
        if ($row -eq $hurricaneRow) { $source = $hurricaneOverride }
        if ((Get-FileHash -LiteralPath $source).Hash -ne $row.outputHash) { throw "Invalid input: $file" }
        $payload += $file
        if ($row.module -eq 'Core') { continue }
        $option = Join-Path $stage "Options/$key/CookedPCConsole"
        $null = [IO.Directory]::CreateDirectory($option)
        Copy-Item -LiteralPath $source -Destination $option
    }
    if ($key -eq 'Vanilla') {
        $argsList += 'Condition=COND_MANUAL','ModOperation=OP_NOTHING','DependsOnKeys=+AnySetup','DependsOnMetAction=ACTION_ALLOW_SELECT','DependsOnNotMetAction=ACTION_ALLOW_SELECT'
    } else {
        $argsList += 'ModOperation=OP_ADD_FOLDERFILES_TO_CUSTOMDLC',"ModAltDLC=Options\$key","ModDestDLC=$dlc",('DLCRequirements="' + $profile.req + '"')
        # The manager puts its one declared default first. When that single-pack
        # profile is unavailable it selects the applicable automatic profile,
        # or the first available manual profile, which is Vanilla Only.
        switch ($key) {
            'Cerberus' { $argsList += 'Condition=COND_MANUAL','CheckedByDefault=true' }
            'Modern' { $argsList += 'Condition=COND_SPECIFIC_DLC_SETUP',"ConditionalDLC=+$($profile.req)" }
            default {
                $argsList += 'Condition=COND_ALL_DLC_PRESENT',"ConditionalDLC=$both","DependsOnKeys=$($profileGate[$key])",'DependsOnMetAction=ACTION_ALLOW_SELECT_CHECKED','DependsOnNotMetAction=ACTION_DISALLOW_SELECT'
            }
        }
        if ($key -ne 'Cerberus') { $argsList += 'ApplicableAutoText=""','NotApplicableAutoText=""' }
        $layout = Join-Path $build "toc/$key/$dlc"
        $null = [IO.Directory]::CreateDirectory($layout)
        Copy-Item -LiteralPath (Join-Path $core 'CookedPCConsole') -Destination $layout -Recurse
        Copy-Item -Path "$option/*.pcc" -Destination (Join-Path $layout 'CookedPCConsole')
        $toc = [LegendaryExplorerCore.Unreal.TOCCreator]::CreateDLCTOCForDirectory($layout,'LE2')
        try { [IO.File]::WriteAllBytes((Join-Path $stage "Options/$key/PCConsoleTOC.bin"),$toc.ToArray()) } finally { $toc.Dispose() }

        if ($N8 -and $key -in $n8HornetProfiles) {
            $n8Profile = Join-Path $stage "Options/N8Hornet/$key"
            $n8Cooked = (New-Item -ItemType Directory -Force (Join-Path $n8Profile 'CookedPCConsole')).FullName
            Copy-Item -LiteralPath $hornetOverride -Destination $n8Cooked
            Copy-Item -LiteralPath $hornetOverride -Destination (Join-Path $layout 'CookedPCConsole') -Force
            $toc = [LegendaryExplorerCore.Unreal.TOCCreator]::CreateDLCTOCForDirectory($layout,'LE2')
            try { [IO.File]::WriteAllBytes((Join-Path $n8Profile 'PCConsoleTOC.bin'),$toc.ToArray()) } finally { $toc.Dispose() }
        }
    }
    $manifest[$key] = @($payload | Sort-Object)
    $alts += '(' + ($argsList -join ',') + ')'
}
$stagedDescriptor = Join-Path $stage 'moddesc.ini'
if ($ModDescriptor) {
    $descriptor = [IO.File]::ReadAllText((Resolve-Path -LiteralPath $ModDescriptor).Path)
    $versionLine = '(?m)^([ \t]*modver[ \t]*=[ \t]*)[^\r\n]+'
    if ([regex]::Matches($descriptor, $versionLine).Count -ne 1) { throw 'Expected exactly one modver field' }
    $descriptor = [regex]::Replace($descriptor, $versionLine, ('${1}' + $version))
    if ($N8) {
        $baseMerge = '(?im)^mergemods[ \t]*=[ \t]*CoreAudio\.m3m;VanillaFireRouting\.m3m[ \t]*$'
        # Match CRLF without consuming the newline that belongs to the descriptor.
        $baseMerge = $baseMerge.Replace('$','(?=\r?$)')
        if ([regex]::Matches($descriptor,$baseMerge).Count -ne 1 -or $descriptor -match '(?im)^altfiles\s*=') {
            throw 'Unexpected release merge descriptor'
        }
        $standard = '(Condition=COND_MANUAL,ModOperation=OP_APPLY_MERGEMODS,MergeFiles=CoreAudio.m3m,FriendlyName="Standard weapon audio bank",Description="Use the standard WAR bank.",OptionKey=StandardAudio,DependsOnKeys=-N8Detected,DependsOnMetAction=ACTION_DISALLOW_SELECT_CHECKED,DependsOnNotMetAction=ACTION_DISALLOW_SELECT,Hidden=true)'
        $n8Bank = '(Condition=COND_MANUAL,ModOperation=OP_APPLY_MERGEMODS,MergeFiles=N8Cadence.m3m,FriendlyName="N8 weapon cadence audio bank",Description="Use the N8 WAR bank.",OptionKey=N8Audio,DependsOnKeys=+N8Detected,DependsOnMetAction=ACTION_DISALLOW_SELECT_CHECKED,DependsOnNotMetAction=ACTION_DISALLOW_SELECT,Hidden=true)'
        $descriptor = [regex]::Replace($descriptor,$baseMerge,("mergemods = VanillaFireRouting.m3m`r`naltfiles = ($standard,$n8Bank)"))
        $n8Alts = @('(Condition=COND_DLC_PRESENT,ConditionalDLC=DLC_MOD_N8_Weapons_Remix,ModOperation=OP_NOTHING,FriendlyName="N8 Weapons Remix",Description="Apply the N8 cadence when installed.",OptionKey=N8Detected,Hidden=true)')
        foreach ($profile in $n8HornetProfiles) {
            $n8Alts += "(Condition=COND_MANUAL,ModOperation=OP_ADD_FOLDERFILES_TO_CUSTOMDLC,ModAltDLC=Options\N8Hornet\$profile,ModDestDLC=$dlc,FriendlyName=`"N8 Modern Hornet audio`",Description=`"Use the N8 Hornet sound for this WAR profile.`",OptionKey=N8Hornet$profile,DependsOnKeys=+N8Detected;+$profile,DependsOnMetAction=ACTION_DISALLOW_SELECT_CHECKED,DependsOnNotMetAction=ACTION_DISALLOW_SELECT,Hidden=true)"
        }
        $altLine = '(?im)^(altdlc[ \t]*=[ \t]*\(.*)\)(?=\r?$)'
        if ([regex]::Matches($descriptor,$altLine).Count -ne 1) { throw 'Unexpected release profile descriptor' }
        $descriptor = [regex]::Replace($descriptor,$altLine,('${1},' + ($n8Alts -join ',') + ')'))
    }
    [IO.File]::WriteAllText($stagedDescriptor, $descriptor)
} else {
    @('[ModManager]','cmmver=10','[ModInfo]','game=LE2','modname=Weapon Audio Restoration',"modver=$version",'moddev=Local','moddesc=Restore weapon fire audio from LE3. Install after your weapon packs and match the duplicate setting in Cerberus Weapons.','sortalternates=false','[CUSTOMDLC]',"sourcedirs=$dlc","destdirs=$dlc",'outdatedcustomdlc=DLC_MOD_WAR2_MWP;DLC_MOD_WAR2_CERW',('altdlc=(' + ($alts -join ',') + ')'),'[BASEGAME]','moddir=.','mergemods=CoreAudio.m3m;VanillaFireRouting.m3m') | Set-Content -LiteralPath $stagedDescriptor -Encoding utf8
}
$manifest | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $build 'profiles.json')
$probe = Join-Path $project 'tools/MergeProbe/bin/Debug/net8.0/MergeProbe.dll'
if (!$SkipManagerChecks) {
dotnet $probe profiles (Join-Path $stage 'moddesc.ini') (Join-Path $build 'fixtures') (Join-Path $build 'profiles.json')
if ($LASTEXITCODE) { throw 'Native installer profile verification failed' }
}
$archive = Join-Path $build "Weapon Audio Restoration LE2 $version$variant.7z"
$files = [Collections.Generic.Dictionary[string,string]]::new()
foreach ($item in @(Get-Item $stage) + @(Get-ChildItem -LiteralPath $stage -Recurse)) {
    $entry = [IO.Path]::GetRelativePath($build,$item.FullName)
    if ($item.PSIsContainer) { $files.Add($entry,[System.Management.Automation.Language.NullString]::Value) }
    else { $files.Add($entry,$item.FullName) }
}
$compress = [SevenZip.SevenZipCompressor]::new()
$compress.ArchiveFormat = 'SevenZip'
$compress.CompressionLevel = 'None'
$compress.CompressionMethod = 'Copy'
$compress.CustomParameters.Add('s','off')
$compress.CompressFileDictionary($files,$archive,'',$null)
$extractor = [SevenZip.SevenZipExtractor]::new($archive)
try {
    if ($extractor.ArchiveFileData.Count -ne $files.Count) { throw 'Archive inventory mismatch' }
    foreach ($entry in $extractor.ArchiveFileData) {
        if ($entry.IsDirectory) { continue }
        $stream = [IO.MemoryStream]::new()
        try {
            $extractor.ExtractFile($entry.Index,$stream)
            $stream.Position = 0
            if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash -LiteralPath $files[$entry.FileName]).Hash) { throw "Archive mismatch: $($entry.FileName)" }
        } finally { $stream.Dispose() }
    }
} finally { $extractor.Dispose() }
if (!$SkipManagerChecks) {
$result = dotnet $probe archive $archive
if ($LASTEXITCODE -or @($result | Select-String '^ARCHIVE_DESCRIPTOR_ACCEPTED ').Count -ne 1) { throw "Archive rejected: $result" }
}
$release = Join-Path $project 'Private build'
$baselineManifest = Join-Path $rebuild 'manifest-0.2.json'
$publicManifest = Join-Path $release "Weapon Audio Restoration LE2 $version$variant manifest.json"
if (!(Test-Path -LiteralPath $baselineManifest)) { Copy-Item -LiteralPath $publicManifest -Destination $baselineManifest }
$report = Get-Content -LiteralPath $baselineManifest -Raw | ConvertFrom-Json -AsHashtable
$report.build = $version
$report.archive = [IO.Path]::GetFileName($archive)
$report.sha256 = (Get-FileHash -LiteralPath $archive).Hash.ToLowerInvariant()
$report.testedManager = if ($SkipManagerChecks) { 'Archive contents checked offline; manager tests skipped.' } else { 'Native profile and archive checks passed.' }
$report.nativeBankSHA256 = (Get-FileHash -LiteralPath (Join-Path $audioBuild 'Standard-WAR.bnk')).Hash.ToLowerInvariant()
$renders = Get-Content -Raw (Join-Path $audioBuild ('verified-' + $report.nativeBankSHA256.Substring(0,12) + '/results.json')) | ConvertFrom-Json
if (!$renders.Count -or @($renders | Where-Object { !$_.ok }).Count) { throw 'Final bank lacks passing offline renders' }
$report.offlineRenders = $renders.Count
$report.profiles = $manifest
$originalRoles = @{}
foreach ($role in $report.roles) { $originalRoles[$role.class] = $role }
$extraClasses = @{
    'SFXGameContentDLC_Tajfun19.Default__SFXHeavyWeapon_GethPrimeCannon' = 'Default__SFXHeavyWeapon_GethPrimeCannon'
    'SFXGameContentDLC_Tajfun12.Default__SFXWeapon_ClcSMG' = 'Default__SFXWeapon_ClcSMG'
}
if ($N8) {
    $n8BankHash = (Get-FileHash -LiteralPath (Join-Path $n8Build 'Standard-WAR.bnk')).Hash.ToLowerInvariant()
    $n8Results = Join-Path $n8Build ('verified-' + $n8BankHash.Substring(0,12) + '/results.json')
    $n8Renders = Get-Content -Raw -LiteralPath $n8Results | ConvertFrom-Json
    if (!$n8Renders.Count -or @($n8Renders | Where-Object { !$_.ok }).Count) { throw 'N8 bank lacks passing offline renders' }
    $report.n8Compatibility = [ordered]@{
        trigger='DLC_MOD_N8_Weapons_Remix'
        bankSha256=$n8BankHash
        offlineRenders=$n8Renders.Count
        cadenceMediaCodec='Original LE3 Wwise Vorbis'
        hornetPlayerPlayback='One firing event per actual shot'
        playerCadence=@($n8Routes | Where-Object cls -in 'Default__SFXWeapon_AutoPistol','Default__SFXWeapon_SMG','Default__SFXWeapon_Hornet')
        hornetPackageSha256=(Get-FileHash -LiteralPath $hornetOverride).Hash.ToLowerInvariant()
    }
}
foreach ($className in $extraClasses.Keys) {
    $route = $routeRows | Where-Object { $_.cls -eq $extraClasses[$className] }
    if (!$route) { throw "Missing source trace for $className" }
    $events = [ordered]@{}
    foreach ($property in 'FireSound','PlayerFireSound') {
        $event = $route.routes[$property]
        $events[$property] = [ordered]@{
            targetName=$event.name; targetID=$event.id; sourceID=$event.source_event
            sourceBank=[IO.Path]::GetFileName($event.source_bank)
            sourceBankSHA256=(Get-FileHash -LiteralPath $event.source_bank).Hash.ToLowerInvariant()
            audibleOfflineBranches=@($renders | Where-Object event -eq $event.id).Count
        }
    }
    $originalRoles[$className] = @{le3SourcePackage=$route.source;events=$events}
}
$hurricane = $routeRows | Where-Object cls -eq 'Default__SFXWeapon_Hurricane'
$report.hurricaneDirectAttacks = $hurricane.routes
$report.hurricaneCadence = 'Allow each firing event while retaining original suppression for other effects and AI noise.'
$typhoonClass = 'SFXGameContentDLC_Tajfun20.Default__SFXHeavyWeapon_Typhoon'
$originalRoles[$typhoonClass].events.FireSound = [ordered]@{
    targetName='Wwise_Weapon_DLC_TyphoonNew.Play_weapon_fire_TyphoonTajfun_nonplayer'
    targetID=123737254
    source='Modern Weapon Pack 3.0.1'
}
$report.roles = @(foreach ($row in $rows) {
    foreach ($className in $row.classes) {
        $role = $originalRoles[$className]
        if (!$role) { throw "Missing provenance for $className" }
        [ordered]@{
            module=$row.module; class=$className; targetPackage=$row.file
            inputPackageSHA256=$row.inputHash; outputPackageSHA256=$row.outputHash
            le3SourcePackage=$role.le3SourcePackage; events=$role.events
        }
    }
})
$report.modulePackageCounts = [ordered]@{}
foreach ($module in $rows | Group-Object module) { $report.modulePackageCounts[$module.Name] = $module.Count }
$report.portedSoundGainDB = -3
$report.preserved.MWP = 'Buck, Heavy Collector Rifle and Collector Cannon retain Modern Weapon Pack audio. The Halberd retains the verified Andromeda-derived Modern Weapon Pack events.'
$collectorTrace = Get-Content -Raw (Join-Path $project 'work/collector-smg/manifest.json') | ConvertFrom-Json -AsHashtable
$report.collectorSmgSource = [ordered]@{
    mod='Legendary Edition Multiplayer 1.0.36'
    package=[IO.Path]::GetFileName($collectorTrace.sources.lmp.package)
    packageSHA256=$collectorTrace.sources.lmp.packageSha256
    bank=$collectorTrace.sources.lmp.bank
    bankSHA256=$collectorTrace.sources.lmp.bankSha256
}
$halberd = Get-Content -Raw (Join-Path $project 'work/andromeda-halberd/extraction-manifest.json') | ConvertFrom-Json -AsHashtable
$report.halberdValidation = [ordered]@{
    weaponClass='SFXGameContentDLC_Tajfun8.SFXWeapon_Andromeda'
    result=$halberd.result
    targetBankSha256=$halberd.targetBankSha256
    events=$halberd.events
}
$report.preserved.Core = 'Arc Projector, Avalanche and Blackstorm are retained as ME2-exclusive playable weapons. The Geth Plasma Shotgun pre-shot charge is stock. Unmapped handling, reload, impact and special mission sounds retain their existing routing.'
$report.vanillaFallbackRoutes = Get-Content -Raw (Join-Path $fallback 'rules.json') | ConvertFrom-Json -AsHashtable
$report | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $publicManifest
Copy-Item -LiteralPath $archive -Destination $release -Force
Write-Output "VERIFIED $archive"
