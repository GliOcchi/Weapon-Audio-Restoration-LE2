"""Build a class-scoped fallback for original LE2 fire events in map copies."""
from collections import defaultdict
from pathlib import Path
import json
import re

from trace_rebuild import ROOT, WORK


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


output = WORK / 'vanilla-fallbacks'
output.mkdir(exist_ok=True)
ports = {row['cls']: row['routes'] for row in read(WORK / 'routes.json')}
core = {
    (row['file'].lower(), cls): ports[cls.rsplit('.', 1)[1]]
    for row in read(WORK / 'package-validation.json') if row['module'] == 'Core'
    for cls in row['classes']
}
rules = defaultdict(dict)
for package in read(WORK / 'inventory.json'):
    if package['game'] != 'ME2':
        continue
    path = package['file'].lower()
    for default in package['classes']:
        cls = default['name']
        matches = [row for (relative, name), row in core.items()
                   if cls == name and path.endswith('\\' + relative)]
        for events in matches:
            for prop, replacement in events.items():
                old = (default['routes'] | default['audio']).get(prop)
                if not old:
                    raise ValueError(f'Missing stock event for {cls}: {prop}')
                key = (cls.replace('.Default__', '.'), old, prop)
                driver = dict(property=prop, event=replacement['name'], id=replacement['id'])
                event = rules[key[0]].setdefault(key[1], {})
                if prop in event and event[prop] != driver:
                    raise ValueError(f'Ambiguous stock route {key}')
                event[prop] = driver

# CER_02 is the loadout's registered Incisor. Its inspected defaults use
# the same pair of events as PRE_Incisor in a different startup package.
incisor = 'SFXGameContentDLC_PRE_Incisor.SFXWeapon_IncisorSniperRifle'
assert set(rules[incisor]) == {
    'Wwise_Weapon_incisor.Play_weapon_fire_incisor',
    'Wwise_Weapon_incisor.Play_weapon_fire_incisor_player',
}
rules['SFXGameContentDLC_CER_02.SFXWeapon_IncisorSniperRifle_CER_02'] = dict(rules[incisor])
assert set(cls.replace('.', '.Default__', 1) for cls in rules) == {
    cls for _, cls in core
} | {'SFXGameContentDLC_CER_02.Default__SFXWeapon_IncisorSniperRifle_CER_02'}

groups = defaultdict(list)
for cls, events in sorted(rules.items()):
    owner, class_name = cls.split('.')
    lines = [f"            if (Class.Outer.Name == '{owner}')", '            {']
    for event, roles in sorted(events.items()):
        bank, name = event.split('.')
        for prop, route in sorted(roles.items()):
            condition = f"Sound.Outer.Name == '{bank}' && Sound.Name == '{name}'"
            if len(roles) > 1:
                if set(roles) not in ({'PowerUpSound', 'NPCPowerUpSound'}, {'PowerDownSound', 'NPCPowerDownSound'}):
                    raise ValueError(f'Unresolved shared event {cls}: {event} {list(roles)}')
                is_player = '(Instigator != None && Instigator.IsHumanControlled())'
                condition += ' && ' + ('!' if prop.startswith('NPC') else '') + is_player
            lines.extend([
                f"                if ({condition})",
                '                {',
                f'                    ReplacementPath = "WAR2_VanillaEvents.{route["event"]}";',
                '                }',
            ])
    groups[class_name].extend(lines + ['            }'])

original = (ROOT / 'work/vanilla-script-audit/SFXWeapon.uc').read_text()
body = re.search(r'^public simulated function WeaponPlayWwiseEvent\(.*?^}', original, re.M | re.S)[0]
anchor = '    if (!IsZero(SoundLoc))'
assert body.count(anchor) == 1
code = [
    '    // Class and original event must both match, so mod weapons sharing stock audio keep it.',
    '    if (Class.Outer != None && Sound.Outer != None)',
    '    {',
    '        switch (Class.Name)',
    '        {',
]
for name, lines in groups.items():
    code.extend([f"        case '{name}':", *lines, '            break;'])
code.extend([
    '        }',
    '    }',
    '    if (ReplacementPath != "")',
    '    {',
    "        Replacement = WwiseEvent(DynamicLoadObject(ReplacementPath, Class'WwiseEvent', TRUE));",
    '        if (Replacement != None)',
    '        {',
    '            Sound = Replacement;',
    '        }',
    '    }',
])
body = body.replace('    if (Sound == None', '    local string ReplacementPath;\n    local WwiseEvent Replacement;\n\n    if (Sound == None', 1)
body = body.replace(anchor, '\n'.join(code) + '\n' + anchor)
(output / 'WeaponPlayWwiseEvent.uc').write_text(body + '\n')
(output / 'rules.json').write_text(json.dumps(rules, indent=2))
print(f'{len(rules)} classes, {sum(map(len, rules.values()))} stock routes')
