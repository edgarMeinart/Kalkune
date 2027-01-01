"""The siege: the siren of the town, the call before it, the music of the wait and of the fight, and its turns. The music is made: low strings,
horns, drums and iron, in D minor. All pieces have one key, so one can begin over the other."""
import numpy as np
from kit import RATE, Sound, add, band, curve, drive, echo, ends, fit, noise, one, rec, ring, rng, round_band, round_slow, shaped, spread, thump, turned, unit
from signs import drum, hall, low_bell, strings

D2, F2, G2, A2, B2, C3, D3, E3, F3, A3, D4, F4, A4 = 73.42, 87.31, 98.0, 110.0, 116.54, 130.81, 146.83, 164.81, 174.61, 220.0, 293.66, 349.23, 440.0


def horns(s, notes, rise=0.25, bright=1.0, fall=0.5):
    """Three horns and a trombone for each note: the tone opens when they blow harder."""
    t = np.arange(round(s * RATE)) / RATE
    grow = np.interp(t, [0, rise, s - fall, s], [0, 1, 0.85, 0])
    out = np.zeros(len(t))
    for f, a in notes:
        for _ in range(3):
            g = f * 2 ** (rng().normal(0, 5) / 1200)
            v = 2 * np.pi * g * (t - 0.012 * np.exp(-t / 0.05)) + g / 900 * np.sin(2 * np.pi * rng().uniform(4.4, 5.4) * t + rng().uniform(0, 6)) * np.minimum(1, t)
            out += a * sum(np.sin(k * v + rng().uniform(0, 0.6)) * grow ** (1 + 0.45 * k / bright) / k ** 0.85 for k in range(1, 15))
    return one(out + 0.02 * np.std(out) * band(rng().standard_normal(len(t)), 800, 5000) * grow)


def bow(f, s=0.24, hi=2400):
    """A short stroke of the cellos."""
    t = np.arange(round(s * RATE)) / RATE
    x = sum(np.sin(k * 2 * np.pi * f * 2 ** (d / 1200) * t + rng().uniform(0, 6)) / k ** 0.9 for k in range(1, 14) for d in (-8, -2, 5, 9))
    return one(band(one(x) + 0.12 * noise(s, 500, 4000), 60, hi) * np.minimum(1, t / 0.012) * np.exp(-t / (s * 0.45)) * np.minimum(1, (s - t) / 0.02))


def tom(f, d=0.16):
    """A skin of half a metre with sticks: its wood is what a small speaker plays."""
    return add(0.7, (0, 0, one(thump(0.7, f * 1.6, f, d, 0.002))), (0, -5, ring(0.5, [(f * 2.3, 1, 0.07), (f * 3.6, 0.6, 0.045), (f * 5.3, 0.4, 0.03)], 0.001)), (0, -9, one(noise(0.06, 700, 4500) * np.exp(-np.arange(round(0.06 * RATE)) / 500))))


def iron(f):
    return ring(0.9, [(f, 1, 0.16), (f * 1.51, 0.7, 0.12), (f * 2.63, 0.6, 0.08), (f * 4.2, 0.5, 0.05), (f * 6.9, 0.3, 0.03)], 0.0006)


def rush(s):
    """Air that is pulled in before a blow."""
    x = noise(s, 400, 7000, 1)
    return one(x * np.linspace(0, 1, len(x)) ** 3)


def lean(x):
    """7 dB less below 80 Hz and 4 dB more from 300 to 3000 Hz: the horns and the skins lead, not the floor."""
    pad = np.concatenate([x[-RATE:], x, x[:RATE]])
    return (pad - 0.55 * band(pad, 15, 80, 2) + 0.6 * band(pad, 300, 3000, 1))[RATE:-RATE]


def piece(s, rows, rt=2.6, hard=1.3, out=1.2):
    return ends(drive(one(lean(hall(add(s - 0.6, *rows), s, rt))), hard), 0.002, out)


def yards(x, s, roll=3.0, wet=-7):
    """A loudspeaker on a mast, and the blocks that give it back one after the other."""
    early = [(0.12, 1.0), (0.23, 0.9), (0.38, 0.8), (0.61, 0.6), (0.94, 0.5)]
    return fit(echo(one(x), False, 3.2, roll, early, 1.5, wet), s)


def start():
    """Two sirens with a rotor, not in tune: they run up, hold and sink. Under them the low horns take the same tone."""
    s = 12.0
    t = np.arange(round(10.2 * RATE)) / RATE

    def rotor(top, late):
        f = top * np.interp(t, [0, late, late + 2.6, 7.2, 10.2], [0.3, 0.3, 1, 1, 0.42])
        v = 2 * np.pi * np.cumsum(f * (1 + 0.004 * np.sin(2 * np.pi * 6.1 * t))) / RATE
        level = np.interp(t, [0, late, late + 1.6, 8.0, 10.2], [0, 0, 1, 0.9, 0])
        return sum(np.sin(k * v + k) / k ** 0.8 for k in (1, 2, 3, 4, 5, 6)) * level
    real = one(rec(607382, 1.6, 11.2, 1.1, 120, 9000, fade=(0.3, 2.5)))
    x = add(10.3, (0, 0, real), (0, -7, one(band(rotor(466, 0), 250, 5000))), (0, -9, one(band(rotor(392, 0.7), 250, 4000))))
    low = add(10.3, (1.4, 0, horns(7.5, [(D2, 1), (D3, 0.7), (A2, 0.6)], 3.0, 0.9, 2.5)), (1.4, -3, drum(41, 1.8, 0.4)), (4.4, -5, drum(41, 1.8, 0.4)))
    return ends(drive(one(add(s, (0, 0, one(yards(x, s))), (0, -6, one(hall(low, s, 2.8))))), 1.3), 0.02, 1.5)


def warn():
    """The loudspeaker of the yard: the click of its relay, the voice that nobody understands any more, and its hum."""
    hum = 0.3 * sum(np.sin(2 * np.pi * 100 * k * np.arange(round(5.6 * RATE)) / RATE) / k for k in (1, 2, 3, 5)) * curve(5.6, (0, -40), (0.05, 0), (5.2, 0), (5.6, -40))
    call = one(rec(239498, 3.6, 5.1, 0.95, 350, 2800, fade=(0.1, 0.8)))
    call = drive(call, 3.0)
    click = ring(0.1, [(620, 1, 0.012), (1900, 0.7, 0.006)])
    x = add(5.7, (0, -6, click), (0.03, -14, one(hum)), (0.03, -16, one(rec(203255, 4.0, 5.5, 1, 300, 3500, fade=(0.02, 0.4)))), (0.35, 0, call), (5.5, -6, click))
    return ends(yards(band(x, 260, 4200), 7.6, 2.2, -8), 0.002, 1.2)


def wave(n):
    """A wave comes: the air is pulled in, the door of the hall falls, the horns stand on two notes that do not fit."""
    def make():
        root, clash = ((D2, E3 / 2 * 1.0), (B2 / 2, B2 * 1.06), (A2 / 2, B2))[n]
        rows = [(0, -9, rush(0.55)), (0.55, 1, drum(41, 2.0, 0.42)), (0.55, -3, tom(70)), (0.56, -2, horns(3.6, [(root, 1), (root * 2, 0.9), (clash * 2, 0.5), (root * 3, 0.5)], 0.09, 1.3, 2.2)),
                (0.6, -7, strings(3.8, [(root * 4, 1), (clash * 4, 0.6)], 0.2, 3800)), (0.55, -11, iron(311)), *[(1.3 + k * 0.1875, -9 + 0.7 * k, tom(62 + 8 * (k % 3))) for k in range(8)], (2.85, 0, drum(38, 2.0, 0.42)), (2.85, -9, iron(277))]
        return piece(5.8, rows)
    return make


def boss():
    """Something big: three blows with much room between them, and a step down in the basses each time."""
    rows = []
    for k, (at, f) in enumerate(((0.5, D2), (2.6, C3 / 2), (4.7, B2 / 2))):
        rows += [(at - 0.5, -12, rush(0.5)), (at, 2, drum(36, 2.4, 0.5)), (at, -3, tom(58)), (at, -1 + k * 0.5, horns(2.3 if k < 2 else 4.2, [(f, 1), (f * 1.5, 0.5), (f * 2, 0.9), (f * 2 * 1.0595, 0.5)], 0.06, 1.5, 1.4)), (at, -9, iron(233 - 20 * k)), (at + 0.1, -9, strings(2.4, [(f * 4, 1), (f * 4.24, 0.8)], 1.6, 4200))]
    return piece(10.2, rows, 3.2, 1.5, 2.0)


def first():
    """The first one is seen: one blow, and a tone that stays too long."""
    rows = [(0, 1, drum(41, 2.6, 0.6)), (0, -2, tom(82, 0.25)), (0.02, -10, low_bell(147, 4.0, 1.4)), (0.1, -3, strings(7.5, [(D2, 1), (D3, 1), (D3 * 1.0595, 0.6), (A3, 0.5), (A3 * 1.03, 0.3)], 2.5, 2600)), (1.2, -9, drum(41, 1.5, 0.3)), (1.55, -12, drum(41, 1.5, 0.3))]
    return piece(9.0, rows, 3.2, 1.2, 2.5)


def win():
    """The night is over: D minor opens into D major, the horns stand, a bell of the town far away."""
    Fs3, B3, G3 = 185.0, 246.94, 196.0
    chords = [(0, 2.0, [(D2, 1), (D3, 1), (F3, 0.8), (A3, 0.8)]), (1.9, 2.0, [(G2, 1), (G3, 1), (B3, 0.8), (D4, 0.8)]), (3.8, 2.0, [(A2, 1), (E3, 0.9), (A3, 0.9), (277.18, 0.8)]), (5.7, 5.0, [(D2, 1), (D3, 1), (Fs3, 1), (A3, 0.9), (D4, 0.9), (370.0, 0.5)])]
    rows = []
    for at, n, notes in chords:
        rows += [(at, 0, horns(n + 0.2, notes, 0.22, 0.9, 0.7 if n < 3 else 3.0)), (at, -4, strings(n + 0.5, [(2 * f, a) for f, a in notes[1:]], 0.6, 3600)), (at, -5, drum(49, 1.6, 0.3))]
    rows += [(5.2 + 0.11 * k, -14 + k * 1.5, tom(73, 0.2)) for k in range(5)]
    rows += [(5.7 + 1.5 * k, -12 - k, low_bell(f, 3.5, 1.3)) for k, f in enumerate((293.7, 220, 293.7))]
    return piece(12.0, rows, 2.8, 1.15, 2.5)


def lose():
    """The line is broken: the horns fall, the bell tolls, the strings go out of tune."""
    rows = [(0, 1, drum(36, 2.6, 0.5))]
    for k, (f, n) in enumerate(((A2, 1.9), (G2, 1.9), (F2, 1.9), (D2, 5.0))):
        rows += [(1.8 * k, -k * 0.7, horns(n + 0.2, [(f, 1), (f * 2, 0.9), (f * 2.3784, 0.5)], 0.2, 0.8, 0.9 if k < 3 else 3.5))]
    sink = strings(9.5, [(D3, 1), (F3, 0.7), (A3, 0.6)], 2.0, 2400)
    way = np.cumsum(np.linspace(1.0, 0.86, len(sink)))
    rows += [(1.0, -5, np.interp(way, np.arange(len(sink)), sink))] + [(at, -6, low_bell(147, 4.5, 1.8)) for at in (0.0, 3.6, 7.2)] + [(at, -4, drum(36, 2.0, 0.4)) for at in (5.4, 7.8, 8.3)]
    return piece(13.0, rows, 3.4, 1.2, 3.0)


def score(bars, bar, rows, rt, air):
    """A piece that goes round: what sounds over its end is added to its start."""
    n = round(bars * bar * RATE)
    x = turned(add(bars * bar + 7, *rows), n)
    wet = turned(echo(x, True, 3.0, rt, [(0.027, 0.8), (0.049, 0.7), (0.083, 0.5)], 1.6), n)
    return drive(one(lean(unit(x) + 10 ** (air / 20) * unit(wet))), 1.4)


def tension():
    """The wait, 48 s: a low D that breathes, a heart, strings that find no chord, sometimes iron far away."""
    bar, rows = 6.0, []
    for b, notes in enumerate(((D3, F3), (D3, E3), (D3, F3, A3), (C3, E3), (B2, D3), (B2, F3), (A2, E3), (A2, D3 * 0.9439))):
        at = b * bar
        rows += [(at, -5, strings(8.5, [(f, 1) for f in notes] + [(notes[-1] * 2 * 1.006, 0.35)], 3.5, 2000)), (at, -9 if b % 2 else -6, drum(41, 1.8, 0.35)), (at + 0.42, -11, drum(39, 1.5, 0.3))]
        rows += [(at + 3.0, -13, drum(41, 1.5, 0.3)), (at + 3.42, -15, drum(39, 1.5, 0.3))]
    rows += [(at, db, low_bell(f, 4.5, 1.3)) for at, db, f in ((10.5, -18, 220), (27.0, -17, 233), (40.5, -19, 208))]
    rows += [(at, -17, strings(5.0, [(1174.7, 1), (1244.5, 0.8)], 3.2, 5000)) for at in (19.0, 42.5)]
    n = round(48 * RATE)
    t = np.arange(n) / RATE
    breath = 1 + 0.35 * np.sin(2 * np.pi * t / 6)
    drone = sum(np.sin(2 * np.pi * round(D2 * k * d * 48) / 48 * t + k) / k ** 0.9 * (0.55 + 0.45 * np.sin(2 * np.pi * t * (k + 1) / 48 + k)) for k in range(1, 9) for d in (1, 1.004)) * breath
    return unit(score(8, bar, rows, 3.4, -5)) + 0.45 * unit(drone) + 0.05 * round_band(n, 300, 2500, 1, -3) * round_slow(n, 0.3, 0.3)


def battle():
    """The fight, 80 beats a minute, 16 bars: the cellos run in eighths, drums of skin and iron, the horns go D, B flat, G, A. The last bar turns."""
    beat, rows = 0.75, []
    roots = [D2, D2, D2, D2, B2 / 2, B2 / 2, F2, F2, G2, G2, B2 / 2, B2 / 2, A2, A2, A2, A2]
    for b, f in enumerate(roots):
        at, third = b * 4 * beat, 2 ** ((4 if f in (B2 / 2, F2, A2) else 3) / 12)
        for k in range(8):
            up = (2, 2, 4, 2, 2 * third, 2, 3, 2)[k]
            rows.append((at + k * beat / 2 + rng().uniform(0, 0.008), -7 + (2 if k in (0, 3, 6) else 0) + rng().uniform(-1, 1), bow(f * up)))
        for k, db, skin in ((0, 2, 41), (1.5, -3, 55), (2, 0, 44), (3, -2, 55), *(((3.5, -2, 62),) if b % 2 else ()), *(((2.5, -3, 62), (3.25, -3, 70), (3.75, 0, 62)) if b % 4 == 3 else ())):
            rows += [(at + k * beat, db, tom(skin * 1.4, 0.18)), (at + k * beat, db - 3, drum(skin, 1.0, 0.2))]
        rows += [(at + beat, -13, iron(311)), (at + 3 * beat, -11, iron(277))]
        if b % 2 == 0:
            rows.append((at, -6 if b < 8 else -4, horns(8 * beat * 0.95, [(f, 1), (2 * f, 0.8), (3 * f, 0.5), *(((4 * f, 0.5), (4 * f * third, 0.4)) if b >= 8 else ())], 0.5, 1.0, 1.2)))
            rows.append((at, -11, strings(8 * beat + 1.0, [(4 * f, 1), (4 * f * third, 0.8), (6 * f, 0.5)], 2.0, 4200)))
        if b % 4 == 3:
            rows.append((at + 3 * beat, -14, rush(beat)))
    return score(16, 4 * beat, rows, 2.0, -9)


def heart(f):
    return lambda: ends(add(0.95, (0, 0, drum(f, 0.5, 0.09)), (0, -6, ring(0.3, [(f * 2.4, 1, 0.05), (f * 3.7, 0.5, 0.03)], 0.004)), (0.33, -3, drum(f * 0.86, 0.5, 0.1)), (0.33, -10, ring(0.3, [(f * 2.1, 1, 0.05)], 0.004)), (0.0, -18, one(rec(688735, 1.24, 0.55, 0.8, 60, 900)))), 0.004, 0.2)


SOUNDS = {
    'siege_start': Sound(-13, [start]),
    'siege_warn': Sound(-16, [warn]),
    'siege_wave': Sound(-14, [wave(i) for i in range(3)], peak=-2),
    'siege_boss': Sound(-13, [boss], peak=-2),
    'siege_first': Sound(-15, [first]),
    'siege_win': Sound(-14, [win]),
    'siege_lose': Sound(-14, [lose]),
    'siege_tension_loop': Sound(-17, [tension], loop=True),
    'siege_battle_loop': Sound(-15, [battle], loop=True),
    'siege_heart': Sound(-18, [heart(52), heart(48)]),
}
