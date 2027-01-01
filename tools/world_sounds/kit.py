"""The tools of the recipes: recordings with their licences, and the parts that are made."""
import os
import subprocess
import urllib.request
from dataclasses import dataclass

import numpy as np
import shell_sounds as base
from shell_sounds import RATE, add, band, clods, crack, curve, ends, even, fit, flutter, limited, momentary, noise, shaped, thump      # noqa: F401
from sources import FREESOUND, LICENCES, LIBRARY

CACHE = base.CACHE
_used = set()


@dataclass
class Sound:
    """`takes` = functions that give samples; `loud` = LUFS of the loudest 0.4 s; `peak` = dBFS."""
    loud: float
    takes: list
    peak: float = -3.0
    quality: int = 4
    loop: bool = False


def start(name):
    base._rng = np.random.default_rng([ord(c) for c in name])
    _used.clear()


def rng():
    return base._rng


def used():
    return _used


def credit(key):
    """The licence and the line of a source for LICENSE_world.txt, in the form that tools/credits.mjs reads."""
    if key.isdigit():
        user, _, title, licence = FREESOUND[int(key)]
        return LICENCES[licence], f'{user}, "{title}", https://freesound.org/s/{key}/'
    return 'CC0 1.0', f'Ben Jaszczak et al., The Free Firearm Sound Library, https://opengameart.org/content/the-free-firearm-sound-library ({os.path.basename(key)})'


def _path(key):
    if isinstance(key, str):
        return os.path.join(CACHE, LIBRARY, key)
    path = os.path.join(CACHE, f'freesound-{key}.ogg')
    if not os.path.exists(path):
        os.makedirs(CACHE, exist_ok=True)
        link = f'https://cdn.freesound.org/previews/{key // 1000}/{key}_{FREESOUND[key][1]}-hq.ogg'
        with urllib.request.urlopen(urllib.request.Request(link, headers={'User-Agent': 'Mozilla/5.0'}), timeout=120) as got, open(path + '.part', 'wb') as out:
            out.write(got.read())
        os.rename(path + '.part', path)
    return path


def rec(key, at=0.0, length=None, rate=1.0, lo=30, hi=20000, back=False, fade=(0.003, 0.02), raw=False):
    """`length` s of a recording from `at`, at another speed, between `lo` and `hi` Hz, with the RMS 1 (`raw`: as loud as it is)."""
    _used.add(str(key))
    cut = ['-ss', str(at)] + (['-t', str(length)] if length else [])
    data = subprocess.run(['ffmpeg', '-v', 'error', *cut, '-i', _path(key), '-af', 'aformat=sample_fmts=flt:channel_layouts=mono', '-ar', str(RATE), '-f', 'f32le', '-'],
                          check=True, capture_output=True).stdout
    x = np.frombuffer(data, np.float32).astype(float)
    if len(x) < 64:
        raise ValueError(f'{key}: nothing at {at} s')
    if back:
        x = x[::-1]
    if rate != 1:
        x = speed(x, rate)
    x = band(x - x.mean(), lo, hi)
    x = ends(x, *(min(s, len(x) / RATE / 2) for s in fade))
    return x if raw else x / np.sqrt(np.mean(x * x) + 1e-12)


def speed(x, rate):
    if rate > 1:
        x = band(x, 1, 20000 / rate)
    return np.interp(np.arange(int(len(x) / rate)) * rate, np.arange(len(x)), x)


def drive(x, much):
    """A soft saturation: the body of a loud sound comes up, its peak stays. `x` should have a peak near 1."""
    return np.tanh(x * much) / np.tanh(much)


def one(x):
    return x / (np.abs(x).max() + 1e-12)


def unit(x):
    return x / (np.sqrt(np.mean(x * x)) + 1e-12)


def leveled(x, loud, peak, loop):
    """The loudest 0.4 s of `x` at `loud` LUFS. The limiter holds the peaks under `peak` dBFS."""
    top, x = 10 ** (peak / 20), x - np.mean(x)
    n = RATE // 4 if loop else 0

    def held(z):
        return limited(np.concatenate([z[-n:], z, z[:n]]), top)[n:-n] if loop else limited(z, top)
    y = held(x)
    for _ in range(14):
        miss = loud - momentary(np.concatenate([y, y[:RATE // 2]]) if loop else y)
        if abs(miss) < 0.1:
            break
        x = x * 10 ** (miss / 20)
        y = held(x)
    return y


def trimmed(x):
    """Without the silence before and after the sound: the start of a take is the moment that the game means."""
    loud = np.abs(x) / (np.abs(x).max() + 1e-12)
    first = max(0, np.argmax(loud > 0.02) - RATE // 500)
    last = min(len(x), len(x) - np.argmax(loud[::-1] > 0.002) + RATE // 100)
    return ends(x[first:last], 0.0005, 0.02)


# ---------------------------------------------------------------- loops: all of this goes round, without a seam

def round_band(n, lo, hi, order=2, slope=0.0):
    """Noise between two pitches that goes round; `slope` = dB for each octave."""
    f = np.fft.rfftfreq(n, 1 / RATE)
    f[0] = 1
    gain = 1 / np.sqrt((1 + (lo / f) ** (2 * order)) * (1 + (f / hi) ** (2 * order))) * f ** (slope / 6.02)
    gain[0] = 0
    return unit(np.fft.irfft(np.fft.rfft(rng().standard_normal(n)) * gain, n))


def round_slow(n, hz, depth, least=0.0):
    """A level round 1 that changes about `hz` times a second and goes round."""
    return np.maximum(least, 1 + depth * round_band(n, hz / 3, hz, 3))


def seam(x, seconds, fade=1.0):
    """`seconds` of a recording as a loop: what comes after its end fades in over its start, with equal power."""
    n, k = round(seconds * RATE), round(fade * RATE)
    assert len(x) >= n + k, f'{len(x) / RATE:.2f} s are too short'
    t = np.linspace(0, np.pi / 2, k)
    y = x[:n].copy()
    y[:k] = y[:k] * np.sin(t) + x[n:n + k] * np.cos(t)
    return y


def turned(x, n):
    """`x` added into a loop of `n` samples."""
    x = np.pad(x, (0, -len(x) % n))
    return x.reshape(-1, n).sum(0)


# ---------------------------------------------------------------- the spectrum of a recording for a made sound

def like(x, model, much=1.0, width=1 / 3, most=24):
    """`x` with the long spectrum of `model`, in bands of `width` octaves; `much` 0..1, `most` dB."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    g = np.fft.rfftfreq(len(model), 1 / RATE)
    a, b = np.abs(np.fft.rfft(x)) ** 2, np.abs(np.fft.rfft(model)) ** 2
    mid = 2.0 ** np.arange(np.log2(30), np.log2(18000), width)
    gain = []
    for m in mid:
        lo, hi = m * 2 ** (-width / 2), m * 2 ** (width / 2)
        p, q = a[(f >= lo) & (f < hi)], b[(g >= lo) & (g < hi)]
        gain.append(10 * np.log10((q.mean() / len(model) + 1e-15) / (p.mean() / len(x) + 1e-15)) if len(p) and len(q) else np.nan)
    gain = np.array(gain)
    gain = np.where(np.isnan(gain), np.nanmedian(gain), gain)
    gain = np.clip(gain - np.median(gain), -most, most) * much
    curve_ = np.interp(np.log2(np.maximum(f, 20)), np.log2(mid), gain)
    return unit(np.fft.irfft(np.fft.rfft(x) * 10 ** (curve_ / 20), len(x)))


def hits(seconds, rows):
    """`rows` = (s, dB, samples with a peak of about 1)."""
    return add(seconds, *rows)


def ring(seconds, tones, attack=0.0006):
    """A struck thing: `tones` = (Hz, level, s to 1/e)."""
    t = np.arange(round(seconds * RATE)) / RATE
    return one(sum(a * np.sin(2 * np.pi * f * t + rng().uniform(0, 6)) * np.exp(-t / d) for f, a, d in tones) * np.minimum(1, t / attack))


def spread(a):
    """A number a little round 1."""
    return 1 + a * rng().uniform(-1, 1)


def best(key, at, width=0.25):
    """The time of the peak near `at` s of a recording: the recipes need its start to the millisecond."""
    from_ = max(0, at - width)
    x = rec(key, from_, 2 * width, raw=True, fade=(0.0001, 0.0001))
    e = np.abs(x)
    first = np.argmax(e > 0.35 * e.max())
    return from_ + first / RATE


def echo(x, wet, seconds, rt60, early=(), damp=2.0, level=-12):
    """`x` with the answer of a place: reflections [(s, gain)] and a tail."""
    n = round(seconds * RATE)
    t = np.arange(n) / RATE
    tail = np.zeros(n)
    white = rng().standard_normal(n)
    # the tail loses its high tones: three bands with their own fall
    for lo, hi, k in ((30, 500, 1.0), (500, 2500, 1 / (1 + 0.35 * damp)), (2500, 9000, 1 / (1 + damp))):
        tail += band(white, lo, hi) * 10 ** (-3 * t / (rt60 * k))
    tail *= np.minimum(1, t / 0.012)
    out = tail / np.sqrt(np.sum(tail ** 2))
    for at, g in early:
        i = int(at * RATE)
        k = np.arange(min(120, n - i))
        out[i:i + len(k)] += g * 0.06 * rng().standard_normal(len(k)) * np.exp(-k / 22)
    size = len(x) + n
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(out, size), size)
    return y if wet else y + np.pad(x, (0, n)) * 10 ** (-level / 20)
