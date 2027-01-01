"""The shots. `near` = the gun in the hands or close by: the blow of the gas, the body, the crack, made hard and thick. A recording of a shot is
one needle of 1 ms and then almost nothing: at the same peak it is 12 dB quieter than the click of a bolt. So its course of loudness is
made new, and the recording gives the grain. `_mid` = 50 to 250 m: the blow is round and the country answers. `tail_*` = the answer of the
place for the own and the near shots. `mech_*` = the bolt of the own gun."""
import glob
import os

from kit import (CACHE, LIBRARY, Sound, add, band, best, crack, curve, drive, echo, ends, even, fit, noise, one, rec, ring, rng, shaped, spread, thump)

G = 'Prepared SFX Library/'
WALTHER, BERSA, COLT = G + 'Walther PPQ/X_39P.wav', G + 'Bersa/F_47P.wav', G + '1911/A_42P.wav'
AK, SKS_MID, AK_MID = G + 'AK-47/C_28P.wav', G + 'SKS/U_19P.wav', G + 'AK-47/C_31P.wav'
MOSIN, MOSIN_MID = G + 'Mosin Nagant/M_21P.wav', G + 'Mosin Nagant/M_26P.wav'
AR, AR_MID = G + 'AR-15/D_32P.wav', G + 'AR-15/D_24P.wav'
M45, M45_MID = G + 'Carl Gustav M45/G_31P.wav', G + 'Carl Gustav M45/G_20P.wav'
PPSH, PPSH_MID = G + 'PPSh/P_30P.wav', G + 'PPSh/P_16P.wav'
AK_T, MOSIN_T, AR_T, M45_T, PPSH_T = (0.59, 3.24, 6.00, 9.14), (1.01, 5.00, 9.14, 14.08), (0.67, 5.61), (0.28, 3.47, 6.69), (0.93, 4.35, 8.21, 11.39, 15.06)
MOSSBERG, MODEL12, NOVA = G + 'Mossberg/N_26P.wav', G + 'Model 12/K_17P.wav', G + 'Nova/O_17P.wav'
MOSSBERG_MID, MODEL12_MID, NOVA_MID = G + 'Mossberg/N_30P.wav', G + 'Model 12/K_22P.wav', G + 'Nova/O_21P.wav'
SPAS = 882375
FIFTY, FIFTY_MG = 82459, 239138
ROOM_AK, ROOM_AR, FOREST, FOREST_FAR = 812210, 815698, 734097, 734098


def near(key, at, s=0.5, falls=(0, -7, -17, -34), blow=(150, 55, 0.05, 2), snap=(0.0011, 1), low=-2, air=-9, bed=-6, hard=1.8, rate=1.0, hi=15000, other=None):
    """`falls` = dB at 0.02, 0.07, 0.16 s and at the end; `blow` = Hz, Hz, s, dB; `snap` = the length (s) and the dB of the shock."""
    def make():
        r = rate * spread(0.012)
        x = even(fit(rec(key, best(key, at) - 0.002, min(s, 0.45) * r, r, 75, hi, fade=(0.0005, 0.16)), s), 0.007)
        course = curve(s, (0, 0), (0.02, falls[0]), (0.07, falls[1] + rng().uniform(-1, 1)), (0.16, falls[2] + rng().uniform(-1.5, 1.5)), (s, falls[3]))
        rows = [(0, 0, x * course),
                (0.0008, blow[3], thump(min(s, 0.35), blow[0] * spread(0.06), blow[1] * spread(0.05), blow[2] * spread(0.1), 0.0015)),
                (0, snap[1], crack(0.05, snap[0])),
                (0.001, low, band(x, 90, 420) * course),
                # the gas that roars on: without it a hole is between the shot and the echo of the ground in the recording
                (0.001, bed, noise(s, 150, 2400, 1) * curve(s, (0, -4), (0.015, 0), (0.07, falls[1]), (0.16, falls[2] - 2), (s, falls[3] - 10))),
                (0.002, air, noise(s, 2500, 12000, 1) * curve(s, (0, 0), (0.03, -8), (0.12, -26), (s, -60)))]
        if other:      # a second microphone or gun under it
            k, t, db, q = other
            rows.append((0.0006, db, even(fit(rec(k, best(k, t) - 0.001, min(s, 0.4) * q, q, 60, 12000, fade=(0.0005, 0.16)), s), 0.01) * course))
        return ends(drive(one(add(s, *rows)), hard), 0.0002, 0.08)
    return make


def mid(key, at, s=1.6, rate=1.0, hi=6500, blow=(110, 55, 0.06, -3), falls=(-2, -9, -17, -30), wet=-7):
    """The same gun at 50 to 250 m: the needle is round, the ground and the houses answer."""
    def make():
        r = rate * spread(0.015)
        x = even(fit(rec(key, best(key, at) - 0.002, s * r, r, 45, hi), s), 0.02)
        course = curve(s, (0, 0), (0.03, falls[0]), (0.14, falls[1]), (0.45, falls[2]), (s, falls[3] - 12))
        dry = add(s, (0, 0, x * course), (0.001, blow[3], thump(0.5, *blow[:3], 0.004)), (0, -3, crack(0.05, 0.0016)))
        early = [(rng().uniform(0.05, 0.11), 0.8), (rng().uniform(0.14, 0.22), 0.6), (rng().uniform(0.26, 0.4), 0.4)]
        wet_ = one(echo(band(dry, 60, 3500)[:int(0.25 * 44100)], True, s, 1.5, early, 1.4))
        y = add(s, (0, 0, one(dry)), (0, wet, wet_))
        return ends(drive(one(y), 1.5), 0.0004, 0.25)
    return make


def far(key, at, s=1.9, rate=0.95, hi=1500, low=110, roll=1.9, double=False):
    """A shot a few hundred metres away: a dull blow, then the country rolls."""
    def make():
        r = rate * spread(0.03)
        x = even(fit(rec(key, best(key, at) - 0.004, 0.5 * r, r, 70, hi), 0.5), 0.03) * curve(0.5, (0, 0), (0.06, -4), (0.2, -14), (0.5, -40))
        dry = add(0.6, (0, 0, x), (0, 1, thump(0.5, low, 62, 0.08, 0.008)))
        if double:
            dry = add(0.9, (0, 0, dry), (0.19, -5, dry))
        early = [(rng().uniform(0.08, 0.2), 1.0), (rng().uniform(0.25, 0.45), 0.9), (rng().uniform(0.5, 0.8), 0.6)]
        wet = one(echo(dry, True, s, roll, early, 1.8))
        y = add(s, (0, 0, one(dry)), (0.02, -4, wet))
        return ends(band(y, 65, hi), 0.003, 0.5)
    return make


def tail(kind, n):
    """What the place answers, without the shot itself."""
    def make():
        if kind == 'room':      # plaster and concrete, some metres away: dense, bright, over in half a second
            src = [(ROOM_AK, 0.02, 0.16), (812211, 0.04, 0.16), (ROOM_AR, 1.0 + 0.03, 0.2), (ROOM_AK, 0.05, 0.14)][n]
            s, x = 0.9, rec(*src, lo=90, hi=9000)
            wet = echo(x, True, s, 0.55, [(0.006, 1), (0.011, 0.9), (0.017, 0.8), (0.027, 0.6)], 0.9)
            return ends(band(fit(wet, s), 110, 8000), 0.004, 0.2)
        if kind == 'yard':      # houses of five floors, 15 to 70 m away: single slaps, then a tail
            s, x = 1.9, even(rec(FOREST, 0.05 + 0.05 * n, 0.22, 1 + 0.05 * n, 80, 6000), 0.02)
            slaps = [(t * spread(0.12), g) for t, g in ((0.05, 1.3), (0.095, 1.5), (0.16, 1.1), (0.24, 0.9), (0.34, 0.6), (0.5, 0.35))]
            wet = echo(x, True, s, 1.35, slaps, 1.3)
            return ends(band(fit(wet, s), 90, 5200) * curve(s, (0, -4), (0.06, 0), (0.5, -5), (s, -26)), 0.02, 0.4)
        # open country: nothing at first, then the edge of the wood answers, and it rolls away
        s, x = 2.9, even(rec(FOREST, 0.15, 2.3, 0.9 + 0.05 * n, 60, 3800), 0.15)
        x = fit(x, s) * curve(s, (0, -18), (0.12, -7), (0.35, -1), (0.8, -4), (1.6, -15), (s, -42))
        wet = echo(rec(FOREST_FAR, 0, 0.3, 1, 70, 2200), True, s, 2.4, [(0.28 * spread(0.2), 1.2), (0.55 * spread(0.2), 1.0), (0.95, 0.6)], 2.2)
        return ends(add(s, (0, 0, one(x)), (0.05, -2, one(fit(wet, s)))), 0.05, 0.8)
    return make


def mech(key, back, fore, gap, rate, tone=None, lo=500):
    """The bolt goes back and comes home: two hits with the spring between them."""
    def make():
        a, b = (one(rec(key, best(key, t, 0.08) - 0.004, 0.07 * rate, rate, lo, 14000, raw=True)) for t in (back, fore))
        rows = [(0.006, -3, a), (0.006 + gap * spread(0.08), 0, b), (0.012, -24, noise(gap, 2000, 9000))]
        if tone:
            rows.append((0.006 + gap, -9, ring(0.09, [(tone, 1, 0.012), (tone * 1.83, 0.7, 0.008), (tone * 2.9, 0.5, 0.005)])))
        return ends(add(gap + 0.12, *rows), 0.001, 0.03)
    return make


def gl(at, rate):
    """A launcher of 40 mm: a hollow thud of a short wide pipe, hardly a crack."""
    def make():
        s = 0.55
        x = even(fit(rec(182792, best(182792, at) - 0.003, 0.3 * rate, rate, 50, 6000), s), 0.012) * curve(s, (0, 0), (0.05, -3), (0.14, -15), (s, -45))
        pipe = ring(s, [(168, 1, 0.045), (335, 0.55, 0.03), (512, 0.35, 0.02), (905, 0.15, 0.012)], 0.002)
        return ends(drive(one(add(s, (0, 0, x), (0, 5, thump(0.4, 140, 62, 0.06, 0.003)), (0, 8, pipe), (0.001, -8, noise(s, 900, 6000, 1) * curve(s, (0, 0), (0.06, -12), (s, -60))))), 1.7), 0.0004, 0.1)
    return make


PISTOL = dict(s=0.42, falls=(0, -10, -22, -40), blow=(230, 95, 0.020, -4), snap=(0.0008, 2), low=-4, air=-7, hard=1.8)
SMG = dict(s=0.36, falls=(0, -9, -21, -42), blow=(210, 90, 0.022, -3), snap=(0.0008, 1), low=-2, air=-9, hard=1.9)
SMALL = dict(s=0.44, falls=(0, -8, -19, -38), blow=(200, 80, 0.026, -3), snap=(0.0010, 3), low=-3, air=-6, hard=2.0)
MIDDLE = dict(s=0.5, falls=(0, -6, -16, -36), blow=(180, 70, 0.032, -2), snap=(0.0012, 2), low=0, air=-9, hard=2.1, hi=12000)
FULL = dict(s=0.62, falls=(0, -5, -14, -34), blow=(165, 62, 0.040, -1), snap=(0.0014, 3), low=1, air=-7, hard=2.2)
SHOTGUN = dict(s=0.7, falls=(0, -4, -12, -34), blow=(150, 56, 0.048, 0), snap=(0.0016, 0), low=3, air=-11, hard=2.3, hi=9000)
HEAVY = dict(s=0.8, falls=(0, -3, -10, -30), blow=(130, 48, 0.062, 1), snap=(0.0022, 4), low=3, air=-8, hard=2.5)


def w(base, **more):
    return {**base, **more}


SOUNDS = {
    'pistol': Sound(-16.5, [near(WALTHER, t, **PISTOL) for t in (1.39, 6.42, 10.64)] + [near(BERSA, t, **w(PISTOL, rate=0.96)) for t in (0.28, 4.35)]),
    'tt': Sound(-15.5, [near(PPSH, t, **w(PISTOL, snap=(0.0009, 4), air=-5, rate=1.05)) for t in PPSH_T]),
    'magnum': Sound(-14, [near(COLT, t, **w(MIDDLE, s=0.55, blow=(175, 66, 0.036, -1), other=(MOSIN, m, -7, 1.1))) for t, m in ((0.91, 1.01), (4.97, 5.0), (0.91, 9.14), (4.97, 14.08))]),
    'smg': Sound(-17, [near(M45, M45_T[i % 3], **w(SMG, rate=1 + 0.02 * (i // 3))) for i in range(5)]),
    'ppsh': Sound(-16, [near(PPSH, PPSH_T[i % 5], **w(SMG, snap=(0.0009, 3), air=-6, low=-1, rate=0.97)) for i in range(6)]),
    'ar': Sound(-15, [near(AR, AR_T[i % 2], **w(SMALL, other=(AK, AK_T[i % 4], -10, 1.12), rate=0.98 + 0.02 * (i % 3))) for i in range(5)]),
    'ak': Sound(-15, [near(AK, AK_T[i % 4], **w(SMALL, rate=1.06, other=(AR, AR_T[i % 2], -9, 1.0))) for i in range(6)]),
    'akm': Sound(-14, [near(AK, AK_T[i % 4], **w(MIDDLE, rate=0.96, other=(SKS_MID, (2.56, 7.96, 12.73)[i % 3], -8, 0.95))) for i in range(6)]),
    'sks': Sound(-14, [near(SKS_MID, (2.56, 7.96, 12.73)[i % 3], **w(MIDDLE, s=0.55, snap=(0.0012, 4), air=-7, other=(AK, AK_T[i % 4], -4, 0.92))) for i in range(5)]),
    'rifle': Sound(-13.3, [near(MOSIN, MOSIN_T[i % 4], **w(FULL, rate=1.0 + 0.02 * (i // 4))) for i in range(5)]),
    'mosin': Sound(-12.8, [near(MOSIN, MOSIN_T[i % 4], **w(FULL, s=0.75, blow=(158, 58, 0.046, 0), snap=(0.0015, 5), rate=0.95, other=(MOSIN_MID, (1.08, 6.05, 10.69)[i % 3], -6, 0.95))) for i in range(5)]),
    'dp27': Sound(-14, [near(MOSIN, MOSIN_T[i % 4], **w(FULL, s=0.5, falls=(0, -6, -17, -38), rate=0.9, air=-12, low=3, other=(AK, AK_T[i % 4], -7, 0.85))) for i in range(6)]),
    'toz34': Sound(-12.5, [near(k, t, **w(SHOTGUN, rate=r, other=(MOSIN, m, -8, 0.8))) for k, t, r, m in ((MODEL12, 0.90, 0.97, 1.01), (MODEL12, 7.05, 1.0, 5.0), (MOSSBERG, 0.75, 0.96, 9.14), (MOSSBERG, 4.55, 0.95, 14.08))]),
    'saiga12': Sound(-13.2, [near(k, t, **w(SHOTGUN, s=0.55, falls=(0, -5, -15, -38), air=-8, rate=r, other=(AK, AK_T[i % 4], -8, 0.9))) for i, (k, t, r) in
                             enumerate(((NOVA, 0.65, 1.03), (NOVA, 3.70, 1.0), (MOSSBERG, 7.90, 1.04), (NOVA, 0.65, 0.98), (NOVA, 3.70, 1.05)))]),
    'gl_shot': Sound(-16, [gl(5.55, 1), gl(3.25, 0.96), gl(10.05, 1.04), gl(11.5, 1)], peak=-5),
    'nsv': Sound(-11.8, [near(FIFTY, (1.55, 8.7)[i % 2], **w(HEAVY, s=0.7, rate=1.03 + 0.03 * (i % 3), other=(FIFTY_MG, (0.456, 1.736, 3.23)[i % 3], -3, 1.0))) for i in range(6)]),
    'kpvt': Sound(-11.3, [near(FIFTY, (1.55, 8.7)[i % 2], **w(HEAVY, rate=0.97 + 0.03 * (i % 3), other=(FIFTY_MG, (0.456, 1.736, 3.23)[i % 3], -1, 0.95))) for i in range(5)]),
    'broom': Sound(-13, [near(k, t, **w(SHOTGUN, rate=r)) for k, t, r in ((MOSSBERG, 0.75, 1.02), (MOSSBERG, 7.90, 1.0), (MODEL12, 0.90, 1.04), (NOVA, 3.70, 1.0), (MODEL12, 7.05, 1.03))]),
    # ---- 50 to 250 m
    'pistol_mid': Sound(-20, [mid(G + 'Walther PPQ/X_31P.wav', t, 1.3) for t in (1.03, 5.19)] + [mid(G + 'Bersa/F_41P.wav', t, 1.3) for t in (0.38, 4.75)]),
    'tt_mid': Sound(-19.5, [mid(PPSH_MID, t, 1.3) for t in (0.26, 5.22, 9.01, 12.97)]),
    'smg_mid': Sound(-20.5, [mid(M45_MID, t, 1.2) for t in (0.31, 2.22, 5.23)]),
    'magnum_mid': Sound(-18, [mid(G + '1911/A_34P.wav', t, 1.5, 0.95) for t in (1.51, 6.62)]),
    'ar_mid': Sound(-18.5, [mid(AR_MID, AR_T_MID, 1.5) for AR_T_MID in (0.51, 3.88)] + [mid(AR_MID, 0.51, 1.5, 0.95)]),
    'ak_mid': Sound(-18.5, [mid(AK_MID, t, 1.5, 1.06) for t in (0.28, 4.35)] + [mid(SKS_MID, t, 1.5, 1.08) for t in (2.56, 7.96, 12.73)]),
    'akm_mid': Sound(-17.5, [mid(AK_MID, t, 1.6, 0.95, 5500) for t in (0.28, 4.35)] + [mid(SKS_MID, t, 1.6, 0.96, 5500) for t in (2.56, 7.96, 12.73)]),
    'rifle_mid': Sound(-16.8, [mid(MOSIN_MID, t, 1.8, 0.98, 6500, (100, 50, 0.08, -1)) for t in (1.08, 6.05, 10.69)] + [mid(MOSIN_MID, 6.05, 1.8, 0.93, 6000, (100, 50, 0.08, -1))]),
    'shotgun_mid': Sound(-17, [mid(k, t, 1.7, 1, 4200, (95, 48, 0.09, 0)) for k, t in ((MOSSBERG_MID, 1.65), (MODEL12_MID, 0.80), (NOVA_MID, 0.40), (MODEL12_MID, 7.40))]),
    'gl_mid': Sound(-21, [mid(182792, t, 0.9, 1, 2500, (120, 62, 0.06, 2)) for t in (5.55, 10.05)]),
    'kpvt_mid': Sound(-14.8, [mid(FIFTY, t, 2.0, r, 6000, (90, 42, 0.11, 1), (-1, -7, -14, -26)) for t, r in ((1.55, 1), (8.7, 1), (1.55, 0.95))]),
    'broom_mid': Sound(-17.5, [mid(k, t, 1.7, 1, 4500, (95, 48, 0.09, 0)) for k, t in ((MOSSBERG_MID, 4.95), (NOVA_MID, 3.45), (MODEL12_MID, 7.40))]),
    # ---- far away; the first page plays 1, 2, 4 and 6
    'shot_far': Sound(-20.5, [far(MOSIN_MID, 1.08), far(SKS_MID, 2.56), far(AK_MID, 0.28, double=True), far(MOSIN_MID, 6.05, rate=0.9, roll=2.3), far(SKS_MID, 7.96, hi=1900), far(MOSIN_MID, 10.69, s=2.6, roll=2.6)]),
    'kpvt_far': Sound(-18, [far(FIFTY, 1.55, 2.6, 0.9, 1100, 82, 2.7), far(FIFTY, 8.7, 2.6, 0.95, 1100, 82, 2.5), far(FIFTY, 1.55, 2.8, 0.84, 900, 76, 3.0)]),
    # ---- the place answers
    'tail_room': Sound(-18, [tail('room', i) for i in range(4)]),
    'tail_yard': Sound(-20, [tail('yard', i) for i in range(4)]),
    'tail_field': Sound(-22, [tail('field', i) for i in range(4)]),
    # ---- the bolt of the own gun
    'mech_rifle': Sound(-25, [mech(675008, 0.3, 0.55, g, r, 1900) for g, r in ((0.052, 1.25), (0.055, 1.18), (0.05, 1.3), (0.054, 1.22))]),
    'mech_light': Sound(-26, [mech(854486, 0.12, 0.3, g, r, 2700, 700) for g, r in ((0.036, 1.3), (0.039, 1.2), (0.034, 1.36))]),
    'mech_heavy': Sound(-22, [mech(855598, 0.14, 0.42, g, r, 1250, 300) for g, r in ((0.06, 1.1), (0.064, 1.02), (0.058, 1.16))]),
}
