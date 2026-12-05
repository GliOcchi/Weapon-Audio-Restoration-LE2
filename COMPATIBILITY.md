# Compatibility

## 2026-11-22 - 0.3.6 installer selection

The combined profiles are calibrated for Cerberus Weapons 1.2.1 and Modern Weapon Pack 3.0.1. WAR checks the installed duplicate configuration together with the recorded Cerberus option. Edited or future source configurations may require a rule update.

## 2026-11-22 - 0.3.3

Build 0.3.3 allows Vanilla only with both packs while retaining the matching Cerberus profile. Reduced the authored gain of every imported sound by 3 dB. Updated all matching vanilla class copies in the packaged files, including MWP files that carry the Avenger. Verified 91 class definitions across 43 reopened packages (17 Core, 22 MWP, 4 CERW); all ten indexed Avenger copies have the same player/NPC routing. All 258 firing renders produced signal; the renderer compensated with exactly 3 dB more auto gain in every case. The new installer and game playback were not runtime-tested.

## Current installer (0.3.1)

With both packs installed, WAR uses the Cerberus Weapons option key recorded by Mod Manager (1 = keep all, 2 = keep Cerberus, 3 = keep Modern). Only the matching combined profile is eligible. Verified against the source descriptor and installed metadata; the new selection was not tested in Mod Manager.

## Current installer (0.3)

Install WAR after the source weapon packs. Without either pack only Vanilla is available. With one installed, Vanilla and the corresponding expansion profile are available. With both installed, choose the entry matching the duplicate option selected in Cerberus Weapons. Remove Cerberus Weapons uses Modern's Harrier and Hornet, Remove Modern Weapon Pack uses Cerberus's versions, and Do Nothing handles all four definitions. All three include the other supported weapons from both packs. The installer detects pack presence; the user chooses duplicate policy to match the source mod. WAR does not edit unlocks.

## Earlier investigations

MWP 3.0.1 and Cerberus Weapons 1.2.1 were inspected in the Mod Manager library. Neither was found installed as a DLC in the current LE2 target.

Cerberus Weapons offers three choices. Remove Cerberus Weapons assigns its Harrier and Hornet a hidden unlock flag while MWP entries remain accessible. Remove Modern Weapon Pack assigns the MWP counterparts the hidden flag while Cerberus entries remain accessible. Talon and Raptor remain listed in both INI variants. The user prefers MWP priority. These are static observations, not gameplay verification.

Vanilla, single-mod installations, both priorities, interactions with other mods, installation and uninstallation remain untested. No compatibility module exists yet.

## Avenger integration investigation

Native MergeMod validation rejects SFXWeapon_AssaultRifles.pcc because it is outside the supported LE2 startup/global file list. A direct PCC fixture is available for research but could overwrite other mods editing the package; no distribution or installation approach is certified. The experimental LE3 bank remapping uses the LE2 native weapon bus and combines distinct original buses, so source-equivalent mixing remains unverified.

## Experimental SFXGame merge

A private Avenger-only prototype applies against SFXGame.pcc, a supported MergeMod target. It changes the shared SFXWeapon.PlayOwnedFireEffects function and may overwrite or conflict with other modifications to that same function. No compatibility with arbitrary combat or audio mods is established. The targeted class check is intended to limit new audio routing to the vanilla Avenger, but the runtime behavior has not been confirmed. MWP/Cerberus combinations and both priority options remain untested. The prototype does not provide their audio modules. The Mod Manager merge was validated in local fixtures, not installed in the game.

Build 0.2 uses separate Core, MWP and CERW add-on DLCs. The optional descriptors require Core and their respective source DLC. Each overrides matched PCCs from the recorded local versions. Inspect the manifest when other mods replace the same files. The Core merge targets only the existing standard WwiseBank in Startup_INT.pcc. The initial Avenger fixture must be removed from a target that previously installed it. Neither mod priority was tested in-game.
