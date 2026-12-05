"""Compare LE2 standard assault-fire media to traced LE3 Avenger layers."""
from pathlib import Path
import hashlib
import json
import subprocess
from compare_harrier_waveforms import load, compare

PROJECT = Path(__file__).resolve().parents[1]
LE1 = PROJECT.parent / 'LE1 Weapon Audio Restoration' / 'work'
BANKS = LE1 / 'le2-comparison-20261120/vanilla-standard'
SOURCES = LE1 / 'audio-fidelity-20261118/media'
DECODER = LE1 / 'tools/vgmstream-r2168/vgmstream-cli.exe'
OUT = PROJECT / 'work/vanilla-avenger-comparison'
OUT.mkdir(parents=True, exist_ok=True)
IDS = [245174028, 377168792, 508765611, 609462643, 970289121, 983857573, 1062147641]
metadata = json.loads((BANKS / 'banks.json').read_text(encoding='utf8'))[0]
hashes = {item['id']: item['sha256'] for item in metadata['media']}
sources = {p.name: load(p) for p in SOURCES.glob('wpn_asla_mdl-*-source-pitched.wav')}
rows = []
for media_id in IDS:
    source_path = BANKS / f'{media_id}.wem'
    if hashlib.sha256(source_path.read_bytes()).hexdigest().upper() != hashes[media_id]:
        raise RuntimeError(f'Unexpected WEM hash for {media_id}')
    wav = OUT / f'le2-{media_id}.wav'
    process = subprocess.run([str(DECODER), '-o', str(wav), str(source_path)], capture_output=True)
    if process.returncode:
        raise RuntimeError(process.stderr.decode(errors='replace'))
    sound = load(wav)
    for name, original in sources.items():
        value, lag = compare(sound, original)
        rows.append({'le2_media': media_id, 'le3_source': name,
                     'correlation': value, 'lag_ms': lag * 1000 / 22050})
rows.sort(key=lambda x: x['correlation'], reverse=True)
(OUT / 'correlations.json').write_text(json.dumps(rows, indent=2), encoding='utf8')
for row in rows[:8]:
    print(row)
