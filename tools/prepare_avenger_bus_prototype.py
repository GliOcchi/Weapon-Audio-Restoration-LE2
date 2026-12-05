"""Prepare experimental Avenger banks routed to LE2's existing weapon bus."""
from pathlib import Path
import hashlib
import json
import struct
import xml.etree.ElementTree as ET

PROJECT = Path(__file__).resolve().parents[1]
LE1 = PROJECT.parent / 'LE1 Weapon Audio Restoration' / 'work'
AUDIT = LE1 / 'le2-comparison-20261120'
OUTPUT = PROJECT / 'work/avenger-prototype/remapped-banks'
OUTPUT.mkdir(parents=True, exist_ok=True)
NATIVE_WEAPON_BUS = 3043617976
INIT = json.loads((AUDIT/'le2-init/banks.json').read_text(encoding='utf8'))[0]
NATIVE_BUSES = {int(o['ID']) for o in INIT['hirc'] if o['Type'] in ('AudioBus', 'MotionBus')}
if NATIVE_WEAPON_BUS not in NATIVE_BUSES:
    raise RuntimeError('Expected LE2 weapon bus is missing')
SOURCES = [
    ('player', LE1/'audio/Avenger/Wwise_Weapons_P_Avenger.Wwise_Weapons_P_Avenger.bnk', AUDIT/'avenger-le3-with-le2-init/parsed.xml'),
    ('npc', AUDIT/'le3-avenger-np/Wwise_Weapons_NP_Avenger.Wwise_Weapons_NP_Avenger.bnk', AUDIT/'avenger-np-with-le2-init/parsed.xml'),
]
report=[]
for role, source, xmlpath in SOURCES:
    text=xmlpath.read_text(encoding='utf8')
    root=ET.fromstring(text[text.rfind('<root filename='):])
    original=source.read_bytes()
    modified=bytearray(original)
    changes=[]
    for field in root.iter('field'):
        if field.get('name') != 'OverrideBusId':
            continue
        ident=int(field.get('value'))
        if not ident or ident in NATIVE_BUSES:
            continue
        offset=int(field.get('offset'))
        if struct.unpack_from('<I',modified,offset)[0] != ident:
            raise RuntimeError(f'Wrong source or offset at {role} {offset}')
        struct.pack_into('<I',modified,offset,NATIVE_WEAPON_BUS)
        changes.append({'offset':offset,'source_bus':ident,'target_bus':NATIVE_WEAPON_BUS})
    expected=set(i for item in changes for i in range(item['offset'],item['offset']+4))
    changed={i for i,(a,b) in enumerate(zip(original,modified)) if a!=b}
    if not changes or len(original)!=len(modified) or not changed.issubset(expected):
        raise RuntimeError('Unexpected binary difference')
    target=OUTPUT/(role+'.bnk')
    if target.exists() and target.read_bytes()!=modified:
        raise RuntimeError(f'Refusing to overwrite different output {target}')
    target.write_bytes(modified)
    report.append({'role':role,'source':str(source),'source_sha256':hashlib.sha256(original).hexdigest(),
                   'target_sha256':hashlib.sha256(modified).hexdigest(),'changes':changes})
(OUTPUT/'changes.json').write_text(json.dumps(report,indent=2),encoding='utf8')
for row in report:
    print(row['role'],len(row['changes']),'rerouted bus fields')
