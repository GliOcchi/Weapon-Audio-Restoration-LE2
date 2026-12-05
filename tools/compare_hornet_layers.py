"""Decode original Hornet bank and both LE2 mod banks for source-layer screening."""
from pathlib import Path
import hashlib
import json
import subprocess
from compare_harrier_waveforms import load, compare

ROOT = Path(__file__).resolve().parents[1]
LE1 = ROOT.parent / 'LE1 Weapon Audio Restoration' / 'work'
AUDIT = LE1 / 'le2-comparison-20261120'
DECODER = LE1 / 'tools/vgmstream-r2168/vgmstream-cli.exe'
OUT = ROOT / 'work/hornet-layer-comparison'
OUT.mkdir(parents=True, exist_ok=True)

def decode(path, output):
    result = subprocess.run([str(DECODER), '-o', str(output), str(path)], capture_output=True)
    if result.returncode:
        raise RuntimeError(f'Failed to decode {path}: {result.stderr.decode(errors="replace")}')
    return load(output)

source_dir = AUDIT / 'le3-hornet'
source_banks = json.loads((source_dir / 'banks.json').read_text(encoding='utf8'))
source_bank = next(b for b in source_banks if b['path'].startswith('Wwise_Weapons_P_Hornet.'))
originals = {}
for media in source_bank['media']:
    path = source_dir / f"{media['id']}.wem"
    if hashlib.sha256(path.read_bytes()).hexdigest().upper() != media['sha256']:
        raise RuntimeError(f"Overwritten source ID {media['id']}")
    originals[media['id']] = decode(path, OUT / f"le3-{media['id']}.wav")

folder = AUDIT / 'all-banks/SFXWeapon_Hornet'
banks = json.loads((folder / 'banks.json').read_text(encoding='utf8'))
bank = next(b for b in banks if 'HornetNew' in b['path'])
candidates = []
for media in bank['media']:
    path = folder / f"{media['id']}.wem"
    if hashlib.sha256(path.read_bytes()).hexdigest().upper() != media['sha256']:
        raise RuntimeError(f"Overwritten candidate ID {media['id']}")
    candidates.append(('MWP', media['id'], path))
candidates.append(('CERW', 887099290, ROOT / 'work/cerw-streams/SFXWeapon_SMG_Cerberus_Hornet/887099290.wem'))
rows = []
for mod, candidate_id, path in candidates:
    sample = decode(path, OUT / f'{mod}-{candidate_id}.wav')
    for source_id, source in originals.items():
        score, lag = compare(sample, source)
        rows.append({'implementation': mod, 'media_id': candidate_id, 'le3_media_id': source_id,
                     'correlation': score, 'lag_ms': lag * 1000 / 22050})
rows.sort(key=lambda item: item['correlation'], reverse=True)
(OUT / 'correlations.json').write_text(json.dumps(rows, indent=2), encoding='utf8')
for row in rows[:12]:
    print(row)
