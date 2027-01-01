"""The interface and the accents of the music: short, dry, of one family. All of them are made."""
import numpy as np
from kit import RATE, Sound, add, band, clods, curve, drive, echo, ends, fit, noise, one, rec, ring, rng, shaped, spread, thump, unit


def tick(f, body=0.0, s=0.09, air=-10):
    """A small key of a radio set: the click and its plate."""
    def make():
        rows = [(0, 0, ring(s, [(f, 1, 0.008), (f * 2.1, 0.6, 0.004), (f * 3.7, 0.35, 0.002)], 0.0004)), (0, air, noise(0.012, 2500, 12000) * np.exp(-np.arange(round(0.012 * RATE)) / 90))]
        if body:
            rows.append((0.001, -2, thump(0.07, body, body * 0.6, 0.016, 0.001)))
        return ends(add(s + 0.01, *rows), 0.0002, 0.02)
    return make


def struck(hits, s):
    def make():
        return ends(add(s, *((t, db, f()) for t, db, f in hits)), 0.0004, 0.08)
    return make


def plate(f, d=0.05, s=0.3):
    return lambda: ring(s, [(f, 1, d), (f * 2.01, 0.35, d * 0.7), (f * 2.74, 0.4, d * 0.5), (f * 5.1, 0.15, d * 0.25)], 0.0006)


def low_bell(f, s, d):
    """A rail that somebody strikes: the alarm of a village."""
    return ring(s, [(f, 1, d), (f * 1.34, 0.5, d * 0.8), (f * 2.02, 0.7, d * 0.55), (f * 2.77, 0.5, d * 0.4), (f * 4.13, 0.4, d * 0.22), (f * 6.4, 0.2, d * 0.1)], 0.0008)


def drum(f, s=1.6, d=0.3):
    return add(s, (0, 0, one(thump(s, f * 1.9, f, d, 0.003))), (0.001, -9, one(noise(0.2, 90, 900) * curve(0.2, (0, 0), (0.05, -12), (0.2, -50)))))


def strings(s, notes, rise, hi=1600):
    """Low strings that lean on a note: many bows, none of them in tune."""
    t = np.arange(round(s * RATE)) / RATE
    out = np.zeros(len(t))
    for f, a in notes:
        for _ in range(7):
            g = f * 2 ** (rng().normal(0, 7) / 1200)
            v = 2 * np.pi * g * t + 0.9 * np.sin(2 * np.pi * rng().uniform(4.6, 5.8) * t + rng().uniform(0, 6)) * g / 400
            out += a * sum(np.sin(k * v + rng().uniform(0, 6)) / k for k in range(1, 9))
    x = band(out, 50, hi) * (1 + 0.15 * noise(s, 3, 14))
    return one(x * np.interp(t, [0, rise, s * 0.6, s], [0, 1, 0.55, 0]) ** 1.3)


def hall(x, s, rt=2.4):
    return fit(echo(x, False, 2.6, rt, [(0.021, 0.8), (0.037, 0.7), (0.061, 0.5)], 1.6, -9), s)


def accent(n):
    """A wave breaks: a drum like a door, low strings, iron."""
    def make():
        s, f = 4.2, (55, 61.7, 51.9)[n]
        x = add(3.0, (0, 0, drum(f)), (0.02, -1, strings(2.9, [(f * 2, 1), (f * 2 * 1.06, 0.45), (f * 3, 0.5), (f * 4, 0.5)], 0.3, 2600)), (0.0, -13, low_bell((207, 185, 233)[n], 2.6, 0.7)), (0.28, -5, drum(f, 1.2, 0.2)))
        return ends(drive(one(hall(x, s)), 1.4), 0.001, 0.8)
    return make


def danger():
    """His own blood when the health is low: the breath of the music goes out of tune for a moment."""
    x = add(1.6, (0, 0, strings(1.6, [(110, 1), (116.5, 0.8), (165, 0.4)], 0.5, 1600)), (0.02, -7, drum(55, 1.2, 0.2)))
    return ends(hall(x, 2.6, 1.6), 0.01, 0.6)


def rescue():
    """Something is done: two open tones, no fanfare."""
    def horn(f, s, rise):
        t = np.arange(round(s * RATE)) / RATE
        v = 2 * np.pi * f * t + 0.05 * f / 5 * np.sin(2 * np.pi * 5 * t) * np.minimum(1, t / 0.6)
        grow = np.interp(t, [0, rise, s * 0.6, s], [0, 1, 0.8, 0])
        return sum(np.sin(k * v) * grow ** (1 + 0.35 * k) / k ** 1.1 for k in range(1, 8))
    x = add(2.6, (0, 0, one(horn(146.8, 1.5, 0.12))), (0.0, -5, one(horn(220, 1.5, 0.14))), (0.55, 0, one(horn(196, 2.0, 0.16))), (0.55, -4, one(horn(293.7, 2.0, 0.2))), (0.55, -9, drum(49, 1.2, 0.2)))
    return ends(hall(x, 4.0, 2.2), 0.005, 0.9)


SOUNDS = {
    'ui_click': Sound(-27, [tick(1750), tick(1830), tick(1690)], peak=-6),
    'ui_move': Sound(-34, [tick(2600, s=0.05, air=-14), tick(2720, s=0.05, air=-14)], peak=-12),
    'ui_open': Sound(-26, [struck([(0, -4, tick(1200, 190)), (0.045, 0, tick(1650, 240))], 0.16)], peak=-6),
    'ui_close': Sound(-27, [struck([(0, -3, tick(1600, 220)), (0.05, 0, tick(1080, 160))], 0.16)], peak=-6),
    'ui_hit': Sound(-25, [tick(2300, 420, 0.06, -6), tick(2380, 420, 0.06, -6), tick(2230, 420, 0.06, -6)], peak=-4),
    'ui_kill': Sound(-20.5, [struck([(0, 0, plate(f, 0.03, 0.2)), (0.055, -1, plate(f * 1.335, 0.045, 0.28)), (0, -2, lambda: thump(0.12, 180, 90, 0.03, 0.001))], 0.36) for f in (588, 600)], peak=-4),
    'music_accent': Sound(-15.5, [accent(i) for i in range(3)]),
    'music_danger': Sound(-20, [danger]),
    'music_done': Sound(-18, [rescue]),
}
