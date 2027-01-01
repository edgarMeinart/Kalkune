"""The three bosses: a brute of 420 kg, a siren that weeps, a glutton. They are voices of animals and people, each on a made body below it."""
import numpy as np
from dead import bubbles, throat, under
from kit import RATE, Sound, add, band, clods, crack, curve, drive, echo, ends, fit, noise, one, rec, ring, rng, round_slow, seam, spread, thump, unit

ROAR, BEAST, BREATH, GROWL = 391552, 620563, 439280, 487513
STOMP, STEP, ROCKS, RUBBLE, HIT = 339439, 721601, 569745, 222521, 504626
WEEP, SOB, SCREAM, SHRIEK, PAIN, SHORT, LAST = 172738, 449439, 699908, 618111, 439518, 699909, 218193
BELLY, GURGLE, GROWLS, DRAIN, VOMIT, RETCH, SPLASH, WET = 547026, 696405, 452377, 476437, 672378, 232540, 370710, 338116


def glide(x, a, b):
    """The speed goes from `a` to `b`: a voice that rises or dies."""
    way = np.cumsum(np.linspace(a, b, int(len(x) * 2 / (a + b))))
    return np.interp(way[way < len(x) - 1], np.arange(len(x)), x)


def yard(x, more, wet=-11, roll=2.2):
    """The walls of the blocks give the sound back, later and duller."""
    early = [(0.075 * spread(0.2), 1.0), (0.14 * spread(0.2), 0.9), (0.26 * spread(0.2), 0.7), (0.41 * spread(0.2), 0.5)]
    return fit(echo(one(x), False, 2.4, roll, early, 1.8, wet), len(x) / RATE + more)


def chest(x, hz=17, low=-4):
    """A rib cage of a metre: the voice again one octave lower, and the flutter of its folds. The part from 120 to 400 Hz is there for small speakers."""
    s = len(x) / RATE
    deep = np.interp(np.arange(len(x)) * 0.5, np.arange(len(x)), x)
    # the lower voice follows the level of the real one
    level = np.sqrt(np.convolve(x * x, np.ones(2400) / 2400, 'same'))
    deep = throat(band(unit(deep), 45, 700), hz, 0.6) * one(level)
    return add(s, (0, 0, one(throat(x, hz * 1.7, 0.3))), (0, low, one(deep)), (0, low - 3, one(drive(one(band(deep, 60, 420)), 3))))


def voice(key, at, length, rate, to=None, lo=60, hi=9000, hz=17, low=-4, hard=1.8, fade=(0.02, 0.3)):
    x = rec(key, at, length, 1.0, lo, hi, fade=fade)
    return drive(one(chest(glide(x, rate, to or rate), hz, low)), hard)


def brute(rows, s, more=1.0, wet=-11):
    """`rows` = (s, dB, function)."""
    return lambda: ends(drive(one(yard(add(s, *((t, db, one(f())) for t, db, f in rows)), more, wet)), 1.3), 0.004, 0.5)


def weight(f, s=0.7, hard=1.0):
    """420 kg on asphalt: the blow in the ground, the slap of the sole, grit, and what lies near jumps."""
    def make():
        grit = clods(s, 26 if hard < 1.5 else 70, 0.02, 0.3 * hard, 700, 5200, 0.004)
        return add(s, (0, 0, one(thump(s, f * 2.3, f, 0.13 * hard, 0.002))), (0, -3, one(ring(s, [(f * 3.1, 1, 0.05), (f * 4.7, 0.7, 0.035), (f * 7.9, 0.4, 0.02)], 0.001))),
                   (0.002, -7, one(band(crack(0.12, 0.02), 250, 3500))), (0.02, -15, one(grit)))
    return make


def stone(key, at, length, rate, lo=60, hi=12000):
    return lambda: rec(key, at, length, rate, lo, hi, fade=(0.002, length * 0.4))


def step(i):
    f, key, at, rate = [(44, STOMP, 0.63, 0.8), (40, STOMP, 1.93, 0.76), (47, STEP, 0.45, 0.85), (42, HIT, 0.34, 0.72)][i]
    return lambda: ends(fit(echo(add(0.9, (0, 0, weight(f)()), (0, -4, one(stone(key, at, 0.4, rate, 90)())), (0.09, -17, one(stone(ROCKS, 0.4, 0.6, 1.0, 400)()))), False, 0.9, 0.8, [(0.04, 0.8), (0.09, 0.6)], 1.8, -14), 1.3), 0.001, 0.3)


def slam(i):
    """Both fists: the ground breaks, slabs fall back."""
    f, rubble, at = [(36, ROCKS, 0.36), (33, RUBBLE, 0.3), (38, ROCKS, 1.06)][i]
    return brute([(0, 1, weight(f, 1.2, 2.2)), (0.0, -3, stone(HIT, 0.34, 0.9, 0.62, 80)), (0.012, -4, stone(STEP, 0.45, 0.7, 0.7)), (0.05, -5, stone(rubble, at, 1.9, 0.8, 120)), (0.3, -12, stone(RUBBLE, 0.8, 2.2, 0.9, 300))], 2.6, 1.0, -13)


def charge(key, at, length, rates, gap):
    def make():
        rows = [(0, 0, lambda: voice(key, at, length, *rates, hz=21, hard=2.4))]
        rows += [(0.24 + gap * k * (1 - 0.012 * k), -4 + 0.3 * k, weight(46 + 3 * (k % 2), 0.45)) for k in range(8)]
        return brute(rows, 3.4, 0.9, -13)()
    return make


def brute_death():
    fall = [(0, 0, lambda: voice(ROAR, 46.96, 5.1, 0.95, 0.5, hz=14)), (0.4, -6, lambda: voice(BEAST, 59.44, 5.5, 0.8, 0.5)), (4.2, -10, lambda: bubbles(2.2, 60, 90, 500)),
            (5.1, -5, weight(44, 0.8, 1.3)), (6.9, 3, weight(32, 1.4, 2.6)), (6.9, -2, stone(HIT, 0.34, 0.9, 0.6)), (6.96, -6, stone(RUBBLE, 0.3, 2.4, 0.75, 120))]
    return brute(fall, 9.2, 0.8)()


# ---------------------------------------------------------------- the siren

def glass(x, much):
    """The voice shakes the air: a copy out of tune, and a tone that beats with it."""
    a, b = glide(x, 1.012, 1.006), glide(x, 0.992, 0.997)
    s = len(x) / RATE
    return add(s, (0, 0, x), (0.011, -5, a), (0.019, -6, b), (0.0, much, one(band(np.abs(x) ** 1.5 * np.sign(x), 2200, 7000))))


def scream(rows, s, low=-7):
    """`rows` = (s, dB, recording, at, length, rate, rate at the end)."""
    def make():
        x = add(s, *((t, db, one(glide(rec(k, at, n, 1.0, 180, 12000, fade=(0.006, 0.5)), a, b))) for t, db, k, at, n, a, b in rows))
        deep = np.interp(np.arange(len(x)) * 0.5, np.arange(len(x)), x) * one(np.sqrt(np.convolve(x * x, np.ones(2400) / 2400, 'same')))
        x = add(s, (0, 0, one(glass(one(x), -13))), (0, low, one(throat(band(deep, 110, 1600), 33, 0.7))))
        return ends(yard(drive(one(x), 1.7), 1.4, -9, 2.8), 0.003, 0.7)
    return make


def weep():
    s = 17.0
    a = unit(rec(WEEP, 7.0, 15.8, 0.86, 150, 9000))
    b = unit(throat(rec(WEEP, 7.0, 15.8, 0.84, 110, 5000), 23, 0.65))
    c = rec(SOB, 9.0, 9.0, 0.72, 150, 3500, back=True, fade=(2, 2))
    x = add(18.2, (0, 0, a), (0.05, -8, b), (5, -10, c))
    return seam(fit(echo(x, False, 2.4, 2.6, [(0.06, 0.8), (0.13, 0.7), (0.24, 0.5)], 1.4, -9), 18.2), s, 1.1)


# ---------------------------------------------------------------- the glutton

def belly(rows, s, wet=40, low=70):
    """160 litres that move: gas goes up through liquid, and the skin of the belly answers."""
    def make():
        x = add(s, *((t, db, one(glide(rec(k, at, n, 1.0, 40, 7500, fade=(0.03, 0.35)), a, b))) for t, db, k, at, n, a, b in rows))
        big = bubbles(s, wet, 70, 420)
        skin = one(band(under(x, noise(s, 30, 500)[:len(x)]), low * 0.8, low * 2.4))
        return ends(drive(one(add(s, (0, 0, one(x)), (0, -7, big), (0, -11, under(x, bubbles(s, wet * 2, 400, 1800))), (0, -6, skin))), 1.6), 0.01, 0.3)
    return make


def glutton_death():
    """It swells, it bursts, and it rains."""
    f = belly([(0, 0, BELLY, 2.55, 2.1, 0.7, 0.45), (0.3, -3, 449820, 0.3, 3.4, 0.9, 0.55), (2.0, -2, GURGLE, 1.0, 3.0, 0.7, 0.9)], 4.4, 120)
    rain = [(4.9 + 0.13 * k * spread(0.3), -13 - k * 0.7, one(rec(WET, 4.76, 0.5, 0.7 + 0.4 * rng().random(), 120, 9000, fade=(0.002, 0.2)))) for k in range(14)]
    x = add(8.0, (0, -3, f()), (4.3, 3, weight(38, 1.2, 2.2)()), (4.3, 1, one(rec(494688, 6.03, 1.5, 0.65, 60))), (4.33, 1, one(rec(SPLASH, 2.55, 1.2, 0.6))), (4.4, -4, one(rec(345985, 0.17, 3.2, 0.75, 100))), *rain)
    return ends(yard(drive(one(x), 1.4), 0.8, -13, 1.6), 0.02, 0.6)


SOUNDS = {
    'boss_brute_roar': Sound(-10.5, [brute([(0, 0, lambda: voice(ROAR, 10.41, 4.0, 0.85, 0.8)), (0.1, -6, lambda: voice(BEAST, 3.63, 3.2, 0.7))], 5.0),
                                     brute([(0, 0, lambda: voice(ROAR, 30.56, 3.6, 0.78, 0.72)), (0.05, -7, lambda: voice(BREATH, 20.0, 3.5, 0.6))], 5.0),
                                     brute([(0, 0, lambda: voice(ROAR, 55.4, 4.6, 0.9, 0.8)), (0.3, -5, lambda: voice(GROWL, 0.05, 2.0, 0.65))], 5.6)], peak=-2),
    'boss_brute_step': Sound(-16, [step(i) for i in range(4)], peak=-2),
    'boss_brute_charge': Sound(-12, [charge(BEAST, 7.29, 2.6, (0.75, 1.0), 0.34), charge(479380, 36.8, 2.6, (0.65, 0.85), 0.31)], peak=-2),
    'boss_brute_slam': Sound(-11.5, [slam(i) for i in range(3)], peak=-2),
    'boss_brute_hurt': Sound(-14, [brute([(0, 0, lambda k=k, at=at, n=n, a=a, b=b: voice(k, at, n, a, b, lo=70, hz=24, hard=2.4))], n / a + 0.1, 0.6, -14)
                                   for k, at, n, a, b in ((ROAR, 42.96, 0.8, 0.95, 0.85), (BEAST, 40.08, 1.1, 0.85, 0.75), (BEAST, 46.04, 0.9, 0.85, 0.8), (ROAR, 69.14, 1.2, 0.95, 0.75))]),
    'boss_brute_death': Sound(-11.5, [brute_death], peak=-2),
    'boss_siren_weep_loop': Sound(-18, [weep], loop=True),
    'boss_siren_scream': Sound(-11, [scream([(0, 0, SCREAM, 0.13, 3.6, 0.95, 1.05), (0, -4, SHRIEK, 0.16, 3.6, 1.0, 0.95)], 3.8),
                                     scream([(0, 0, 234046, 3.61, 2.75, 0.8, 0.95), (0.03, -5, SHRIEK, 0.4, 3.0, 1.12, 1.0)], 3.4),
                                     scream([(0, 0, PAIN, 17.44, 2.2, 0.9, 0.68), (0.02, -4, 673427, 0.95, 2.6, 0.9, 0.8)], 3.4)], peak=-2),
    'boss_siren_hurt': Sound(-15, [scream([(0, 0, PAIN, 16.2, 0.42, 0.9, 0.85)], 0.7), scream([(0, 0, SHORT, 1.53, 0.85, 1.1, 0.85)], 0.95), scream([(0, 0, PAIN, 33.05, 0.8, 0.95, 0.8)], 1.0)]),
    'boss_siren_death': Sound(-12, [scream([(0, 0, LAST, 0.37, 4.6, 1.0, 0.7), (0, -6, SHRIEK, 0.16, 4.0, 1.1, 0.5), (4.9, -7, WEEP, 23.3, 1.9, 0.8, 0.5)], 8.0, -5)], peak=-2),
    'boss_glutton_idle': Sound(-16, [belly([(0, 0, BELLY, 0.23, 1.6, 0.58, 0.55), (0, -4, GURGLE, 1.0, 2.6, 0.75, 0.7), (0.9, -5, DRAIN, 3.4, 1.5, 0.6, 0.6)], 3.6),
                                     belly([(0, 0, 142932, 0.4, 1.6, 0.7, 0.65), (0, -2, GROWLS, 3.0, 2.4, 0.7, 0.7)], 3.5, 60), belly([(0, 0, 734900, 0.55, 2.2, 0.75, 0.7), (0, -3, GURGLE, 6.0, 2.6, 0.7, 0.75)], 3.7, 30),
                                     belly([(0, 0, 672941, 0.2, 2.4, 0.6, 0.6), (0.8, -1, 868793, 14.1, 2.3, 0.7, 0.65)], 4.0, 70, 60)]),
    'boss_glutton_spit': Sound(-13, [belly([(0, 0, VOMIT, 4.25, 0.95, 0.62, 0.7), (0.7, 1, 676316, 0.13, 0.8, 0.75, 0.75)], 1.9, 50), belly([(0, 0, VOMIT, 11.32, 1.0, 0.58, 0.66), (0.9, 1, SPLASH, 2.55, 1.0, 0.7, 0.7)], 2.3, 50),
                                     belly([(0, 0, RETCH, 4.66, 0.8, 0.65, 0.7), (0.9, 1, WET, 21.49, 0.6, 0.65, 0.65)], 1.9, 50)]),
    'boss_glutton_hurt': Sound(-15, [belly([(0, 0, 445983, 0, 0.9, 0.62, 0.56)], 1.5, 24), belly([(0, 0, 463721, 0.15, 0.95, 0.6, 0.55), (0, -5, 142932, 0.4, 0.6, 0.8, 0.8)], 1.6, 24),
                                     belly([(0, 0, 77637, 0, 0.9, 0.67, 0.6), (0, -3, GROWLS, 9.0, 0.9, 0.75, 0.7)], 1.4, 24)]),
    'boss_glutton_death': Sound(-11.5, [glutton_death], peak=-2),
}
