"""Add native Wwise randomizers only to fire events that lack authored variation."""
from argparse import ArgumentParser
from collections import Counter
from functools import lru_cache
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET

from trace_rebuild import ROOT, WW, chunks, objects


RANGED_PROPERTIES = 'AkPropBundle<RANGED_MODIFIERS<AkPropValue>>'
VOLUME, PITCH = 0, 2
EXPECTED = {
    'standard': 'd905a1959d17ba33b8362171816d71438b63ff56adc7846c7f7369ea5556c51e',
    'n8': '926771a0cb2971a5958607d9a7fd40d4bc0e92de5a912c0c0c659bd460f365b8',
}


def digest(data):
    return hashlib.sha256(data).hexdigest()


def node_table(path):
    xml = ET.fromstring('<banks>' + path.read_text(encoding='utf-8-sig') + '</banks>')
    return {int(row.find("field[@name='ulID']").get('value')): row
            for row in xml.findall(".//object[@name='HircChunk']/list/object")}


def number(row, name, default=0):
    field = row.find(f".//field[@name='{name}']")
    return int(field.get('value')) if field is not None else default


def range_bundle(node):
    return node.find(f".//object[@name='NodeInitialParams']/object[@name='{RANGED_PROPERTIES}']")


def random_ranges(bundle):
    if bundle is None:
        return []
    result = []
    for row in bundle.findall('list/object'):
        prop = number(row, 'pID', -1)
        minimum = float(row.find("field[@name='min']").get('value'))
        maximum = float(row.find("field[@name='max']").get('value'))
        result.append((prop, minimum, maximum))
    assert len(result) == number(bundle, 'cProps')
    return result


def extend_ranges(node, body, additions):
    bundle = range_bundle(node)
    count_field = bundle.find("field[@name='cProps']")
    position = int(count_field.get('offset')) - int(node.find("field[@name='ulID']").get('offset')) - 4
    current = random_ranges(bundle)
    count = len(current)
    assert body[position] == count and not ({p for p, _, _ in current} & {p for p, _, _ in additions})
    # The v134 bundle stores the property ID array, followed by its range pairs.
    begin = position + 1
    end = begin + count * 9
    assert body[begin:begin + count] == bytes(p for p, _, _ in current)
    existing_values = body[begin + count:end]
    for index, (_, minimum, maximum) in enumerate(current):
        read_min, read_max = struct.unpack_from('<ff', existing_values, index * 8)
        assert abs(read_min - minimum) < 1e-5 and abs(read_max - maximum) < 1e-5
    result = sorted([*current, *additions])
    replacement = bytes([len(result), *(p for p, _, _ in result)])
    replacement += b''.join(struct.pack('<ff', minimum, maximum) for _, minimum, maximum in result)
    return body[:position] + replacement + body[end:]


def stage(variant, output):
    source = ROOT / 'work/hurricane-fix' / variant
    raw = (source / 'Standard-WAR.bnk').read_bytes()
    assert digest(raw) == EXPECTED[variant]
    bank_chunks = dict(chunks(raw))
    payloads = {ident: (kind, body) for kind, ident, body in objects(bank_chunks[b'HIRC'])}
    nodes = node_table(source / 'audit/bank.xml')
    assert nodes.keys() == payloads.keys()
    sizes = {ident: size for ident, _, size in struct.iter_unpack('<III', bank_chunks[b'DIDX'])}
    routes_file = source / 'routes.json'
    routes = json.loads(routes_file.read_text())
    events = {e['id']: e for route in routes for e in route['routes'].values() if not e.get('control')}
    controls = {e['id'] for route in routes for e in route['routes'].values() if e.get('control')}

    @lru_cache(maxsize=None)
    def children(ident):
        return tuple(int(f.get('value')) for f in nodes[ident].findall(".//field[@name='ulChildID']")
                     if int(f.get('value')) in nodes)

    @lru_cache(maxsize=None)
    def descendants(ident):
        visited, todo = set(), [ident]
        while todo:
            child = todo.pop()
            if child not in visited:
                visited.add(child)
                todo.extend(children(child))
        return frozenset(visited)

    @lru_cache(maxsize=None)
    def media(ident):
        return frozenset(item for child in descendants(ident) if nodes[child].get('name') == 'CAkSound'
                         and (item := number(nodes[child], 'sourceID')) in sizes)

    def ancestors(ident):
        visited = set()
        while ident in nodes and ident not in visited:
            visited.add(ident)
            yield ident
            ident = number(nodes[ident], 'DirectParentID')

    def targets(event):
        for field in nodes[event].findall(".//field[@name='ulActionID']"):
            action = nodes[int(field.get('value'))]
            target = number(action, 'idExt')
            if action.get('name') == 'CAkActionPlay' and target in nodes and media(target):
                yield action, target

    def delay(action):
        field = next((prop.find("field[@name='pValue']") for prop in action.findall('.//list/object')
                      if (key := prop.find("field[@name='pID']")) is not None and '[DelayTime]' in key.get('valuefmt', '')), None)
        return int(float(field.get('value'))) if field is not None else 0

    def authored(plays):
        for _, target in plays:
            for child in descendants(target):
                if not media(child):
                    continue
                for ancestor in ancestors(child):
                    if any(p in (PITCH, VOLUME) and low != high for p, low, high in random_ranges(range_bundle(nodes[ancestor]))):
                        return 'authored pitch or volume range'
                node = nodes[child]
                if node.get('name') == 'CAkRanSeqCntr':
                    alternatives = {media(branch) for branch in children(child) if media(branch)}
                    if len(alternatives) > 1 and (number(node, 'eMode') == 0 or not number(node, 'bIsContinuous')):
                        return 'authored sample selection'
        return None

    stock = set()
    for ident, (kind, _) in payloads.items():
        if kind == 4 and ident not in events and ident not in controls:
            for _, target in targets(ident):
                stock.update(descendants(target))

    report, changes = [], {}
    sustained = {r['id'] for row in routes if any(r.get('control') for r in row['routes'].values())
                 for r in row['routes'].values()}
    for event, entry in events.items():
        plays = list(targets(event))
        assert plays, entry
        # The original Lancer triplet is explicit in the source firing graph.
        # Sustained weapons keep their original start/stop and loop voicing.
        complete_event = event in sustained or '_Lancer_' in entry['name']
        status = authored(plays) if complete_event else None
        target = None
        if status is None:
            # Compare the first audible action, preferring a direct sound over
            # environment switches and other containers at the same trigger time.
            action, primary = min(plays, key=lambda pair: (delay(pair[0]),
                                  nodes[pair[1]].get('name') != 'CAkSound', -max(sizes[m] for m in media(pair[1]))))
            status = authored([(action, primary)])
            if status is None:
                existing = random_ranges(range_bundle(nodes[primary]))
                keys = {key for key, _, _ in existing}
                if primary in stock or range_bundle(nodes[primary]) is None:
                    status = authored(plays)
                    if status is None:
                        raise ValueError(f'No isolated playable target: {entry}')
                else:
                    # Volume changes leave a sequence's timing intact. Pitch is
                    # limited to direct voices in discrete weapon events.
                    direct = nodes[primary].get('name') == 'CAkSound' and not complete_event
                    ranges = [(VOLUME, -.45, 0.)] + ([(PITCH, -24., 24.)] if direct else [])
                    additions = [item for item in ranges if item[0] not in keys]
                    assert additions
                    if primary in changes:
                        assert additions == changes[primary]
                    changes[primary] = additions
                    target = primary
                    status = 'new pitch and volume range' if direct else 'new volume range'
        report.append({'event': event, 'name': entry['name'], 'status': status, 'target': target})

    output.mkdir(parents=True, exist_ok=False)
    data = bytearray(struct.pack('<I', len(payloads)))
    for ident, (kind, body) in payloads.items():
        if ident in changes:
            body = extend_ranges(nodes[ident], body, changes[ident])
        data.extend(struct.pack('<BII', kind, 4 + len(body), ident))
        data.extend(body)
    final_chunks = {**bank_chunks, b'HIRC': data}
    result = b''.join(struct.pack('<4sI', tag, len(body)) + body for tag, body in final_chunks.items())
    bank = output / 'Standard-WAR.bnk'
    bank.write_bytes(result)
    (output / 'routes.json').write_bytes(routes_file.read_bytes())
    assert [(t, i) for t, i, _ in objects(data)] == [(t, i) for i, (t, _) in payloads.items()]
    assert {i for t, i, b in objects(data) if payloads[i][1] != b} == changes.keys()

    xml = output / 'readback.xml'
    subprocess.run([sys.executable, str(WW), '-d', 'xml', '-dn', str(xml.with_suffix('')), str(bank)],
                   check=True, capture_output=True)
    readback = node_table(xml)
    assert readback.keys() == nodes.keys()
    for ident, additions in changes.items():
        expected = sorted([*random_ranges(range_bundle(nodes[ident])), *additions])
        actual = random_ranges(range_bundle(readback[ident]))
        assert len(actual) == len(expected)
        for (p, lo, hi), (q, low, high) in zip(actual, expected):
            assert p == q and abs(lo - low) < 1e-6 and abs(hi - high) < 1e-6
        assert number(readback[ident], 'DirectParentID') == number(nodes[ident], 'DirectParentID')
    manifest = {'sourceSha256': digest(raw), 'bankSha256': digest(result), 'weaponRoutes': len(routes),
                'eventCount': len(events), 'controlsPreserved': sorted(controls), 'mediaCount': len(sizes),
                'changedNodes': changes, 'events': report}
    (output / 'variation.json').write_text(json.dumps(manifest, indent=2))
    print(variant, len(events), 'events:', dict(Counter(row['status'] for row in report)), flush=True)


if __name__ == '__main__':
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    assert output.is_relative_to(ROOT / 'work')
    for variant in EXPECTED:
        stage(variant, output / variant)
