"""The blasts: a front that tears, the pressure, the body, and then what it threw up comes down. The old takes of one name were up to 13 dB apart."""
from kit import RATE, Sound, add, band, best, clods, crack, curve, drive, echo, ends, even, fit, noise, one, rec, ring, rng, shaped, spread, thump
from shell_sounds import field

TNT, SHOCK, GRENADE, DYNAMITE, FAR = 165808, 855247, 674893, 251401, 320788
FOREST, LONG, NEARBY, RUBBLE = 530163, 366086, 108641, 132929
EARTH, STONES, BRICKS = 353907, 569745, 77086


def drops(s, count, start, end, lo, hi, tau):
    """`clods` is white above its pitch: earth is dull."""
    return band(clods(s, count, start, end, lo, hi, tau), 0.7 * lo, hi)


def fall(s, start, kind):
    """What comes down after it: `kind` = earth, stone (asphalt, concrete, brick), or metal."""
    if kind == 'earth':
        rows = [(0, 0, drops(s, 380, start, s - 0.3, 150, 2400, 0.014)), (0, -1, drops(s, 60, start + 0.2, s - 0.6, 70, 260, 0.045)), (start, -4, shaped(rec(STONES, 0, 3.0, 0.75, 120), (0, -14), (0.6, 0), (2.8, -16)))]
    elif kind == 'stone':
        rows = [(0, 0, drops(s, 150, start, s - 0.3, 500, 4200, 0.007)), (start, 0, shaped(rec(BRICKS, 0, 2.2, 0.9, 120), (0, -14), (0.4, 0), (2.0, -14))), (start + 0.25, -2, shaped(rec(567249, 0.2, 2.6, 1, 150), (0, -16), (0.5, 0), (2.4, -16)))]
    else:
        rows = [(0, 0, drops(s, 90, start, s - 0.4, 900, 5200, 0.012))]
        for _ in range(9):
            f = rng().uniform(500, 1700)
            rows.append((rng().uniform(start, s - 0.7), rng().uniform(-2, 8), ring(0.5, [(f, 1, 0.06), (f * 1.53, 0.7, 0.05), (f * 2.71, 0.5, 0.03), (f * 4.1, 0.3, 0.015)], 0.001)))
    return one(add(s, *rows))


def blast(body, at, rate, s=3.8, push=(84, 34, 0.24), second=None, rain=('earth', 0.7), rain_db=-13, hard=2.0, tear=0.004, hi=9000):
    def make():
        x = even(fit(rec(body, max(0, best(body, at) - 0.004), 2.6 * rate, rate, 32, hi), s), 0.04)
        x = x * curve(s, (0, 1), (0.08, 0), (0.3, -6), (0.9, -16), (2.2, -32), (s, -60))
        rows = [(0, 0, x), (0, 5, crack(0.1, tear)), (0.002, 5, thump(1.3, *push)), (0.0, -3, band(noise(s, 40, 400, 1), 35, 400) * curve(s, (0, 0), (0.5, -9), (1.8, -26), (s, -60)))]
        if second:
            k, t, r, db = second
            rows.append((0.002, db, even(fit(rec(k, max(0, best(k, t) - 0.002), 1.6 * r, r, 45, 11000), s), 0.05) * curve(s, (0, 0), (0.2, -5), (0.8, -18), (1.6, -40), (s, -60))))
        y = drive(one(add(s, *rows)), hard)
        return ends(add(s, (0, 0, y), (0, rain_db, fall(s, rain[1] * spread(0.1), rain[0]))), 0.0004, 0.4)
    return make


def away(key, at, rate, s=4.4, tail=2.8, push=(58, 33, 0.32), hi=700):
    """300 m and more: a blow in the chest, then the country rolls. Nothing of it is below 35 Hz: no loudspeaker gives that back."""
    def make():
        x = even(fit(rec(key, max(0, best(key, at) - 0.01), 2.4 * rate, rate, 38, hi), s), 0.08) * curve(s, (0, 0), (0.25, -2), (1.0, -13), (2.4, -30), (s, -60))
        dry = add(s, (0, 0, x), (0, 3, thump(1.4, *push, 0.01)), (0.01, -5, band(noise(s, 90, hi, 1), 80, hi) * curve(s, (0, -3), (0.06, 0), (0.5, -12), (1.5, -32), (s, -60))))
        return ends(band(field(dry, s, tail, 420, 0.45), 36, hi + 200), 0.004, 0.7)
    return make


def gas(at, rate):
    """A bottle of propane bursts: sheet tears, a soft wide ball of fire, no hard front; the bottle and its valve come down."""
    def make():
        s = 3.6
        fire = noise(s, 60, 1400, 1) * curve(s, (0, -8), (0.07, 0), (0.4, -4), (1.1, -15), (2.0, -34), (s, -60)) * (1 + 0.3 * noise(s, 4, 16))
        sheet = ring(0.7, [(f * rate, a, d) for f, a, d in ((212, 1, 0.11), (385, 0.9, 0.09), (640, 0.7, 0.07), (1130, 0.5, 0.05), (2050, 0.35, 0.03))], 0.0008)
        x = even(fit(rec(DYNAMITE, at, 2.5, rate, 40, 4000), s), 0.05) * curve(s, (0, 0), (0.3, -7), (1.2, -24), (s, -60))
        y = drive(one(add(s, (0, 0, x), (0.004, 2, fire), (0, 6, sheet), (0, 1, crack(0.06, 0.002)), (0.01, 5, thump(1.2, 74, 36, 0.24, 0.012)))), 1.9)
        return ends(add(s, (0, 0, y), (0, -14, fall(s, 0.8, 'metal'))), 0.0006, 0.4)
    return make


def rain(kind, s=3.0):
    return lambda: ends(fall(s, 0.0, kind) * curve(s, (0, -8), (0.35, 0), (1.6, -8), (s, -26)), 0.03, 0.4)


SMALL = dict(s=3.0, push=(110, 46, 0.14), hard=1.9, tear=0.0028)
SOUNDS = {
    'explosion': Sound(-10.5, [blast(TNT, 2.165, 0.95, second=(SHOCK, 1.98, 1.0, -3)), blast(LONG, 0.1, 1.0, second=(TNT, 2.165, 1.1, -3), rain=('stone', 0.6)), blast(NEARBY, 0.2, 0.95, second=(SHOCK, 1.98, 0.9, -2)),
                               blast(FOREST, 0.2, 1.0, second=(TNT, 2.165, 1.0, -3), rain=('stone', 0.75)), blast(RUBBLE, 0.3, 0.95, second=(SHOCK, 1.98, 1.1, -2), rain=('stone', 0.65))]),
    'explosion_far': Sound(-15, [away(DYNAMITE, 0.06, 0.95), away(SHOCK, 1.98, 0.85), away(TNT, 2.165, 0.8), away(FAR, 6.2, 1.1), away(FOREST, 0.2, 0.8)]),
    'nade_blast': Sound(-11.5, [blast(GRENADE, 1.6, 1.0, second=(TNT, 2.165, 1.3, -5), **SMALL), blast(GRENADE, 0.03, 1.05, second=(SHOCK, 1.98, 1.25, -5), **SMALL), blast(TNT, 2.165, 1.28, second=(GRENADE, 1.6, 1.1, -3), **SMALL),
                                blast(SHOCK, 1.98, 1.3, second=(GRENADE, 0.03, 0.97, -2), **SMALL)]),
    'nade_blast_far': Sound(-16.5, [away(DYNAMITE, 0.06, 1.25, 3.2, 2.2, (78, 42, 0.2), 900), away(GRENADE, 1.6, 0.9, 3.2, 2.0, (78, 42, 0.2), 900), away(SHOCK, 1.98, 1.15, 3.2, 2.3, (74, 40, 0.22), 900)]),
    'gl_blast': Sound(-12.5, [blast(GRENADE, 1.6, 1.18, second=(SHOCK, 1.98, 1.5, -5), rain=('stone', 0.5), rain_db=-15, **{**SMALL, 's': 2.4, 'push': (125, 55, 0.1)}), blast(GRENADE, 0.03, 1.22, second=(TNT, 2.165, 1.5, -5), rain=('earth', 0.5), rain_db=-15, **{**SMALL, 's': 2.4, 'push': (125, 55, 0.1)}),
                              blast(SHOCK, 1.98, 1.5, second=(GRENADE, 1.6, 1.2, -2), rain=('stone', 0.5), rain_db=-15, **{**SMALL, 's': 2.4, 'push': (120, 52, 0.11)})]),
    'life_gas_blast': Sound(-10.8, [gas(0.05, 1.0), gas(0.05, 1.12)]),
    'dirt_rain': Sound(-22, [rain('earth')] * 4),
    'rubble_rain': Sound(-20, [rain('stone')] * 4),
    'metal_rain': Sound(-21, [rain('metal', 2.6)] * 3),
}
