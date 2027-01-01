"""The steps by the ground, and the load of a soldier. The takes of one ground come from one recording where it has enough of them:
the same boots. `picks` finds the single steps by itself: clear starts with quiet before them."""
import numpy as np
from kit import RATE, Sound, add, curve, ends, even, fit, noise, one, rec, ring, rng, spread, thump

BOOTS_GRAVEL, BOOTS_MUD, BOOTS_TILE, BOOTS_LEAVES = 556002, 548384, 555868, 426616
_found = {}


def picks(key, n, start=0.0, end=None, lo=80, gap=0.3):
    """The times of the `n` strongest clear steps of a recording."""
    at = (key, n, start, end, lo)
    if at not in _found:
        x = rec(key, start, end and end - start, 1, lo, 12000, raw=True)
        h = RATE // 200
        e = np.sqrt(np.convolve(x * x, np.ones(4 * h) / (4 * h), 'same')[::h] + 1e-12)
        rise = np.array([e[i:i + 8].max() / (e[max(0, i - 24):max(1, i - 2)].max() + 1e-6) for i in range(len(e) - 8)])
        score = np.minimum(rise, 6) * np.array([e[i:i + 30].max() for i in range(len(e) - 8)]) ** 0.5
        out = []
        for i in np.argsort(-score):
            if all(abs(i - j) * h / RATE > gap for j in out) and i * h / RATE < len(x) / RATE - 0.45 and i > 4:
                out.append(i)
            if len(out) == n:
                break
        _found[at] = sorted(start + i * h / RATE for i in out)
    return _found[at]


def step(key, n, i, s=0.38, rate=1.0, lo=70, hi=12000, heel=(95, 0), flat=0.0, start=0.0, end=None, dust=None):
    """One step: the recording, and the weight of a man with a gun under it (`heel` = Hz, dB)."""
    def make():
        t = picks(key, n, start, end)[i]
        x = one(rec(key, max(0, t - 0.012), s * rate, rate * spread(0.02), lo, hi, raw=True))
        if flat:      # a recording with a needle at its start: its grain comes up
            x = one((1 - flat) * x + flat * one(even(x, 0.03) * curve(len(x) / RATE, (0, -8), (0.03, 0), (0.12, -5), (len(x) / RATE, -26))))
        hit = np.argmax(np.abs(x) > 0.3) / RATE      # the heel comes down at the first hard sound, not before it
        rows = [(0, 0, x), (max(0, hit - 0.002), heel[1] - 12, thump(0.16, heel[0] * spread(0.1), 52, 0.028, 0.004))]
        if dust:
            rows.append((0.02, dust, noise(0.2, 1800, 8000, 1) * curve(0.2, (0, -12), (0.03, 0), (0.2, -34))))
        return ends(add(s + 0.05, *rows), 0.004, 0.12)
    return make


def steps(loud, key, n, **how):
    return Sound(loud, [step(key, n, i, **how) for i in range(n)], peak=-3)


def gear(n, hard):
    """What hangs on him: the sling, two magazines in their pouch, cloth. `hard` = he runs."""
    def make():
        s = 0.34
        rows = [(0.01, -2, fit(rec(334219, 0.05 + 0.13 * (n % 4), 0.28, 1, 300, 7000), 0.28) * curve(0.28, (0, -20), (0.06, 0), (0.28, -30)))]
        for _ in range(4 if hard else 2):
            f = rng().uniform(1700, 3600)
            rows.append((rng().uniform(0.01, 0.2), rng().uniform(-9, -1) - (0 if hard else 5), ring(0.07, [(f, 1, 0.006), (f * 1.62, 0.7, 0.004), (f * 2.7, 0.4, 0.003)], 0.001)))
        for _ in range(2 if hard else 1):      # the magazines are heavy and in cloth: dull
            f = rng().uniform(380, 700)
            rows.append((rng().uniform(0.01, 0.12), 0, ring(0.08, [(f, 1, 0.012), (f * 2.2, 0.5, 0.007)], 0.002)))
        return ends(add(s, *rows), 0.003, 0.08)
    return make


SOUNDS = {
    'step_gravel': steps(-25, BOOTS_GRAVEL, 7, flat=0.5, heel=(85, -3), start=24, end=53),
    'step_mud': steps(-25, BOOTS_MUD, 6, s=0.45, heel=(75, -2), start=5),
    'step_tile': steps(-26, BOOTS_TILE, 7, lo=90, heel=(110, -4), start=17, end=36),
    'step_leaves': steps(-25, BOOTS_LEAVES, 7, s=0.45, lo=160, heel=(80, -5), flat=0.3),
    'step_dirt': steps(-26, 853198, 6, s=0.36, heel=(80, 0), flat=0.4, start=4),
    'step_soft': Sound(-28, [step(509534, 6, i, lo=45, hi=5000, heel=(85, 1), flat=0.3, dust=-17) for i in range(6)], peak=-4),
    'gear_walk': Sound(-34, [gear(i, False) for i in range(5)], peak=-6),
    'gear_run': Sound(-30, [gear(i, True) for i in range(6)], peak=-5),
}
