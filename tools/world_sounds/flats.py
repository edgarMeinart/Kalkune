"""The houses from inside: the doors by what they are made of, the switches, and the neighbours behind their walls: talk, steps over the
head, a tap, a door, a television. The game puts the wall over them (game/audio/ambience.gd), here each has its room."""
import numpy as np
from kit import RATE, Sound, add, band, best, clods, curve, drive, echo, ends, fit, hits, noise, one, rec, ring, rng, round_band, round_slow, seam, shaped, spread, thump, turned, unit
from life import radio

OLD, LIVING, CLOSE2, CLOSE3, CLOSE4, LATCH, STAIRS_DOOR = 451815, 583238, 873019, 873020, 873021, 872999, 434770
CREAK, CREAK2, CREAK3 = 460542, 475485, 813653
ROOM_DOOR, LOCK = 637482, 784468
SWITCH, SWITCHES = 163500, 701289
SQUEAK, TAP, TAP_OFF = 472753, 613664, 347941
ABOVE, ABOVE2, HALL_STEPS, HALL_DOOR = 210592, 451241, 888342, 368565


def room(x, more=0.5, rt=0.45, wet=-13):
    """A room with a carpet and a sideboard."""
    return fit(echo(one(x), False, 0.9, rt, [(0.006, 0.9), (0.011, 0.8), (0.019, 0.6)], 1.8, wet), len(x) / RATE + more)


def stairwell(x, more=1.6, wet=-8):
    """Concrete stairs over five floors: bare walls, a long and bright tail."""
    return fit(echo(one(x), False, 2.0, 1.7, [(0.012, 1.0), (0.021, 0.9), (0.034, 0.8), (0.055, 0.6)], 0.7, wet), len(x) / RATE + more)


def leaf(f, s=0.4):
    """A door leaf of wood that meets its frame: a board with some tones, no bell."""
    return add(s, (0, 0, one(thump(s, f * 1.5, f, 0.035, 0.001))), (0, -4, ring(s, [(f * 2.1, 1, 0.03), (f * 3.3, 0.7, 0.022), (f * 5.2, 0.5, 0.014), (f * 8.7, 0.3, 0.008)], 0.0008)))


def tongue(f=2300):
    """The latch falls into its plate."""
    return add(0.12, (0, 0, ring(0.09, [(f, 1, 0.008), (f * 1.62, 0.7, 0.006), (f * 2.5, 0.5, 0.004)], 0.0004)), (0, -5, one(noise(0.015, 1500, 11000) * np.exp(-np.arange(round(0.015 * RATE)) / 120))), (0.004, -7, one(thump(0.1, 420, 240, 0.012, 0.0008))))


def plate(f, s=1.3, d=0.3):
    """A door of steel sheet on a frame of angle iron."""
    return ring(s, [(f, 1, d), (f * 1.47, 0.8, d * 0.8), (f * 2.09, 0.7, d * 0.6), (f * 2.93, 0.6, d * 0.45), (f * 4.4, 0.4, d * 0.25), (f * 6.8, 0.25, d * 0.12)], 0.001)


def hinge(key, at, n, rate, lo=250):
    return one(rec(key, at, n, rate, lo, 7000, fade=(0.06, 0.25)))


def door(real, *more, place=room, out=0.3):
    """`real` = (recording, the time of its blow, s before it, length, rate); `more` = (s, dB, function) on the time of the take."""
    key, at, before, n, rate = real

    def make():
        hit = best(key, at)
        x = one(rec(key, max(0, hit - before), n, rate * spread(0.02), 45, 14000, fade=(0.01, 0.2)))
        rows = [(t, db, one(f())) for t, db, f in more]
        s = max(len(x) / RATE, *(t + len(y) / RATE for t, _, y in rows)) if rows else len(x) / RATE
        return ends(drive(one(place(add(s + 0.02, (0, 0, x), *rows))), 1.3), 0.002, out)
    return make


def switch(key, at, f, off=False):
    """A switch of the sixties: the rocker, the spring, and the box in the wall that answers."""
    def make():
        hit = best(key, at)
        x = one(rec(key, max(0, hit - 0.012), 0.16, 1, 200, 15000, fade=(0.001, 0.05)))
        box = ring(0.12, [(f, 1, 0.014), (f * 2.3, 0.6, 0.009), (f * 4.1, 0.3, 0.005)], 0.0006)
        return ends(room(add(0.2, (0, 0, x), (0.011, -5, box), (0.011, -6 if off else -9, one(thump(0.1, 260, 160, 0.014, 0.001)))), 0.25, 0.35, -19), 0.0005, 0.1)
    return make


def behind(key, at, n, rate=1.0, lo=90, hi=7000, rt=0.5, level=True):
    """What a neighbour does, in his room."""
    def make():
        x = rec(key, at, n, rate, lo, hi, fade=(0.03, 0.25))
        x = one(x)
        return ends(one(drive(room(x, 0.5, rt, -9), 1.6 if level else 1.0)), 0.01, 0.35)
    return make


def steps_above(at, n, heels):
    """Somebody walks over the head: the slab of the floor gives the blow, the heel a little of itself, a board creaks."""
    def make():
        x = one(rec(ABOVE, at, n, 1.0, 45, 900, fade=(0.02, 0.2)))
        body = one(band(drive(x, 5), 90, 520))      # what a small speaker can play of it
        boards = one(rec(264308, 0.1, 0.7, 0.9, 250, 3000, fade=(0.05, 0.3)))
        knock = [(0.1 + k * 0.7 * spread(0.05), -7, one(ring(0.12, [(190 * spread(0.1), 1, 0.02), (410, 0.5, 0.012)], 0.002))) for k in range(int(n / 0.7)) if heels]
        return ends(room(add(n, (0, 0, x), (0, -3, body), (n * 0.45, -15, boards), *knock), 0.4, 0.5, -12), 0.01, 0.3)
    return make


def tap(at, s):
    """A tap in the kitchen next door: the thread squeaks, the pipe sings with the water, and hits when it is shut."""
    def make():
        n = round(s * RATE)
        water = unit(rec(TAP, 1.0, min(5.0, s), 1, 200, 8000, fade=(0.1, 0.2)))
        water = fit(water, s) * np.interp(np.arange(n) / RATE, [0, 0.35, 0.8, s - 0.9, s - 0.45, s], [0, 0, 1, 0.9, 0, 0])
        sing = (ring(s, [(312, 1, 30), (627, 0.7, 30), (945, 0.3, 30)], 0.3) * round_slow(n, 6, 0.25) * np.interp(np.arange(n) / RATE, [0, 0.4, 1.0, s - 0.9, s - 0.5, s], [0, 0, 1, 0.8, 0, 0]))
        squeak = one(rec(SQUEAK, at, 0.35, 0.7, 500, 6000, fade=(0.02, 0.1)))
        hammer = add(0.5, (0, 0, one(thump(0.5, 130, 92, 0.05, 0.002))), (0, -3, ring(0.5, [(248, 1, 0.06), (540, 0.7, 0.04), (1130, 0.4, 0.02)])), (0.09, -8, ring(0.4, [(251, 1, 0.05), (544, 0.6, 0.03)])))
        return ends(room(add(s + 0.4, (0.05, -14, squeak), (0, 0, one(water)), (0, -7, one(sing)), (s - 0.85, -16, squeak), (s - 0.5, -4, hammer)), 0.3, 0.4, -12), 0.01, 0.2)
    return make


def neighbour_door(key, at, lock):
    """His door falls shut in the stair hall, then the key turns two times."""
    def make():
        hit = best(key, at)
        x = one(rec(key, max(0, hit - 0.1), 0.9, 0.9, 45, 9000, fade=(0.01, 0.3)))
        keys = one(rec(LOCK, 4.3, 1.5, 0.95, 400, 9000, fade=(0.02, 0.2)))
        rows = [(0, 0, x), (0.1, -2, leaf(88))] + ([(1.0, -13, keys), (1.35, -14, tongue(1700)), (1.95, -14, tongue(1650))] if lock else [])
        return ends(stairwell(add(2.9 if lock else 1.1, *rows), 1.3, -9), 0.004, 0.5)
    return make


def on_the_stairs(at, n, rate, door_at=None):
    """Somebody goes up in the stair hall, floors away."""
    def make():
        x = one(rec(HALL_STEPS, at, n, rate, 90, 7000, fade=(0.1, 0.5)))
        rows = [(0, 0, x)] + ([(door_at, -2, one(rec(HALL_DOOR, best(HALL_DOOR, 25.55) - 0.05, 1.2, 0.9, 60, 7000, fade=(0.01, 0.5))))] if door_at else [])
        return ends(stairwell(add(n / rate + 0.8, *rows), 1.2, -7), 0.03, 0.5)
    return make


def television():
    """A film behind the wall: voices that talk in turn, a bar of music under them, through the speaker of a box of wood."""
    s, rows, t = 22.0, [], 0.3
    for key, at, n, rate in ((688038, 71.0, 3.3, 1.0), (177411, 89.5, 3.2, 0.95), (688038, 79.0, 3.5, 1.02), (179776, 16.0, 3.3, 0.94), (177411, 89.5, 2.0, 1.04)):
        rows.append((t, rng().uniform(-2, 1), one(rec(key, at, n, rate, 140, 5500, fade=(0.05, 0.2)))))
        t += n / rate + rng().uniform(0.4, 1.3)
    n = round(s * RATE)
    talk = turned(add(s + 3, *rows), n)
    music = np.interp(np.arange(n) * 1.06 % n, np.arange(n), fit(radio(), s))
    hush = round_band(n, 300, 4000, 1, -3) * 0.05
    x = one(talk) * 1.0 + 0.16 * one(music) * np.where(np.abs(np.sin(np.pi * np.arange(n) / n)) > 0.2, 1, 1) + hush * 0.3
    x = band(np.concatenate([x[-RATE:], x, x[:RATE]]), 130, 4800)[RATE:-RATE]
    wet = turned(echo(x, True, 0.9, 0.45, [(0.006, 0.9), (0.014, 0.7)], 1.8), n)
    return drive(one(unit(x) + 0.4 * unit(wet)), 2.0)


def music():
    """A tape with a dance of the eighties, of our own: a kick, a bass, two chords of an organ and a small tune. The wall keeps the bass."""
    beat, bars = 60 / 118, 8
    s = bars * 4 * beat
    n, rows = round(s * RATE), []

    def tone(midi, length, bright, soft=0.006):
        f = 440 * 2 ** ((midi - 69) / 12)
        t = np.arange(round(length * RATE)) / RATE
        return one(sum(bright ** k / (k + 1) * np.sin(2 * np.pi * (k + 1) * f * d * t) for k in range(8) for d in (0.998, 1.003)) * np.minimum(1, t / soft) * np.minimum(1, (length - t) / 0.03))
    for b, (root, chord) in enumerate(((45, (57, 60, 64)), (45, (57, 60, 64)), (41, (57, 60, 65)), (41, (57, 60, 65)), (48, (55, 60, 64)), (48, (55, 60, 64)), (43, (55, 59, 62)), (40, (56, 59, 64)))):
        at = b * 4 * beat
        for k in range(4):
            rows += [(at + k * beat, 0, one(thump(0.3, 130, 52, 0.09, 0.002))), (at + (k + 0.5) * beat, -13, one(noise(0.05, 5000, 11000) * np.exp(-np.arange(round(0.05 * RATE)) / 500)))]
            if k % 2:
                rows.append((at + k * beat, -6, one(noise(0.16, 500, 6000) * np.exp(-np.arange(round(0.16 * RATE)) / 1700))))
            for h in range(2):
                rows.append((at + (k + h / 2) * beat, -4, tone(root + (12 if h else 0), beat * 0.45, 0.75)))
            for m in chord:
                rows.append((at + (k + 0.5) * beat, -13, tone(m, beat * 0.35, 0.6)))
    for at, m, length in ((0, 76, 1.5), (1.5, 74, 0.5), (2, 72, 2), (4, 69, 3), (8, 77, 1.5), (9.5, 76, 0.5), (10, 72, 2), (12, 69, 3), (16, 79, 1.5), (17.5, 77, 0.5), (18, 76, 2), (20, 72, 3), (24, 74, 1.5), (25.5, 71, 0.5), (26, 67, 2), (28, 68, 1), (29, 71, 1), (30, 76, 2)):
        rows.append((at * beat, -8, tone(m, length * beat * 0.95, 0.55, 0.02)))
    x = turned(add(s + 1, *rows), n)
    wet = turned(echo(x, True, 0.9, 0.5, [(0.006, 0.9), (0.014, 0.7)], 1.6), n)
    return drive(one(unit(x) + 0.35 * unit(wet)), 1.8)


def machine(key, at, s, lo, hi, rate=1.0):
    def make():
        x = rec(key, at, (s + 1.2) * rate, rate, lo, hi)
        return seam(fit(echo(x, False, 0.9, 0.4, [(0.006, 0.9), (0.014, 0.7)], 1.8, -10), s + 1.1), s, 1.0)
    return make


TALK = [(688038, 71.0, 3.3), (688038, 79.0, 3.5), (179776, 16.0, 3.5), (177411, 89.5, 3.5)]
SOUNDS = {
    # ---- a door of a room, of a flat, of a house or a cellar
    'door_open': Sound(-24, [door((LATCH, 0.3, 0.25, 0.7, 1.0), (0.22, -6, tongue), (0.3, -17, lambda: hinge(CREAK3, 0.5, 0.6, 1.1))), door((OLD, 3.65, 0.08, 0.6, 1.0), (0.07, -7, tongue)),
                             door((OLD, 19.3, 0.1, 0.7, 1.05), (0.09, -5, lambda: tongue(2050))), door((LATCH, 0.05, 0.03, 0.8, 0.9), (0.25, -9, lambda: tongue(2500)), (0.35, -20, lambda: hinge(CREAK2, 0.1, 0.5, 1.2)))]),
    'door_close': Sound(-20, [door((CLOSE2, 0.28, 0.12, 0.8, 1.0), (0.12, -4, lambda: leaf(96))), door((CLOSE3, 0.55, 0.12, 0.7, 1.0), (0.12, -3, lambda: leaf(108)), (0.17, -9, tongue)),
                              door((CLOSE4, 0.35, 0.2, 0.7, 1.0), (0.2, -4, lambda: leaf(90))), door((OLD, 7.75, 0.08, 0.7, 1.0), (0.08, -4, lambda: leaf(101)), (0.13, -8, lambda: tongue(2100)))]),
    'door_creak': Sound(-25, [lambda: ends(room(hinge(CREAK, 0, 1.9, 0.95), 0.4), 0.02, 0.3), lambda: ends(room(hinge(CREAK2, 0, 1.3, 0.85), 0.4), 0.02, 0.3), lambda: ends(room(hinge(CREAK3, 0.5, 1.25, 0.9), 0.4), 0.02, 0.3)]),
    'door_flat_open': Sound(-21, [door((LOCK, 2.45, 0.15, 0.5, 0.95), (0.14, -4, lambda: tongue(1500)), (0.2, -6, lambda: leaf(76)), (0.34, -14, lambda: hinge(CREAK2, 0.1, 0.8, 0.8)), place=stairwell),
                                  door((OLD, 28.05, 0.06, 0.6, 0.9), (0.05, -6, lambda: tongue(1620)), (0.3, -15, lambda: hinge(CREAK, 0.3, 0.9, 0.85)), place=stairwell)]),
    'door_flat_close': Sound(-16, [door((CLOSE2, 0.28, 0.12, 0.8, 0.82), (0.14, 0, lambda: leaf(70)), (0.2, -6, lambda: tongue(1500)), place=stairwell), door((OLD, 28.05, 0.1, 0.7, 0.85), (0.1, -1, lambda: leaf(74)), (0.16, -7, lambda: tongue(1600)), place=stairwell)]),
    'door_steel_open': Sound(-19, [door((STAIRS_DOOR, 2.2, 0.2, 0.7, 1.0), (0.15, -3, lambda: tongue(1150)), (0.17, -8, lambda: plate(118, 0.9, 0.12)), (0.3, -10, lambda: hinge(CREAK2, 0, 1.1, 0.7, 180)), place=stairwell),
                                   door((HALL_DOOR, 2.45, 0.08, 0.7, 0.9), (0.06, -6, lambda: tongue(1260)), (0.08, -8, lambda: plate(109, 0.9, 0.12)), (0.25, -9, lambda: hinge(CREAK, 0.2, 1.3, 0.7, 180)), place=stairwell)]),
    'door_steel_close': Sound(-13, [door((HALL_DOOR, 25.55, 0.08, 1.0, 0.85), (0.09, 0, lambda: thump(0.5, 120, 58, 0.09, 0.001)), (0.09, -4, lambda: plate(104)), (0.13, -8, lambda: tongue(1150)), place=stairwell, out=0.6),
                                    door((STAIRS_DOOR, 4.15, 0.08, 1.0, 1.0), (0.08, 0, lambda: thump(0.5, 130, 64, 0.08, 0.001)), (0.08, -3, lambda: plate(117)), (0.2, -9, lambda: plate(121, 0.8, 0.15)), place=stairwell, out=0.6)], peak=-2),
    'switch': Sound(-26, [switch(SWITCH, 0.35, 690), switch(SWITCH, 1.25, 720, True), switch(SWITCH, 2.5, 660), switch(SWITCHES, 0.9, 700, True)], peak=-5),
    # ---- the neighbours
    'flat_tv_loop': Sound(-17, [television], loop=True, quality=3),
    'flat_music_loop': Sound(-16, [music], loop=True, quality=3),
    'flat_vacuum_loop': Sound(-16, [machine(637928, 52.0, 11.0, 90, 6000)], loop=True, quality=3),
    'flat_wash_loop': Sound(-18, [machine(27166, 100.0, 11.0, 70, 5000)], loop=True, quality=3),
    'flat_talk': Sound(-16, [behind(*row) for row in TALK]),
    'flat_laugh': Sound(-16, [behind(15294, 0.6, 3.4), behind(337001, 0.2, 3.4), behind(319492, 7.9, 2.8)]),
    'flat_argue': Sound(-14, [behind(740207, 190.4, 3.8), behind(740207, 205.0, 3.8)]),
    'flat_baby': Sound(-15, [behind(803535, 1.45, 3.0, lo=250), behind(803535, 14.4, 1.8, lo=250), behind(442655, 4.4, 2.9, lo=250)]),
    'flat_dog': Sound(-14, [behind(105088, 0.75, 0.7), behind(105088, 7.5, 0.7), behind(105088, 13.9, 1.2)]),
    'flat_kids': Sound(-16, [behind(376394, 892.9, 3.2), behind(376394, 829.6, 2.3), behind(376394, 501.4, 2.8)]),
    'flat_dishes': Sound(-19, [behind(33986, 0.28, 0.6, hi=9000), behind(33986, 3.3, 0.5, hi=9000), behind(33986, 6.2, 1.15, hi=9000), behind(209009, 0, 0.9, hi=9000)]),
    'flat_flush': Sound(-19, [behind(404329, 0.3, 4.7)]),
    'flat_thump': Sound(-19, [behind(ABOVE2, 2.35, 0.6, lo=45, level=False), behind(ABOVE2, 8.15, 0.6, lo=45, level=False), steps_above(30.3, 2.9, False)]),
    'flat_cough': Sound(-18, [behind(266019, 0, 0.9), behind(743360, 0, 1.1)]),
    'flat_steps': Sound(-20, [steps_above(4.3, 4.2, True), steps_above(12.3, 5.0, False), steps_above(18.0, 4.6, True)]),
    'flat_tap': Sound(-19, [tap(0.45, 4.2), tap(3.2, 5.6), tap(5.7, 3.2)]),
    'flat_door': Sound(-17, [neighbour_door(CLOSE2, 0.28, True), neighbour_door(OLD, 28.05, False), neighbour_door(OLD, 7.75, True)]),
    'flat_stairs': Sound(-19, [on_the_stairs(5.4, 5.6, 1.0), on_the_stairs(21.2, 5.4, 1.05, 4.9), on_the_stairs(35.6, 5.2, 0.95)]),
}
