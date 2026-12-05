"""Cross-check the installed loadout registrations with the selected WAR payload."""
from pathlib import Path
import json
import re
import struct
import sys

project = Path(__file__).resolve().parents[1]
game = Path(sys.argv[1]) / 'BioGame'
manifest = json.loads((project/'Private build/Weapon Audio Restoration LE2 manifest.json').read_text(encoding='utf-8-sig'))
profile = sys.argv[2]

def coalesced_entries(file):
    data = file.read_bytes()
    pos = 0
    def integer():
        nonlocal pos
        value, = struct.unpack_from('<i', data, pos)
        pos += 4
        return value
    def string():
        nonlocal pos
        length = integer()
        size = abs(length) * (2 if length < 0 else 1)
        end = pos + size
        assert end <= len(data)
        text = data[pos:end].decode('utf-16-le' if length < 0 else 'latin1').rstrip('\0')
        pos = end
        return text
    for _ in range(integer()):
        filename = string()
        for _ in range(integer()):
            section = string()
            for _ in range(integer()):
                yield filename, section, string(), string()
    assert pos == len(data)

def ini_entries(file):
    raw = file.read_bytes()
    text = raw.decode('utf-16' if raw.startswith((b'\xff\xfe', b'\xfe\xff')) else 'utf-8-sig', errors='replace')
    section = ''
    for line in text.splitlines():
        line = line.strip()
        if line.startswith('['):
            section = line.strip('[]')
        elif '=' in line and not line.startswith(';'):
            key, value = line.split('=', 1)
            yield str(file.relative_to(game)), section, key.strip(), value.strip()

classes = {}
categories = {'assaultrifles','shotguns','sniperrifles','autopistols','heavypistols','heavyweapons'}
def register(entries):
    for origin, section, key, value in entries:
        if section.lower() != 'sfxgame.sfxplayersquadloadoutdata' or key.lstrip('+').lower() not in categories:
            continue
        match = re.search(r'\bClassName\s*=\s*"([^"]+)"', value, re.I)
        if match and not match[1].lower().startswith('sfxgame.'):
            classes.setdefault(match[1], []).append((origin,value))

register(coalesced_entries(game/'CookedPCConsole/Coalesced_INT.bin'))
for file in sorted((game/'DLC').glob('DLC_*/CookedPCConsole/BIOGame.ini')):
    register(ini_entries(file))

roles = {}
for role in manifest['roles']:
    cls = role['class'].replace('.Default__','.')
    roles.setdefault(cls,set()).add(Path(role['targetPackage']).name)
selected = set(manifest['profiles'][profile])
fallbacks = set(manifest.get('vanillaFallbackRoutes', {}))
me2_exclusives = {
    'SFXGameContentDLC_CER_Arc.SFXHeavyWeapon_ArcProjector',
    'SFXGameContent_Inventory.SFXHeavyWeapon_FreezeGun',
    'SFXGameContentDLC_PRE_Terminus.SFXHeavyWeapon_Blackstorm',
}
rows = []
for cls, entries in sorted(classes.items()):
    files = roles.get(cls,set())
    if selected & files:
        status = 'Direct WAR route in profile'
    elif cls in fallbacks:
        status = 'WAR firing fallback'
    elif files:
        status = 'Excluded by profile'
    elif cls == manifest.get('halberdValidation', {}).get('weaponClass'):
        status = 'Verified Andromeda firing audio retained'
    elif cls in me2_exclusives:
        status = 'Stock audio retained for ME2 exclusive'
    else:
        status = 'No verified replacement in WAR'
    rows.append(dict(weaponClass=cls, status=status, packedFiles=sorted(selected & files),
                     registrations=[dict(source=o, value=v) for o,v in entries]))
out = project/'work/rebuild/loadout-coverage.json'
out.write_text(json.dumps(dict(profile=profile, classes=rows),indent=2))
covered = {'Direct WAR route in profile', 'WAR firing fallback'}
for row in rows:
    if row['status'] not in covered:
        print(row['status'],row['weaponClass'])
print(f'{len(rows)} unique registered classes; {sum(r["status"] in covered for r in rows)} have a WAR route in this profile')
