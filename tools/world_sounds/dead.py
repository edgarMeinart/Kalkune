"""The dead: the breath of one that stands behind you, groans that come over the fields, the voices of the maimed and of the screamer at rest."""
import numpy as np
from kit import RATE, Sound, add, band, curve, drive, echo, ends, fit, noise, one, rec, ring, rng, round_slow, shaped, spread, unit
from steps import picks

BREATH, SLOW, CREATURE, BEAST, GROAN, SOLO, SET = 426229, 323655, 467461, 844096, 245466, 157131, 847400


def throat(x, hz, depth):
    """The flutter of slack vocal cords: uneven, never a tone."""
    n = len(x)
    t = np.arange(n) / RATE
    phase = 2 * np.pi * hz * (t + 0.03 * np.sin(2 * np.pi * 1.7 * t + rng().uniform(0, 6)) + 0.008 * np.sin(2 * np.pi * 6.3 * t))
    return x * (1 - depth * (0.5 + 0.5 * np.sin(phase)) ** 1.5) * round_slow(n, 14, 0.18, 0.2)


def bubbles(s, count, lo=180, hi=900):
    """Liquid in the windpipe."""
    out = np.zeros(round(s * RATE) + RATE)
    for _ in range(count):
        d = rng().uniform(0.005, 0.018)
        t = np.arange(int(d * 4 * RATE)) / RATE
        f = np.exp(rng().uniform(np.log(lo), np.log(hi)))
        b = np.sin(2 * np.pi * f * (t + 2.2 * t * t)) * np.exp(-t / d) * np.minimum(1, t / 0.003)
        i = int(rng().uniform(0.05, 0.85) * s * RATE)
        out[i:i + len(b)] += b * rng().lognormal(-0.4, 0.5)
    return one(out[:round(s * RATE)])


def under(x, b):
    """`b` only where the voice `x` is."""
    e = np.sqrt(np.convolve(x * x, np.ones(1800) / 1800, 'same'))
    return b * one(e)[:len(b)]


def breath(key, at, length, rate, wet=14, hz=27, depth=0.55, shrill=False):
    """In, a catch, and out with a rattle, right at the ear."""
    def make():
        x = rec(key, at, length, rate, 110, 9000, fade=(0.05, 0.25))
        s = len(x) / RATE
        x = throat(x, hz * spread(0.15), depth)
        air = noise(s, 700 if not shrill else 1400, 6500, 1) * np.convolve(np.abs(x), np.ones(1500) / 1500, 'same')
        y = add(s, (0, 0, one(x)), (0, -6, one(air)), (0, -11, under(x, bubbles(s, 2 * wet))), (0, -9, one(throat(band(x, 60, 300), hz, 0.8))))
        return ends(drive(one(y), 1.5), 0.04, 0.2)
    return make


def groan(key, at, length, rate, roll=2.0, hi=1900):
    """One of them, 60 to 200 m away at night: the consonants are gone, the houses give it back."""
    def make():
        x = rec(key, at, length, rate * spread(0.03), 130, hi, fade=(0.08, 0.3))
        x = throat(x, 21 * spread(0.2), 0.25)
        s = len(x) / RATE + 1.4
        early = [(rng().uniform(0.06, 0.15), 0.9), (rng().uniform(0.18, 0.35), 0.8), (rng().uniform(0.4, 0.6), 0.5)]
        wet = one(fit(echo(x, True, 1.6, roll, early, 1.6), s))
        return ends(band(add(s, (0, 0, one(x)), (0.02, -3, wet)), 120, hi), 0.06, 0.6)
    return make


def torn(key, at, length, rate, wet):
    """A voice with half a throat."""
    def make():
        x = rec(key, at, length, rate, 90, 7000, fade=(0.02, 0.2))
        s = len(x) / RATE
        x = throat(x, 31 * spread(0.2), 0.65)
        return ends(drive(one(add(s, (0, 0, one(x)), (0, -10, under(x, bubbles(s, 2 * wet, 250, 1300))), (0, -14, one(noise(s, 1500, 8000, 1) * np.abs(unit(x)))))), 1.8), 0.01, 0.15)
    return make


SOUNDS = {
    'z_breath': Sound(-19, [breath(BREATH, 1.5, 1.3, 0.8), breath(BREATH, 4.25, 1.3, 0.74, 18), breath(BREATH, 7.0, 1.3, 0.85, 10, 31), breath(SLOW, 0.9, 2.6, 1.0, 16, 24),
                            breath(SLOW, 7.9, 3.0, 1.12, 20, 22), breath(SLOW, 15.9, 2.6, 1.05, 12, 29), breath(BEAST, 1.05, 1.5, 0.9, 12, 26)]),
    'z_far': Sound(-19, [groan(GROAN, 24.5, 1.9, 0.82), groan(GROAN, 27.3, 1.8, 0.78), groan(SOLO, 66.5, 2.4, 0.85), groan(SOLO, 99.2, 2.2, 0.8), groan(SOLO, 77.2, 2.2, 0.76, 2.4),
                         groan(SET, 7.5, 1.7, 0.72), groan(SET, 21.4, 1.4, 0.7), groan(SOLO, 88.2, 2.2, 0.88)]),
    'z_maimed': Sound(-15, [torn(SOLO, 63.2, 1.6, 0.92, 16), torn(SOLO, 71.0, 1.7, 0.88, 22), torn(SET, 23.1, 1.4, 0.86, 14), torn(GROAN, 12.0, 1.6, 0.9, 18), torn(SET, 10.35, 1.5, 0.84, 20)]),
}
