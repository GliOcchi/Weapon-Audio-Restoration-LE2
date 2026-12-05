"""Compare selected MWP source-bank samples to traced LE3 fire layers."""
from pathlib import Path
import hashlib
import json
import subprocess
from compare_harrier_waveforms import load, compare

PROJECT = Path(__file__).resolve().parents[1]
LE1 = PROJECT.parent / 'LE1 Weapon Audio Restoration' / 'work'
BANKS = LE1 / 'le2-comparison-20261120' / 'all-banks'
DECODER = LE1 / 'tools/vgmstream-r2168/vgmstream-cli.exe'
SOURCE = LE1 / 'audio-fidelity-20261118/media'
DEST = PROJECT / 'work' / 'mwp-comparison-decoded'
TARGETS = {
    'Disciple': ('wpn_blsg_mdl', 'DiscipleNew'),
    'Crusader': ('wpn_blsi_mdl', 'CrusaderNew'),
    'Eagle': ('wpn_pstl_mdl', 'EagleNew'),
    'Indra': ('wpn_snpg_mdl', 'IndraNew'),
    'Valkyrie': ('wpn_asll_mdl', 'ValkyrieNew'),
    'Typhoon': ('wpn_aslp_mdl', 'TyphoonNew'),
}
rows = []
for weapon, (source_id, bank_name) in TARGETS.items():
    folder = BANKS / ('SFXWeapon_' + weapon)
    banks = json.loads((folder / 'banks.json').read_text(encoding='utf8'))
    bank = next(x for x in banks if bank_name in x['path'])
    source_files = list(SOURCE.glob(source_id + '-*-source-pitched.wav'))
    sources = {file.name: load(file) for file in source_files}
    out = DEST / weapon
    out.mkdir(parents=True, exist_ok=True)
    seen = set()
    for media in bank['media']:
        if media['sha256'] in seen:
            continue
        seen.add(media['sha256'])
        wem = folder / (str(media['id']) + '.wem')
        if hashlib.sha256(wem.read_bytes()).hexdigest().upper() != media['sha256']:
            print('Skipped overwritten duplicate ID', weapon, media['id'])
            continue
        wav = out / (str(media['id']) + '.wav')
        result = subprocess.run([str(DECODER), '-o', str(wav), str(wem)], capture_output=True)
        if result.returncode:
            print('Decode failed', weapon, media['id'])
            continue
        candidate = load(wav)
        best = None
        for source_name, audio in sources.items():
            correlation, lag = compare(candidate, audio)
            if best is None or correlation > best['correlation']:
                best = {'source': source_name, 'correlation': correlation, 'lag_ms': lag * 1000 / 22050}
        rows.append({'weapon': weapon, 'media_id': media['id'], 'bank': bank['path'], 'best': best})
    print(weapon, 'source layers', len(sources), 'media', len(seen), flush=True)
(PROJECT / 'work/mwp-layer-correlations.json').write_text(json.dumps(rows, indent=2), encoding='utf8')
for row in sorted((r for r in rows if r['best']), key=lambda r: r['best']['correlation'], reverse=True)[:20]:
    print(row)
