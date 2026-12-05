"""Explore waveform correlations between MWP Harrier media and traced LE3 layers."""
from pathlib import Path
import json
import wave
import numpy as np

PROJECT = Path(__file__).resolve().parents[1]
ROOT = PROJECT.parent / 'LE1 Weapon Audio Restoration' / 'work'
SOURCE = ROOT / 'le3-complete-1.3.1' / 'media'
TARGET = PROJECT / 'work' / 'harrier-mwp-decoded'
RATE = 22050


def load(path):
    data = path.read_bytes()
    pos = 12
    chunks = {}
    while pos + 8 <= len(data):
        name = data[pos:pos + 4]
        size = int.from_bytes(data[pos + 4:pos + 8], 'little')
        chunks[name] = data[pos + 8:pos + 8 + size]
        pos += 8 + size + (size & 1)
    fmt_data = chunks[b'fmt ']
    fmt = int.from_bytes(fmt_data[0:2], 'little')
    channels = int.from_bytes(fmt_data[2:4], 'little')
    rate = int.from_bytes(fmt_data[4:8], 'little')
    width = int.from_bytes(fmt_data[14:16], 'little') // 8
    raw = chunks[b'data']
    dtype = '<f4' if fmt == 3 else {2: '<i2', 4: '<i4'}[width]
    samples = np.frombuffer(raw, dtype=dtype).reshape(-1, channels).astype(np.float64).mean(axis=1)
    times = np.arange(int(len(samples) * RATE / rate)) * rate / RATE
    return np.interp(times, np.arange(len(samples)), samples)


def compare(a, b):
    # Test offsets up to 150 ms. Only use overlaps covering 75% of the shorter sample.
    fft_size = 1 << (len(a) + len(b) - 2).bit_length()
    corr = np.fft.irfft(np.fft.rfft(a, fft_size) * np.conj(np.fft.rfft(b, fft_size)), fft_size)
    best = (0.0, 0)
    energy_a = np.r_[0.0, np.cumsum(a * a)]
    energy_b = np.r_[0.0, np.cumsum(b * b)]
    min_length = int(min(len(a), len(b)) * 0.75)
    for lag in range(-int(RATE * 0.15), int(RATE * 0.15) + 1):
        start_a, start_b = max(lag, 0), max(-lag, 0)
        length = min(len(a) - start_a, len(b) - start_b)
        if length < min_length:
            continue
        power_a = energy_a[start_a + length] - energy_a[start_a]
        power_b = energy_b[start_b + length] - energy_b[start_b]
        denom = np.sqrt(max(power_a * power_b, 0.0))
        value = abs(corr[lag % fft_size]) / denom if denom else 0.0
        if value > best[0]:
            best = (float(value), lag)
    return best


if __name__ == "__main__":
    sources = {p.name: load(p) for p in SOURCE.glob('wpn_aslo_mdl-*-source-pitched.wav')}
    rows = []
    for target in sorted(TARGET.glob('*.wav')):
        sound = load(target)
        for name, source in sources.items():
            value, lag = compare(sound, source)
            rows.append({'candidate': target.name, 'le3': name, 'correlation': value, 'lag_ms': lag * 1000 / RATE})
    rows.sort(key=lambda row: row['correlation'], reverse=True)
    (PROJECT / 'work' / 'harrier-waveform-correlations.json').write_text(json.dumps(rows, indent=2), encoding='utf8')
    for row in rows[:10]:
        print(row)
