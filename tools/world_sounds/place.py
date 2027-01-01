"""The place by the hour and the weather: late October near Daugavpils. Bare trees, the real railway, a village in the evening, a house of
1970 by night, the rain on what it falls on."""
import numpy as np
from kit import RATE, Sound, add, band, clods, curve, echo, ends, fit, noise, one, rec, ring, rng, round_band, round_slow, seam, shaped, spread, trimmed, turned, unit
from engines import running
from steps import picks

BARE, LIGHT, CREAKS, CREAK2, CREAK3 = 719095, 637566, 554651, 95263, 683956
FREIGHT, HORNED, TRAIN = 239547, 633133, 841541
WALL_A, WALL_B, FLOOR, FLOOR2 = 683416, 590169, 257935, 264308
TIN, TIN2, PANE, GUTTER, DRIPS, CELLAR = 611424, 637780, 669486, 611425, 454335, 181249
ROOSTER, CROWS = 640561, 565911


def bare():
    """Wind in branches without leaves: no rush, a thin whistle that comes and goes, twigs that touch."""
    s, n = 20.0, 20 * RATE
    wind = seam(rec(BARE, 14, 23, 1, 170, 7000), s, 2.5)
    near = seam(rec(LIGHT, 20, 23, 1, 400, 9000), s, 2.5)
    thin = sum(round_band(n, f, f * 1.12, 4) * np.maximum(0, round_slow(n, 0.35, 0.8)) for f in (420, 610, 880))
    twigs = np.zeros(n + RATE)
    for _ in range(46):
        i = rng().integers(n)
        for k in range(rng().integers(1, 4)):
            b = ring(0.05, [(rng().uniform(900, 2600), 1, 0.004), (rng().uniform(2800, 5200), 0.5, 0.002)]) * rng().lognormal(-0.6, 0.7)
            j = i + int(k * rng().uniform(0.03, 0.09) * RATE)
            twigs[j:j + len(b)] += b[:len(twigs) - j]
    return unit(wind) + 0.7 * unit(near) + 0.16 * thin + 0.22 * unit(turned(twigs, n))


def creak(key, at, length, rate, lo=120, hi=5000, wood=0.0):
    """Two stems that rub, or a board that gives way."""
    def make():
        x = one(rec(key, at, length, rate, lo, hi, fade=(0.05, 0.3)))
        s = len(x) / RATE
        rows = [(0, 0, x)]
        if wood:
            rows.append((s * 0.3, -8, ring(0.25, [(wood, 1, 0.03), (wood * 2.3, 0.5, 0.018), (wood * 4.4, 0.25, 0.008)], 0.002)))
        return ends(add(s + 0.1, *rows), 0.02, 0.2)
    return make


def groan():
    """The frame of the house cools: dry grains that come faster, then slower. Each grain is wood that slips by a hair."""
    s = rng().uniform(0.9, 1.8)
    n = round((s + 0.4) * RATE)
    out, at, f = np.zeros(n + RATE), 0.03, rng().uniform(240, 430)
    while at < s:
        u = at / s
        hz = 26 + 95 * np.sin(np.pi * u) ** 1.5
        b = ring(0.05, [(f * (1 + 0.2 * u), 1, 0.007), (f * 2.7, 0.7, 0.004), (f * 6.1, 0.35, 0.002)], 0.0008) * (0.4 + 0.6 * np.sin(np.pi * u)) * rng().lognormal(0, 0.35)
        i = int(at * RATE)
        out[i:i + len(b)] += b
        at += spread(0.3) / hz
    return ends(fit(echo(one(out[:n]), False, 0.9, 0.7, [(0.007, 0.9), (0.013, 0.7), (0.022, 0.6)], 1.2, -9), s + 0.7), 0.01, 0.3)


def pipes():
    """Hot water comes into a cold riser: some knocks that run up through the floors."""
    s, f, t, rows = 2.4, rng().uniform(310, 470), 0.02, []
    for k in range(rng().integers(3, 7)):
        rows.append((t, -2.2 * k + rng().uniform(-2, 1), ring(0.6, [(f, 1, 0.09), (f * 2.83, 0.8, 0.06), (f * 5.5, 0.45, 0.03), (f * 9.1, 0.2, 0.012)], 0.0012)))
        t += rng().uniform(0.12, 0.34)
    return ends(fit(echo(add(s, *rows), False, 1.1, 0.9, [(0.009, 0.8), (0.019, 0.7), (0.033, 0.5)], 1.0, -8), s), 0.001, 0.5)


def steady_tone(kind):
    """What is left when nobody makes a sound: the fridge behind a wall, the riser, air in a shaft."""
    def make():
        n = 14 * RATE
        t = np.arange(n) / RATE
        def hum(f, a):
            f = round(f * n / RATE) * RATE / n
            return a * np.sin(2 * np.pi * f * t + rng().uniform(0, 6)) * round_slow(n, 0.4, 0.15)
        if kind == 'room':
            return unit(round_band(n, 70, 420, 1, -3)) + hum(100, 0.35) + hum(200, 0.16) + hum(300, 0.06) + 0.12 * round_band(n, 900, 5000, 1, -3) * round_slow(n, 0.3, 0.3)
        if kind == 'stair':      # five floors of concrete: the wind at the door below makes the shaft sing
            sing = sum(round_band(n, f, f * 1.05, 5) * np.maximum(0, round_slow(n, 0.25, 0.9)) * a for f, a in ((118, 1), (176, 0.7), (263, 0.4)))
            return 0.8 * unit(round_band(n, 90, 700, 1, -3)) * round_slow(n, 0.5, 0.25) + 0.7 * sing + hum(100, 0.2) + 0.1 * round_band(n, 1200, 4500, 1, -3)
        cellar = seam(rec(CELLAR, 20, 16, 1, 80, 6000), 14, 1.8)      # the cellar: water that drips somewhere, pipes
        return unit(cellar) + 0.5 * unit(round_band(n, 60, 260, 1, -3)) + hum(50, 0.2) + hum(150, 0.1)
    return make


def drop():
    """One drop into a puddle on concrete, in the echo of a cellar."""
    t = np.arange(round(0.09 * RATE)) / RATE
    f = rng().uniform(780, 1500)
    x = np.sin(2 * np.pi * f * (t + 3.5 * t * t)) * np.exp(-t / 0.016) * np.minimum(1, t / 0.001)
    x = add(0.2, (0, -9, ring(0.02, [(3800, 1, 0.002), (6100, 0.6, 0.001)])), (0.012, 0, one(x)), (0.07 * spread(0.3), -12, one(x)))
    return ends(fit(echo(x, False, 1.2, 1.1, [(0.011, 1), (0.019, 0.8), (0.034, 0.7)], 0.8, -5), 1.2), 0.001, 0.4)


def drops(n, count, lo, hi, tau, weight=0.6):
    """Single drops on something: `lo`, `hi` Hz = what it is."""
    out = np.zeros(n + RATE)
    size = int(6 * tau * RATE)
    t = np.arange(size) / RATE
    for _ in range(count):
        f = np.exp(rng().uniform(np.log(lo), np.log(hi)))
        i = rng().integers(n)
        out[i:i + size] += (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * 2.3 * f * t + 1)) * np.exp(-t / tau) * rng().lognormal(-0.5, weight)
    return unit(turned(out, n))


def rain_roof():
    """Rain on sheet metal above the head (sheds, garages, kiosks, a car): a drum of many small plates."""
    n = 12 * RATE
    real = seam(rec(TIN, 62, 14.5, 1, 160, 9000), 12, 2)
    return unit(real) + 0.55 * drops(n, 2600, 420, 2600, 0.006) + 0.35 * unit(round_band(n, 180, 900, 1)) * round_slow(n, 1.2, 0.12)


def rain_pane():
    """Rain on a window from inside: dull taps, some that run together."""
    n = 12 * RATE
    real = seam(rec(PANE, 40, 14.5, 1, 200, 7000), 12, 2)
    return unit(real) + 0.8 * drops(n, 520, 500, 1500, 0.005, 0.8) + 0.3 * unit(round_band(n, 200, 1400, 1, -3))


def rain_leaves():
    """Rain on the leaves that lie on the ground, and on grass: soft, dense, high."""
    n = 12 * RATE
    return 0.9 * unit(round_band(n, 900, 7000, 1, -2)) * round_slow(n, 2, 0.1) + 0.8 * drops(n, 5200, 900, 4200, 0.0022, 0.8) + 0.2 * drops(n, 300, 350, 900, 0.006, 0.9)


def gutter():
    """The downpipe at the corner of the house: a thin stream that falls into the bend."""
    n = 10 * RATE
    real = seam(rec(GUTTER, 40, 12.5, 1, 150, 9000), 10, 2)
    return unit(real) + 0.4 * drops(n, 420, 380, 1100, 0.012, 0.7)


def freight(n):
    """A long freight train on the line to Vilnius or Rīga, heard over the fields: the diesel of an M62 in front, then wagons of four axles
    over the joints of the rails."""
    def make():
        s = 26.0
        size = round(s * RATE)
        t = np.arange(size) / RATE
        bed = fit(rec(FREIGHT, 62 + 24 * n, s, 1, 55, 1400, fade=(3, 4)), s) * curve(s, (0, -26), (7, -4), (12, 0), (19, -3), (s, -28))
        growl = np.tile(running(720 + 40 * n, 12, 46, rec(146326, 10, 6, lo=45, hi=900), 0.2, 0.12, 0.004, 0.7, 3.0), 10)[:size] * curve(s, (0, -20), (4, -2), (7, 0), (12, -9), (18, -22), (s, -44))
        out, at, gap = np.zeros(size + RATE), 4.0, 0.0
        v = 13.5 + 2 * n      # m/s
        while at < s - 2:      # a wagon: two axles, 8.6 m, two axles, then the next one after 3.2 m; each of them meets the joint
            for d in (1.85, 8.0, 1.85, 3.0):
                f = rng().uniform(120, 190)
                b = ring(0.22, [(f, 1, 0.03), (f * 2.4, 0.8, 0.02), (f * 5.6, 0.5, 0.01), (f * 10.5, 0.25, 0.005)], 0.002) * rng().uniform(0.7, 1.2)
                i = int(at * RATE)
                if i < size:
                    out[i:i + len(b)] += b
                at += d / v
        clack = band(out[:size], 90, 1500) * curve(s, (0, -40), (5, -12), (11, 0), (18, -3), (s, -30))
        x = add(s, (0, 0, unit(bed)), (0, -1, unit(growl)), (0, -3, unit(clack)))
        wet = fit(echo(x, True, 1.9, 1.8, [(0.14, 0.9), (0.3, 0.8), (0.52, 0.6)], 1.8), s)
        return ends(band(one(x) + 0.5 * one(wet), 60, 1500), 1.5, 2.5)
    return make


def horn(n):
    """The horn of a Soviet locomotive ("tifon", 370 Hz with its strong upper tones) over some kilometres: long, or long and short."""
    def make():
        s = 6.5
        out = np.zeros(round(s * RATE))
        for at, length in (((0.0, 2.6),), ((0.0, 1.9), (2.3, 0.6)))[n]:
            m = round(length * RATE)
            u = np.arange(m) / RATE
            f = (371, 362)[n] * (1 - 0.03 * np.exp(-u / 0.05)) * (1 - 0.02 * np.clip((u - length + 0.15) / 0.15, 0, 1))
            v = 2 * np.pi * np.cumsum(f) / RATE
            x = sum(a * np.sin(k * v + k) for k, a in ((1, 1), (2, 0.8), (3, 0.55), (4, 0.3), (5, 0.18))) * (1 + 0.1 * band(rng().standard_normal(m), 10, 60) / 0.05 * 0.02)
            out[int(at * RATE):int(at * RATE) + m] += x * np.minimum(1, u / 0.09) * np.minimum(1, (length - u) / 0.14)
        dry = band(out, 200, 1500)
        wet = fit(echo(dry, True, 3.2, 3.0, [(0.21, 1), (0.43, 1), (0.74, 0.8), (1.1, 0.5)], 2.0), s)
        return ends(add(s, (0, 0, one(dry)), (0, 1, one(wet))), 0.05, 1.2)
    return make


def knock():
    """A sheet of a roof that the wind lifts and lets fall."""
    s, rows, t = 1.5, [], 0.02
    for k in range(rng().integers(2, 5)):
        f = rng().uniform(150, 260)
        rows.append((t, -3.5 * k + rng().uniform(-2, 2), ring(0.8, [(f, 1, 0.09), (f * 1.58, 0.9, 0.08), (f * 2.9, 0.7, 0.06), (f * 4.7, 0.5, 0.04), (f * 8.3, 0.35, 0.02), (f * 14, 0.2, 0.01)], 0.002)))
        t += rng().uniform(0.09, 0.35)
    return ends(add(s, *rows), 0.001, 0.5)


def woodpecker():
    """A great spotted woodpecker on a dry stem: 12 blows in 0.6 s, faster and weaker to the end."""
    s, rows, t = 1.4, [], 0.01
    f = rng().uniform(900, 1250)
    for k in range(rng().integers(11, 15)):
        rows.append((t, -0.55 * k, ring(0.06, [(f, 1, 0.006), (f * 1.9, 0.6, 0.004), (f * 3.3, 0.3, 0.002), (f * 0.45, 0.6, 0.008)], 0.0006)))
        t += 0.055 - 0.0012 * k
    return ends(fit(echo(add(0.9, *rows), False, 1.0, 0.9, [(0.05, 0.7), (0.11, 0.6), (0.19, 0.4)], 1.5, -10), s), 0.001, 0.4)


SOUNDS = {
    'wind_bare_loop': Sound(-17, [bare], loop=True, quality=3),
    'tree_creak': Sound(-19, [creak(CREAKS, 1.35, 1.5, 0.95), creak(CREAKS, 11.0, 1.4, 1.0), creak(CREAKS, 13.95, 1.7, 0.92), creak(CREAKS, 19.15, 1.5, 1.05), creak(CREAKS, 31.9, 1.6, 0.97), creak(CREAK3, 1.85, 1.0, 0.9)]),
    'metal_knock': Sound(-22, [knock] * 3),
    'woodpecker': Sound(-19, [woodpecker] * 2),
    'rooster_far': Sound(-19, [creak(ROOSTER, 21.5, 2.1, 1.0, 380, 4500), creak(ROOSTER, 21.5, 2.1, 0.93, 380, 4200)]),
    'house_creak': Sound(-24, [groan, groan, groan, groan, creak(WALL_A, 0.15, 1.1, 0.9, 120, 5000, 260), creak(FLOOR2, 1.1, 1.0, 0.85, 120, 4500, 210)]),
    'house_pipe': Sound(-26, [pipes] * 4),
    'room_tone_loop': Sound(-32, [steady_tone('room')], loop=True, quality=2, peak=-12),
    'stair_tone_loop': Sound(-29, [steady_tone('stair')], loop=True, quality=2, peak=-10),
    'cellar_tone_loop': Sound(-28, [steady_tone('cellar')], loop=True, quality=2, peak=-8),
    'cellar_drop': Sound(-25, [drop] * 5),
    'rain_roof_loop': Sound(-18, [rain_roof], loop=True, quality=3),
    'rain_pane_loop': Sound(-22, [rain_pane], loop=True, quality=3),
    'rain_leaves_loop': Sound(-20, [rain_leaves], loop=True, quality=3),
    'gutter_loop': Sound(-20, [gutter], loop=True, quality=3),
    'train_far': Sound(-17, [freight(0), freight(1)], quality=3),
    'train_horn': Sound(-17, [horn(0), horn(1)], quality=3),
}
