"""Screen Cerberus weapon fire streams against traced LE3 source layers."""
from pathlib import Path
import json
import subprocess
from compare_harrier_waveforms import load, compare

PROJECT = Path(__file__).resolve().parents[1]
LE1 = PROJECT.parent / 'LE1 Weapon Audio Restoration' / 'work'
SOURCE = LE1 / 'audio-fidelity-20261118/media'
DECODER = LE1 / 'tools/vgmstream-r2168/vgmstream-cli.exe'
INPUT = PROJECT / 'work/cerw-streams'
OUTPUT = PROJECT / 'work/cerw-layer-comparison'
OUTPUT.mkdir(parents=True, exist_ok=True)
WEAPONS = {
    'Harrier': ('SFXWeapon_AssaultRifle_Cerberus_Harrier', 870164638, 'wpn_aslo_mdl'),
    'Talon': ('SFXWeapon_Pistol_Cerberus_Talon', 874482538, 'wpn_pstj_mdl'),
    'Raptor': ('SFXWeapon_SniperRifle_Cerberus_Raptor', 396306334, 'wpn_snpf_mdl'),
}
rows = []
for weapon, (folder, media_id, source_id) in WEAPONS.items():
    wav = OUTPUT / f'{weapon}-{media_id}.wav'
    result = subprocess.run([str(DECODER), '-o', str(wav), str(INPUT / folder / f'{media_id}.wem')], capture_output=True)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors='replace'))
    candidate = load(wav)
    for source in SOURCE.glob(source_id + '-*-source-pitched.wav'):
        value, lag = compare(candidate, load(source))
        rows.append({'weapon': weapon, 'media_id': media_id, 'le3_source': source.name,
                     'correlation': value, 'lag_ms': lag * 1000 / 22050})
rows.sort(key=lambda item: item['correlation'], reverse=True)
(OUTPUT / 'correlations.json').write_text(json.dumps(rows, indent=2), encoding='utf8')
for weapon in WEAPONS:
    print(weapon, next((row for row in rows if row['weapon'] == weapon), 'no source'))
