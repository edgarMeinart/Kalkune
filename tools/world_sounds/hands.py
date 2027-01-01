"""The hands at the new guns and at the mounted gun: bolts, rounds, drums, pans, the break of a shotgun. All of them are far quieter than the shot."""
from kit import Sound, add, best, clods, curve, ends, fit, noise, one, rec, ring, rng, shaped, spread, thump

MOSIN, LOADING, AK, BELT, BARRETT, BREAK, HULLS = 370345, 508249, 674742, 881369, 855598, 108794, 693508


def hit(key, at, length=0.16, rate=1.0, lo=150, hi=14000, before=0.01):
    return one(rec(key, max(0, best(key, at, 0.06) - before), length * rate, rate, lo, hi, raw=True, fade=(0.002, 0.03)))


def parts(s, *rows):
    """`rows` = (s, dB, function that gives a hit)."""
    def make():
        return ends(add(s, *((t * spread(0.06), db, one(f())) for t, db, f in rows)), 0.002, 0.06)
    return make


def metal(f, d=0.03, s=0.25):
    return lambda: ring(s, [(f * spread(0.03), 1, d), (f * 1.47, 0.7, d * 0.8), (f * 2.34, 0.6, d * 0.6), (f * 3.9, 0.35, d * 0.35), (f * 5.8, 0.2, d * 0.2)])


def slide(s, lo=900, hi=7000):
    return lambda: noise(s, lo, hi, 1) * curve(s, (0, -18), (s * 0.3, -3), (s * 0.85, 0), (s, -20))


def H(at, rate=1.0, length=0.16, lo=150, key=MOSIN):
    return lambda: hit(key, at, length, rate, lo)


def tin(f=420, d=0.05):
    """A drum or a pan of thin sheet with rounds in it."""
    def make():
        x = ring(0.3, [(f * spread(0.03), 1, d), (f * 1.71, 0.8, d * 0.8), (f * 2.63, 0.6, d * 0.6), (f * 4.2, 0.3, d * 0.3)], 0.001)
        return add(0.3, (0, 0, x), (0.01, -7, one(clods(0.28, 14, 0, 0.16, 1800, 5000, 0.004))))
    return make


def hull():
    """An empty case of a shotgun: plastic with a brass foot, it bounces and rolls."""
    s, t, rows, db = 0.75, 0.0, [], 0
    while t < 0.55 and db > -24:
        f = rng().uniform(650, 950)
        rows.append((t, db, ring(0.06, [(f, 1, 0.007), (f * 2.3, 0.5, 0.004), (rng().uniform(3800, 5600), 0.45, 0.006)], 0.0008)))
        t += 0.16 * 10 ** (db / 40) * spread(0.3)
        db -= rng().uniform(3, 6)
    rows.append((0.2, -24, noise(0.4, 700, 4000, 1) * curve(0.4, (0, -10), (0.1, 0), (0.4, -30))))
    return ends(add(s, *rows), 0.0006, 0.1)


def case():
    """A case of 12.7 mm and its link: brass of 11 cm rings low and long."""
    s, t, rows, db = 1.1, 0.0, [], 0
    f = rng().uniform(1450, 1750)
    while t < 0.8 and db > -26:
        rows.append((t, db, ring(0.4, [(f, 1, 0.07), (f * 2.76 * spread(0.01), 0.7, 0.045), (f * 5.4 * spread(0.01), 0.35, 0.02), (f * 0.42, 0.35, 0.01)], 0.0006)))
        t += 0.24 * 10 ** (db / 40) * spread(0.25)
        db -= rng().uniform(4, 7)
    rows.append((rng().uniform(0.12, 0.3), -9, ring(0.12, [(2900, 1, 0.012), (4700, 0.8, 0.008), (7100, 0.4, 0.005)])))
    return ends(add(s, *rows), 0.0006, 0.15)


def hiss():
    """A hot barrel in damp air: it ticks and hisses."""
    s = 2.6
    x = noise(s, 2500, 11000, 1) * curve(s, (0, -14), (0.25, 0), (1.2, -8), (s, -34))
    return ends(add(s, (0, 0, x / 3), *((rng().uniform(0.1, 2.3), rng().uniform(-14, -3), ring(0.05, [(rng().uniform(2400, 5200), 1, 0.006), (rng().uniform(6000, 9000), 0.5, 0.003)])) for _ in range(9))), 0.05, 0.5)


def pintle():
    """The cradle turns on its pin: grease, a little play, sand in the ring. A loop."""
    from kit import RATE, round_band, round_slow, turned, unit
    import numpy as np
    n = 3 * RATE
    out = np.zeros(n + RATE)
    for _ in range(26):
        i = rng().integers(n)
        b = ring(0.1, [(rng().uniform(600, 1300), 1, 0.01), (rng().uniform(1900, 3100), 0.6, 0.006)], 0.002) * rng().lognormal(-0.5, 0.5)
        out[i:i + len(b)] += b
    return unit(round_band(n, 220, 1500, 1)) * round_slow(n, 7, 0.3, 0.2) + 0.3 * round_band(n, 2200, 7000) * round_slow(n, 11, 0.5, 0) + 0.45 * unit(turned(out, n))


CLICKS = (0.10, 0.35, 0.75, 1.15, 1.80, 2.20, 2.50, 2.85, 5.75, 6.05, 6.40, 6.70)      # of MOSIN: up, back, forward, down, and again

SOUNDS = {
    'mosin_bolt_open': Sound(-24, [parts(0.42, (0.0, -3, H(u)), (0.13, 0, H(b)), (0.05, -19, slide(0.1))) for u, b in ((0.10, 0.35), (1.80, 2.20), (5.75, 6.05))]),
    'mosin_bolt_close': Sound(-24, [parts(0.42, (0.02, -2, H(f)), (0.0, -19, slide(0.1)), (0.17, 0, H(d))) for f, d in ((0.75, 1.15), (2.50, 2.85), (6.40, 6.70))]),
    'round_in': Sound(-27, [parts(0.3, (0.0, 0, H(t, 1, 0.2, 200, LOADING)), (0.07, -9, metal(1900, 0.008, 0.08))) for t in (8.60, 11.90, 13.15, 16.35)]),
    'clip_in': Sound(-25, [parts(0.62, (0.0, -4, metal(1500, 0.01, 0.1)), (0.10, -3, H(t, 1.1, 0.2, 200, LOADING)), (0.17, -3, H(t, 1.2, 0.2, 200, LOADING)), (0.24, 0, H(t, 1.0, 0.25, 200, LOADING)), (0.40, -6, metal(2300, 0.012, 0.12)))
                            for t in (8.60, 13.15)]),
    'gun_break_open': Sound(-24, [parts(0.55, (0.0, -4, H(0.35, 1.2)), (0.07, 0, lambda: hit(BREAK, 0.1, 0.35, 0.92, 90)), (0.2, -12, metal(760, 0.02, 0.15))), parts(0.55, (0.0, -3, H(2.2, 1.2)), (0.08, 0, lambda: hit(BREAK, 0.1, 0.35, 1.0, 90)))]),
    'gun_break_close': Sound(-21, [parts(0.45, (0.0, 0, lambda: hit(BREAK, 0.1, 0.4, r, 70)), (0.012, -4, metal(980, 0.018, 0.15)), (0.05, -9, H(1.15, 1.1))) for r in (1.05, 1.15)]),
    'hull_out': Sound(-26, [parts(0.35, (0.0, 0, H(2.2, 1.4, 0.12, 400)), (0.05, -3, lambda: ring(0.08, [(720, 1, 0.01), (1700, 0.5, 0.005)])), (0.09, -12, slide(0.12))) for _ in range(2)]),
    'hull_in': Sound(-27, [parts(0.32, (0.0, -14, slide(0.12, 600, 5000)), (0.11, 0, lambda: ring(0.1, [(540, 1, 0.011), (1320, 0.6, 0.006), (3300, 0.4, 0.004)])), (0.115, -3, H(t, 1.1, 0.1, 300, LOADING))) for t in (8.60, 11.90, 16.35)]),
    'drum_out': Sound(-23, [parts(0.6, (0.0, -5, H(0.10, 1.1)), (0.09, 0, lambda: hit(AK, 0.25, 0.4, 0.88)), (0.12, -3, tin(440)))]),
    'drum_in': Sound(-22, [parts(0.6, (0.0, -9, tin(470)), (0.15, 0, lambda: hit(AK, 1.1, 0.4, 0.85)), (0.155, -2, tin(430)), (0.3, -7, H(1.15, 1.1))), parts(0.55, (0.0, -8, tin(455)), (0.13, 0, lambda: hit(AK, 1.1, 0.4, 0.9)), (0.14, -2, tin(415)))]),
    'pan_out': Sound(-22, [parts(0.75, (0.0, -4, H(2.5, 0.9)), (0.12, 0, tin(300, 0.085)), (0.16, -14, slide(0.2, 500, 4000)))]),
    'pan_in': Sound(-21, [parts(0.8, (0.0, -6, tin(330, 0.07)), (0.14, -13, slide(0.16, 500, 4000)), (0.3, 0, tin(280, 0.08)), (0.305, -2, H(0.75, 0.9)), (0.46, -8, H(1.15, 1.0)))]),
    'gl_turn': Sound(-26, [parts(0.4, (0.0, -3, H(0.35, 1.3, 0.1, 300)), (0.05, -8, H(0.75, 1.4, 0.1, 300)), (0.1, -7, H(0.75, 1.5, 0.1, 300)), (0.16, 0, metal(820, 0.022, 0.16))), parts(0.4, (0.0, -2, H(2.2, 1.3, 0.1, 300)), (0.06, -7, H(2.5, 1.4, 0.1, 300)), (0.15, 0, metal(870, 0.022, 0.16)))]),
    'gl_round_in': Sound(-24, [parts(0.4, (0.0, -11, slide(0.14, 400, 3500)), (0.14, 0, lambda: ring(0.16, [(310, 1, 0.025), (690, 0.7, 0.016), (1500, 0.4, 0.008)], 0.001)), (0.145, -4, H(t, 0.85, 0.15, 200, LOADING))) for t in (8.60, 13.15, 11.90)]),
    'shell_hull': Sound(-30, [hull] * 4),
    # ---- the mounted gun: the belt, the cover and the bolt are those of the KPVT, a little quicker (belt_rate)
    'hmg_grab': Sound(-25, [parts(0.5, (0.0, -4, lambda: rec(334219, 0.1, 0.3, 1, 200, 7000)), (0.12, 0, metal(560, 0.03, 0.2)), (0.2, -7, metal(830, 0.02, 0.15)))]),
    'hmg_leave': Sound(-26, [parts(0.5, (0.0, 0, metal(520, 0.03, 0.2)), (0.1, -3, lambda: rec(334219, 0.3, 0.3, 1, 200, 7000)), (0.19, -8, metal(700, 0.02, 0.15)))]),
    'hmg_case': Sound(-26, [case] * 5),
    'hmg_hiss': Sound(-32, [hiss] * 2, peak=-8),
    'hmg_turn_loop': Sound(-24, [pintle], loop=True),
}
