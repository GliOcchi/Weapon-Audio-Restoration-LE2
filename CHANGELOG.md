# Changelog

## Unreleased

- Added subtle Wwise pitch and level variation to six fixed firing attacks in the standard and N8 banks while retaining the original randomized layers and sample choices.

## 1.2.1 — 2026-12-03

- Fixed an installer issue that left localized LE2 startup packages without the firing sound bank. Both the standard and N8 profiles now apply their bank to installed startup languages.

## Uninstaller preparation tool 1.0.1 — 2026-12-03

- Available as a separate optional download.
- Restore the original weapon bank for each startup language found in the clean LE2 backup.

## Uninstaller preparation tool 1.0.0 - 2026-12-02

- Added a public preparation tool that generates a local ME3Tweaks Uninstall mod from the player's clean LE2 backup. The download contains no extracted audio.
- The local Uninstall mod restores the original weapon audio function and bank and removes only the WAR DLC folders.

## Uninstaller 1.0.0 (private) - 2026-12-02

- Added a separate ME3Tweaks Uninstall entry alongside WAR 1.2. It removes the WAR DLC folders and restores the original weapon audio function and standard Wwise bank.
- Preserves other package exports, including the N8 edits exercised in the offline test.

## [2026-11-29] — Workspace organization

Retired superseded/incomplete GUID packaging runs. Retained the four latest complete profile builds (1.2, R6, R5, R4), including user-verified Hurricane R5; kept source audio, rebuild recipes, current distribution and the separate N8 compatibility addon. Old JSON/log/config provenance was moved to the workspace Retained Evidence tree rather than discarded. Older main release archives were pruned. No audio/source behavior or live installation changed.


## 1.2 - 2026-11-26

- Added automatic N8 Weapons Remix compatibility to the installer.
- Matched the Shuriken, Tempest and Modern Weapon Pack Hornet player firing audio to N8 cadence using original LE3 attacks and room tails.
- Restored the N7 Hurricane's original LE3 firing attacks and matched them to individual shots in Modern Weapon Pack profiles.
- Restored the Modern Weapon Pack Typhoon NPC firing event and retained the LE3 player route.

## 1.0.1 - 2026-11-24

- Adapted the Shuriken player event to LE2's firing cadence and removed the delayed repeat from the LE3 burst event.

## 1.0 - 2026-11-23

- Ported the Collector SMG's dedicated player and NPC firing events from Legendary Edition Multiplayer to all four profiles that include Modern Weapon Pack.
- Packaged the six installation profiles in one release archive.
- Moved Vanilla Only to the top of the expanded profile list, preselected the matching installed weapon pack profile, and shortened the duplicate-option requirements.
- Verified Andromeda firing layers in the Modern Weapon Pack L-89 Halberd and retained its existing Shepard and NPC events.
- Carried forward the 0.4.1 audio and routing, including the LE3 Geth Prime Cannon and the vanilla mission-package fallback.

## 0.4.1 - 2026-11-23

- Ported the LE3 Geth Prime firing event to the Modern Weapon Pack Geth Prime Cannon.
- Updated the coverage report to count the active Incisor fallback and mark the three ME2-exclusive weapons as intentionally preserved.

## 0.4.0 - 2026-11-23

- Match stock firing events on vanilla weapon classes baked into mission packages and route them through the LE3 firing audio when WAR is active.
- Add the registered CER_02 Incisor class. Scope the Avenger fallback by class to protect weapons that share its original events.

## 2026-11-22 - 0.3.6 installer selection

Corrected the installer selection for the Cerberus Remove Modern Weapon Pack configuration. Retained the 0.3.5 audio.

## 2026-11-22 - 0.3.5

Fixed forward and shared Wwise actions in the Avenger compatibility events. Reduced the size of the shared weapons bank by reusing identical imported media.

## 2026-11-22 - Avenger legacy event routing (0.3.4)

Build 0.3.4 routes the two original Avenger firing events to the corresponding ported player and NPC action lists. The installed 0.3.3 bank matched the intended bank. A scan of all 4,672 installed PCCs found 346 containing the Avenger default; two inspected mission packages still posted the original pair. All six tested legacy branches rendered PCM identical to the corresponding WAR branch. Only those two HIRC payloads changed. Any weapon explicitly posting those shared standard events gets the same firing audio. No manager or in-game test of 0.3.4 was run.

## 2026-11-22 - 0.3.3

Build 0.3.3 allows Vanilla only with both packs while retaining the matching Cerberus profile. Reduced the authored gain of every imported sound by 3 dB. Updated all matching vanilla class copies in the packaged files, including MWP files that carry the Avenger. Verified 91 class definitions across 43 reopened packages (17 Core, 22 MWP, 4 CERW); all ten indexed Avenger copies have the same player/NPC routing. All 258 firing renders produced signal; the renderer compensated with exactly 3 dB more auto gain in every case. The new installer and game playback were not runtime-tested.

## 0.3.2 - 2026-11-22

Corrected Wwise bank header padding, media index order and source object order following a report of silent weapon fire in 0.3. The 956 embedded media payloads and weapon mappings are byte-identical to the previous build.

## 0.3.1 - 2026-11-21

With both packs installed, WAR uses the Cerberus Weapons option key recorded by Mod Manager (1 = keep all, 2 = keep Cerberus, 3 = keep Modern). Only the matching combined profile is eligible. Verified against the source descriptor and installed metadata; the new selection was not tested in Mod Manager.

## 0.3 — Private installer update, 2026-11-21

- Unified the three WAR entries into one mod with a single weapon audio profile dropdown.
- Added installed-DLC detection for vanilla, either weapon pack and all three combined configurations. The Do Nothing profile includes both packs' Harrier and Hornet overrides.
- Consolidated the optional weapon files in the Core DLC and marked the two former WAR expansion folders as obsolete for reinstallation.

## 0.2 — Private rebuild, 2026-11-21

- Ported native LE3 firing events for 46 LE2 weapon definitions, with three modules, player/NPC routes and weapon-local Geth SMG loop handling. Added original WEM provenance, archive import checks and offline event verification.

## Early research and prototypes

- Built a private Avenger-only LE2 MergeMod test fixture with separate player and NPC LE3-derived banks. Verified native merge application in local copies and packaged an experimental test archive; game playback, installation and conflict behavior remain unverified.

- Discovery initiated. No gameplay or audio modifications implemented.

- Added research scripts and preliminary LE3 source comparisons for selected MWP sounds and extracted Cerberus stream inventories. No installable audio changes.
- Traced and screened Hornet sources in both mods and vanilla LE2 assault-rifle routing. Audio changes remain unimplemented.
- Added verified vanilla base-game class names, player/NPC event references, and six DLC names to the research inventory.
- Prepared seven level-matched offline listening previews for Avenger, Harrier and Hornet, without installing or changing weapon audio.
- Created an isolated Avenger player/NPC routing fixture for investigation after user listening preference. The fixture is not packaged or validated in game.
- Built an experimental private Avenger fixture using the observed LE2 weapon bus for player and NPC sounds. No installable release or in-game validation.
- Created and checked a minimal four-export Avenger audio asset package and tested a MergeMod approach in a private fixture. The manager rejected the target package; no release or installation was produced.

- Repackaged the private Avenger prototype with uncompressed M3M storage to fix archive import. Audio and merge contents match the previously tested payload.
