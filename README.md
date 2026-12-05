# Weapon Audio Restoration for LE2

Import `Private build/Weapon Audio Restoration LE2 1.0.1.7z` into ME3Tweaks Mod Manager after installing your weapon packs. The archive adds a single Weapon Audio Restoration entry. Select a profile in the Weapon audio profile dropdown. Vanilla Only is always available and appears first when expanding another selected profile. With one pack, its individual profile is preselected. With both Modern Weapon Pack 3.0.1 and Cerberus Weapons 1.2.1 installed, the detected Cerberus setting preselects its matching combined profile:

- **Remove Cerberus Weapons duplicates** uses the Modern Harrier and Hornet.
- **Remove Modern Weapon Pack duplicates** uses the Cerberus Harrier and Hornet.
- **Do Nothing (keep duplicates)** covers all four weapon definitions.

WAR uses one DLC at priority 29170. The adjacent JSON manifest lists the weapon packages and the original event paths covered by the map-copy fallback. Other mods editing the same weapon files, the standard weapon bank in Startup_INT.pcc, or SFXWeapon.WeaponPlayWwiseEvent in SFXGame.pcc may need compatibility work. The two old WAR add-on DLCs are listed as obsolete.

For complete removal, remove the WAR Core DLC and revert the Startup_INT.pcc and SFXGame.pcc WAR merges with backups from before installing WAR, or restore a clean target and reapply the desired mods. The firing fallback is designed to use stock audio when the WAR DLC is inactive. Gameplay verification of this behavior is pending.

The manifest records original event IDs, media provenance and per-weapon coverage. Core includes 26 weapon classes, MWP 16 and Cerberus Weapons 4. The offline tests establish signal in the generated event recipes. Wwise game parameters, levels, environmental switches, positional sound, automatic timing and gameplay require a running LE2 test. Some LE3 bus overrides use the existing LE2 weapon bus. The source WEM payloads were copied without transcoding. Scope and remaining weapons are listed in the manifest.


## Copyright

Copyright © 2026 GliOcchi. All rights reserved.

Except as permitted by applicable law or GitHub's Terms of Service, obtain
prior written permission from GliOcchi before publishing or redistributing
this project's original source code, modified forks, rebuilds, or binaries.

Third-party components remain subject to their respective licenses.
