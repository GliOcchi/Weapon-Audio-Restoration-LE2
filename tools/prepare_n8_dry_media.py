"""Keep the dry attack inside one round interval at N8's firing speeds."""

from array import array
import hashlib
import json
import math
import re
import struct
import subprocess
import wave

from trace_rebuild import OLD, ROOT

reference = ROOT / 'work/n8-compat'
output = ROOT / 'work/n8-patch'
output.mkdir(exist_ok=True)
bank = reference / 'Standard-WAR.bnk'
tag = hashlib.sha256(bank.read_bytes()).hexdigest()[:12]
decoder = OLD / 'tools/vgmstream-r2168/vgmstream-cli.exe'

report = {}
for name, event, rpm, length_ms in (
    ('Shuriken', 2214077939, 1450, 38),
    ('Tempest', 732921670, 925, 61),
    ('Hornet', 3532388619, 1100, 51),
):
    recipes = (reference / f'recipes-{tag}').glob('*2213992659*.txtp')
    recipe, = [p for p in recipes if f'] {event}\n' in p.read_text()]
    # The three graphs begin with simultaneous dry layers, followed by one
    # sequential environment group. Exclude the room group from each round.
    dry = recipe.read_text().split('?.plugin-silence', 1)[0].strip().splitlines()
    assert len(dry) in (3, 4)
    assert all(re.search(r'\.bnk #s\d+ #i\s', line) for line in dry)
    relative_bank = '../n8-compat/Standard-WAR.bnk'
    local_recipe = output / f'{name}-dry.txtp'
    voices = [re.sub(r'^\s*.*?\.bnk ', relative_bank + ' ', line) for line in dry]
    local_recipe.write_text('\n'.join([*voices, f'group = -L{len(voices)} #@layer-v', '']))
    rendered = output / f'{name}-dry-float.wav'
    subprocess.run([str(decoder), '-W', '4', '-o', str(rendered), str(local_recipe)],
                   capture_output=True, check=True, timeout=30)
    riff = rendered.read_bytes()
    assert riff[:4] == b'RIFF' and riff[8:12] == b'WAVE'
    sections = {}
    cursor = 12
    while cursor + 8 <= len(riff):
        key, size = struct.unpack_from('<4sI', riff, cursor)
        sections[key] = riff[cursor+8:cursor+8+size]
        cursor += 8 + size + size % 2
    codec, channels, rate, _, _, bits = struct.unpack_from('<HHIIHH', sections[b'fmt '])
    assert codec in (3, 65534) and channels in (1, 2) and rate == 48000 and bits == 32
    signal = array('f')
    signal.frombytes(sections[b'data'])
    frames = round(rate * length_ms / 1000)
    release = round(rate * 12 / 1000)
    assert len(signal) >= frames * channels and frames / rate < 60 / rpm
    pcm = signal[:frames * channels]
    # A raised cosine over the final 12 ms resolves the crop at a zero sample.
    for index in range(release):
        gain = (1 + math.cos(math.pi * index / (release - 1))) / 2
        start = (frames - release + index) * channels
        for channel in range(channels):
            pcm[start + channel] *= gain
    peak = max(map(abs, pcm))
    assert 0 < peak and all(map(math.isfinite, pcm))
    # The bank adds its usual -3 dB when installing this mixed dry source.
    gain = min(10 ** (3 / 20), 0.9 / peak)
    data = array('h', (round(value * gain * 32767) for value in pcm))
    assert all(value == 0 for value in data[-channels:])
    destination = output / f'{name}.wem'
    with wave.open(str(destination), 'wb') as stream:
        stream.setparams((channels, 2, rate, 0, 'NONE', 'not compressed'))
        stream.writeframes(data.tobytes())
    decoded = output / f'{name}-verified.wav'
    subprocess.run([str(decoder), '-o', str(decoded), str(destination)],
                   capture_output=True, check=True, timeout=30)
    with wave.open(str(decoded), 'rb') as stream:
        assert stream.getframerate() == rate and stream.getnchannels() == channels
        assert stream.getnframes() == frames and stream.readframes(frames) == data.tobytes()
    report[name] = dict(rpm=rpm, spacingMs=60000/rpm, sourceMs=length_ms, frames=frames,
                        channels=channels, peak=max(map(abs, data)) / 32768)

(output / 'dry-media.json').write_text(json.dumps(report, indent=2) + '\n')
