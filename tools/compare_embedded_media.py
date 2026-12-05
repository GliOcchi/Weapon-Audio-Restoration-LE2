"""Compare embedded mod-bank media hashes with the preserved LE3 extraction workspace."""
from collections import defaultdict
from hashlib import sha256
from pathlib import Path
import json

PROJECT = Path(__file__).resolve().parents[1]
LE1_WORK = PROJECT.parent / 'LE1 Weapon Audio Restoration' / 'work'
AUDIT = LE1_WORK / 'le2-comparison-20261120'
SOURCE_MATCHES = defaultdict(list)
for path in LE1_WORK.rglob('*.wem'):
    if AUDIT in path.parents:
        continue
    digest = sha256(path.read_bytes()).hexdigest().upper()
    SOURCE_MATCHES[digest].append(str(path.relative_to(LE1_WORK)))

results = []
for path in sorted((AUDIT / 'all-banks').glob('*/banks.json')):
    banks = json.loads(path.read_text(encoding='utf-8-sig'))
    for bank in banks:
        for media in bank['media']:
            results.append({
                'package': path.parent.name,
                'bank': bank['path'],
                'media_id': media['id'],
                'bytes': media['bytes'],
                'sha256': media['sha256'],
                'matching_existing_wem_paths': SOURCE_MATCHES.get(media['sha256'], []),
            })
output = PROJECT / 'work' / 'embedded-media-matches.json'
output.write_text(json.dumps(results, indent=2), encoding='utf-8')
matched = sum(bool(row['matching_existing_wem_paths']) for row in results)
print(f'{len(results)} bank media entries; {matched} exact matches')
