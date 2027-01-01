"""The small life of the yards: birds that fly up, a cat, a dog, a swing, a well, an old radio, a bottle of gas (`life_gas_blast` is in blasts.py)."""
import numpy as np
from kit import RATE, Sound, add, band, curve, drive, ends, even, fit, noise, one, rec, ring, rng, round_band, round_slow, seam, shaped, spread, turned, unit

WINGS, PIGEON = 330967, 689998
CROW1, CROW2, CROW3 = 404687, 75162, 386768
HISS, GROWL, MEOW = 146963, 455495, 440735
BARK, WHINE, SWING, CRANK, WATER = 440866, 461527, 387896, 491705, 454335


def flap(rate=1.0, hard=1.0):
    """One beat of a big wing: a push of air, the feathers on their way back."""
    s = 0.13 / rate
    a = band(rng().standard_normal(round(s * RATE)), 90, 900 * hard) * curve(s, (0, -24), (s * 0.35, 0), (s, -30))
    b = band(rng().standard_normal(round(s * RATE)), 1200, 6500) * curve(s, (0, -30), (s * 0.45, -5), (s * 0.7, -2), (s, -34))
    return one(unit(a) + 0.35 * unit(b))


def wings(s, start, beats, hz, db, falls):
    rows, t = [], start
    for i in range(beats):
        rows.append((t, db - falls * i / beats, flap(spread(0.1), spread(0.25))))
        t += spread(0.08) / hz
    return [r for r in rows if r[0] < s - 0.2]


def crows_up(n):
    def make():
        s = 3.4
        rows = []
        for b in range(6 + n):      # each bird: some strong beats, then it is farther away
            rows += wings(s, rng().uniform(0, 0.55), 13, rng().uniform(4.6, 6.2), rng().uniform(-8, 0), 16)
        calls = [(CROW2, 0), (CROW1, 0), (CROW2, 0), (CROW3, 1.0), (CROW1, 0)]
        for k in range(5):
            key, at = calls[(k + n) % 5]
            r = spread(0.1) * 1.06
            rows.append((0.12 + 0.42 * k + rng().uniform(0, 0.25), -5 - 2 * k, one(rec(key, at, 0.75 * r, r, 500, 8000, fade=(0.01, 0.1)))))
        rows.append((0, -9, one(rec(PIGEON, 0.45, 1.6, 0.8, 150, 8000))))
        return ends(add(s, *rows), 0.01, 0.6)
    return make


def crow_wings():
    return ends(add(1.15, *wings(1.15, 0.02, 7, 5.4, 0, 7), (0.02, -8, one(rec(WINGS, 0.33, 0.7, 1, 120, 7000)))), 0.005, 0.15)


def meow(key, at, length, rate, drives=1.0):
    return lambda: ends(drive(one(rec(key, at, length, rate, 250, 12000, fade=(0.02, 0.15))), drives), 0.01, 0.1)


def bark(at, length, rate):
    return lambda: ends(one(rec(BARK, at - 0.03, length, rate, 90, 9000, fade=(0.004, 0.12))), 0.003, 0.1)


def swing():
    """The eyes of a swing without oil: a squeak forward, a lower one back, 2.4 s for the two."""
    n = round(2 * 2.45 * RATE)
    out = np.zeros(n + 2 * RATE)
    for k in range(4):
        i = int(k * n / 4)
        r = (1.0, 0.84, 1.03, 0.82)[k]
        x = one(rec(SWING, (3.52, 7.62, 3.52, 7.62)[k], 0.5 * r, r, 700, 9000, fade=(0.04, 0.2))) * (1, 0.75, 0.9, 0.7)[k]
        chain = one(add(0.5, *((rng().uniform(0.05, 0.45), rng().uniform(-12, 0), ring(0.05, [(rng().uniform(2200, 4200), 1, 0.006), (rng().uniform(5000, 8000), 0.6, 0.003)])) for _ in range(5))))
        out[i:i + len(x)] += x
        out[i:i + len(chain)] += 0.16 * chain
    return turned(out, n) + 0.006 * round_band(n, 200, 3000)


def well():
    """The drum of the well turns, the chain runs over it, the bucket dips in and comes up with water that drips."""
    s = 3.5
    crank = shaped(rec(CRANK, 1.3, 3.0, 1.0, 150, 8000), (0, -10), (0.15, 0), (1.1, -2), (1.5, -12), (1.8, -4), (2.6, -2), (3.0, -14))
    splash = one(rec(221764, 1.0, 0.8, 0.85, 120, 7000, fade=(0.01, 0.4)))
    drip = one(rec(WATER, 6.0, 1.6, 1, 250, 9000, fade=(0.2, 0.3)))
    ratchet = [(0.05 + 0.115 * k * spread(0.05), -13 + rng().uniform(-3, 2), ring(0.07, [(1150, 1, 0.01), (2500, 0.7, 0.006), (4300, 0.4, 0.003)])) for k in range(11)]
    wood = [(1.25, -2, ring(0.3, [(185, 1, 0.04), (410, 0.6, 0.025), (930, 0.3, 0.012)], 0.002)), (3.0, -3, ring(0.3, [(210, 1, 0.04), (455, 0.6, 0.025), (980, 0.3, 0.012)], 0.002))]
    return ends(add(s, (0, 0, one(crank)), (1.3, 1, splash), (1.9, -6, drip), *ratchet, *wood), 0.02, 0.3)


def radio():
    """An old radio with valves on the long wave: a slow waltz of our own, played by a small orchestra far inside the noise, that fades with the ether."""
    beat, bars = 0.44, 16
    n = round(bars * 3 * beat * RATE)
    t = np.arange(n + 2 * RATE) / RATE
    out = np.zeros(len(t))

    def note(at, midi, length, level, soft=0.03, bright=0.5, wave=5.2):
        f = 440 * 2 ** ((midi - 69) / 12)
        m = round(length * RATE)
        u = np.arange(m) / RATE
        v = 2 * np.pi * f * u + 0.012 * f / wave * np.sin(2 * np.pi * wave * u) * np.minimum(1, u / 0.25)
        x = sum(bright ** k / (k + 1) * np.sin((k + 1) * v) for k in range(6)) * np.minimum(1, u / soft) * np.minimum(1, (length - u) / 0.06)
        i = round(at * RATE)
        out[i:i + m] += level * x
    chords = [(45, 60, 64), (45, 60, 64), (40, 59, 62), (40, 59, 62), (40, 59, 62), (40, 56, 62), (45, 60, 64), (45, 60, 64), (43, 59, 65), (43, 59, 65), (48, 60, 64), (48, 60, 64), (41, 57, 62), (40, 56, 62), (45, 60, 64), (45, 57, 60)]
    tune = [(0, 76, 3), (3, 74, 1), (4, 72, 1), (5, 71, 1), (6, 71, 3), (9, 74, 3), (12, 74, 2), (14, 72, 1), (15, 71, 2), (17, 68, 1), (18, 72, 3), (21, 69, 3), (24, 77, 3), (27, 76, 1), (28, 74, 1), (29, 71, 1), (30, 76, 3), (33, 72, 3),
            (36, 74, 2), (38, 72, 1), (39, 71, 1), (40, 72, 1), (41, 68, 1), (42, 69, 5)]
    for b, (low, a, c) in enumerate(chords):
        note(b * 3 * beat, low, beat * 1.1, 0.9, 0.012, 0.35)
        for k in (1, 2):
            for m in (a, c):
                note((b * 3 + k) * beat, m, beat * 0.55, 0.32, 0.012, 0.45)
    for at, m, length in tune:
        note(at * beat * (1 + 0.0), m, length * beat * 0.97, 0.75, 0.05, 0.62)
    music = unit(turned(out, n))
    u = np.arange(n) / RATE
    wow = (0.35 * np.sin(2 * np.pi * u * 2 / (n / RATE)) + 0.2 * np.sin(2 * np.pi * u * 9 / (n / RATE))) * 0.004 * RATE      # the speed of a tape at the station
    music = np.interp((np.arange(n) + wow) % n, np.arange(n), music)
    fade = np.clip(round_slow(n, 0.35, 0.35), 0.25, 1.5)
    ether = unit(round_band(n, 250, 3000, 1, -2)) * (1.25 - 0.5 * fade)
    crackle = np.zeros(n + RATE)
    for _ in range(190):
        i, k = rng().integers(n), rng().integers(20, 160)
        crackle[i:i + k] += rng().standard_normal(k) * np.exp(-np.arange(k) / (k / 4)) * rng().lognormal(0.6, 0.8)
    hum = 0.05 * sum(np.sin(2 * np.pi * round(f * n / RATE) * RATE / n * u) / (k + 1) for k, f in enumerate((100, 200, 300)))
    het = 0.035 * np.sin(2 * np.pi * round(1130 * n / RATE) * RATE / n * u + 3 * np.sin(2 * np.pi * u * 3 / (n / RATE))) * np.maximum(0, round_slow(n, 0.3, 0.9))
    x = np.tanh(1.2 * music * fade) + 0.24 * ether + 0.22 * turned(crackle, n) + het
    size = len(x)      # a speaker of 15 cm in a wooden box
    f = np.fft.rfftfreq(size, 1 / RATE)
    box = 1 / np.sqrt((1 + (190 / np.maximum(f, 1)) ** 6) * (1 + (f / 3400) ** 8)) * (1 + 0.9 * np.exp(-((f - 420) / 130) ** 2) + 0.5 * np.exp(-((f - 1700) / 400) ** 2))
    return np.fft.irfft(np.fft.rfft(x) * box, size) + hum


def click():
    return ends(add(0.22, (0, 0, ring(0.06, [(640, 1, 0.007), (1900, 0.8, 0.004), (4100, 0.5, 0.002)])), (0.035, -6, ring(0.05, [(880, 1, 0.006), (2700, 0.6, 0.003)])), (0.05, -13, ring(0.15, [(100, 1, 0.05), (300, 0.5, 0.03)], 0.01))), 0.0005, 0.05)


def leak():
    n = 4 * RATE
    jet = unit(round_band(n, 2600, 12000, 1, 2)) + 0.25 * round_band(n, 500, 2500, 1)
    return jet * round_slow(n, 9, 0.12) * round_slow(n, 1.2, 0.08) + 0.06 * round_band(n, 3150, 3350, 3)


SOUNDS = {
    'life_crows_up': Sound(-16, [crows_up(i) for i in range(3)]),
    'life_crow_wings': Sound(-21, [crow_wings]),
    'life_meow': Sound(-17, [meow(HISS, 0.4, 0.75, 1.0), meow(GROWL, 5.65, 1.1, 1.02), meow(MEOW, 1.1, 0.9, 1.05)]),
    'life_bark': Sound(-14, [bark(0.12, 0.3, 1.0), bark(1.82, 0.4, 0.97), bark(2.8, 0.65, 1.02), bark(7.82, 0.6, 1.0)]),
    'life_whine': Sound(-18, [lambda: ends(one(rec(WHINE, 3.45, 1.15, 1.06, 400, 9000, fade=(0.02, 0.2))), 0.01, 0.2)]),
    'life_swing_loop': Sound(-21, [swing], loop=True),
    'life_well': Sound(-19, [well]),
    'life_radio_loop': Sound(-19, [radio], loop=True, quality=3),
    'life_radio_click': Sound(-29, [click]),
    'life_gas_hiss_loop': Sound(-24, [leak], loop=True),
    'life_paper': Sound(-25, [lambda: ends(one(rec(463689, 4.1, 0.85, 1, 400, 14000, fade=(0.02, 0.2))), 0.01, 0.1)]),
    'life_cloth_flap': Sound(-21, [lambda a=a: ends(one(rec(80079, a, 1.5, 1, 110, 7000, fade=(0.05, 0.4))), 0.02, 0.3) for a in (8.45, 16.9, 21.9)]),
}
