"""The engines of the vehicles. No free recording of these engines stands still at one speed, and a loop of an engine that changes its speed
sounds like a gearbox that hunts. So an engine is made: a row of ignitions at an exact speed, each one a little different, with the
order of its cylinders; then it gets the spectrum of a recording of an engine of its kind. rpm of the files: `RPM`, the same numbers
stand in game/vehicles/vehicle_kind.gd."""
import numpy as np
from kit import RATE, Sound, add, band, curve, drive, ends, like, noise, one, rec, ring, rng, round_band, round_slow, shaped, turned, unit

ZETOR = 621062
UAZ, V8, PICKUP, OLD = 324131, 432508, 772826, 380759

RPM = {'tractor': (700, 1300, 2000), 'vaz': (850, 2400, 4600), 'uaz': (750, 1900, 3300), 'gaz': (600, 1600, 2800)}


def burst(f0, hard, seconds=0.09):
    """One ignition in the pipe: the blow, the resonances of the exhaust, the air."""
    t = np.arange(round(seconds * RATE)) / RATE
    r = rng()
    out = sum(a * np.sin(2 * np.pi * f0 * k * t * (1 + 0.15 * np.exp(-t / 0.006)) + p) * np.exp(-t / d)
              for k, a, d, p in ((1, 1, 0.022, 0), (2.02, 0.7, 0.016, 0.8), (3.1, 0.45, 0.011, 1.9), (5.3, 0.3, 0.007, 0.3), (9.1, 0.18, 0.004, 1.1)))
    return out + hard * 0.5 * r.standard_normal(len(t)) * np.exp(-t / 0.004) * (1 - np.exp(-t / 0.0006))


def running(rpm, cylinders, f0, model, hard=0.4, uneven=0.1, wander=0.004, much=0.85, seconds=4.0, firing=None, extra=None):
    """A loop of whole engine cycles (2 turns). `firing` = the gaps between the ignitions of one cycle (a V8 with two planes is uneven)."""
    cycle = 120 / rpm
    cycles = max(2, round(seconds / cycle))
    n = round(cycles * cycle * RATE)
    gaps = np.array(firing or [1] * cylinders, float)
    at = np.cumsum(gaps) / gaps.sum()
    strong = 1 + uneven * rng().standard_normal(cylinders)      # each cylinder has its own force: that is the beat of an engine
    kinds = [burst(f0 * (1 + 0.03 * rng().standard_normal()), hard) for _ in range(12)]
    drift = round_band(cycles * 64, 1, 30)[:cycles] if cycles > 8 else rng().standard_normal(cycles)
    out = np.zeros(n + RATE)
    for c in range(cycles):
        for k in range(cylinders):
            i = int(((c + at[k] + wander * rng().standard_normal()) / cycles) * n) % n
            kind = kinds[rng().integers(12)]
            out[i:i + len(kind)] += kind * strong[k] * (1 + 0.12 * uneven * drift[c] + 0.5 * uneven * rng().standard_normal())
    x = unit(turned(out, n))
    if extra is not None:
        x = unit(x + extra(n, rpm))
    return like(x, model, much)


def whine(teeth, level):
    """A gear or a fan: some tones at a multiple of the speed of the engine."""
    def make(n, rpm):
        t = np.arange(n) / RATE
        out = 0
        for k, a in ((teeth, 1), (2 * teeth, 0.4), (teeth * 1.5, 0.35)):
            f = round(k * rpm / 60 * n / RATE) * RATE / n
            out = out + a * np.sin(2 * np.pi * f * t + rng().uniform(0, 6))
        return level * unit(out) * round_slow(n, 9, 0.2) + 0.6 * level * round_band(n, 900, 5000, 1, -2) * round_slow(n, rpm / 30, 0.25)
    return make


def clatter(level):
    """The valves and the injectors of an old diesel: small hits, 4 in a turn."""
    def make(n, rpm):
        out = np.zeros(n + RATE)
        count = round(n / RATE * rpm / 60 * 4)
        hits = [ring(0.03, [(1700 * s, 1, 0.003), (3100 * s, 0.8, 0.002), (5200 * s, 0.5, 0.0015)]) for s in (0.9, 1, 1.07, 1.15)]
        for k in range(count):
            i = int((k + 0.06 * rng().standard_normal()) * n / count) % n
            h = hits[k % 4]
            out[i:i + len(h)] += h * (0.7 + 0.5 * rng().random())
        return level * unit(turned(out, n)) + 0.25 * level * round_band(n, 1500, 7000, 1)
    return make


def diesel(i):
    at = [(ZETOR, 37, 6), (ZETOR, 24, 6), (ZETOR, 9, 5)][i]
    return lambda: running(RPM['tractor'][i], 4, (68, 82, 96)[i], rec(at[0], at[1], at[2], lo=50), 0.9, 0.16, 0.006, 0.8, extra=clatter((0.5, 0.38, 0.3)[i]))


def vaz(i):
    at = [(OLD, 12, 5), (411881, 4, 2.5), (411881, 7.5, 1.5)][i]
    return lambda: running(RPM['vaz'][i], 4, (88, 120, 165)[i], rec(at[0], at[1], at[2], hi=9000), 0.35, (0.14, 0.07, 0.05)[i], (0.007, 0.003, 0.002)[i], 0.65, extra=whine(11, (0.25, 0.3, 0.4)[i]))


def uaz(i):
    at = [(UAZ, 70, 6), (UAZ, 30, 6), (UAZ, 9, 4)][i]
    return lambda: running(RPM['uaz'][i], 4, (70, 92, 120)[i], rec(464646, 5.0, 2.5, lo=60), 0.5, (0.2, 0.1, 0.07)[i], (0.008, 0.004, 0.003)[i], 0.6, extra=whine(8, (0.3, 0.45, 0.6)[i])) \
        + 0.25 * np.resize(rec(*at, lo=40, hi=800), _length('uaz', i))


def _length(kind, i):
    cycle = 120 / RPM[kind][i]
    return round(max(2, round(4.0 / cycle)) * cycle * RATE)


def gaz(i):
    # a V8 with a crank of two planes: each side of the pipes gets its blows at uneven times
    fire = [1.0, 0.72, 1.28, 1.0, 1.0, 1.28, 0.72, 1.0]
    at = [(PICKUP, 60, 8), (V8, 33, 6), (V8, 66, 6)][i]
    return lambda: running(RPM['gaz'][i], 8, (58, 76, 98)[i], rec(at[0], at[1], at[2], lo=60, hi=7000), 0.45, (0.22, 0.14, 0.1)[i], (0.008, 0.005, 0.003)[i], 0.65, firing=fire, extra=whine(6, (0.2, 0.32, 0.45)[i]))


def starts(kind, cylinders, f0, crank_rpm, crank, model, heavy=1.0, hard=0.5):
    """The starter turns the engine, the first ignitions miss, it catches, runs up and comes down to the idle: it ends there."""
    def make():
        idle = RPM[kind][0]
        s = crank + 1.9
        n = round(s * RATE)
        t = np.arange(n) / RATE
        press = crank_rpm / 60 * cylinders / 2      # compressions a second: the starter slows at each one
        drag = 0.5 + 0.5 * np.cos(2 * np.pi * press * t)
        whirr = np.zeros(n)
        turn = np.cumsum(crank_rpm / 60 * (1 - 0.16 * drag)) / RATE
        for k, a in ((9 * 11, 1.0), (9 * 22, 0.5), (9 * 5.5, 0.6), (9 * 33, 0.25)):
            whirr += a * np.sin(2 * np.pi * k / 6 * turn)
        whirr = unit(whirr + 0.5 * noise(s, 500, 4000, 1)) * (0.45 + 0.55 * (1 - drag))
        whirr *= np.interp(t, [0, 0.03, crank, crank + 0.12], [0, 1, 1, 0])
        out = 0.55 * whirr + 0.5 * heavy * unit(band(drag, 2, 90)) * np.interp(t, [0, crank, crank + 0.05], [1, 1, 0])
        at, run = crank * 0.55, np.zeros(n + RATE)
        while at < s:
            if at < crank:
                rpm, level = crank_rpm * 1.15, 0.9 * (rng().random() < 0.45)
            else:
                u = at - crank
                rpm = idle * (1 + 1.3 * min(1, u / 0.35) * np.exp(-max(0, u - 0.45) / 0.35))
                level = 1.3 * np.exp(-u / 0.5) + 0.75
            b = burst(f0 * (1 + 0.04 * rng().standard_normal()), hard)
            i = int(at * RATE)
            run[i:i + len(b)] += b * level * (1 + 0.15 * rng().standard_normal())
            at += 120 / (rpm * cylinders) * (1 + 0.03 * rng().standard_normal())
        out += 1.1 * run[:n] / (np.std(run[int(crank * RATE):n]) + 1e-9)
        click = ring(0.05, [(900, 1, 0.006), (2300, 0.7, 0.004), (4200, 0.4, 0.002)])
        out = add(s, (0, 0, like(out, rec(*model), 0.5)), (0.0, 4, click))
        return ends(out, 0.002, 0.45)
    return make


def stops(kind, cylinders, f0, model):
    """The last turns: slower and slower, one blow back, the body settles."""
    def make():
        s, run = 1.7, np.zeros(5 * RATE)
        at, rpm = 0.0, RPM[kind][0]
        while rpm > 90:
            b = burst(f0 * (0.8 + 0.2 * rpm / RPM[kind][0]), 0.4)
            i = int(at * RATE)
            run[i:i + len(b)] += b * (rpm / RPM[kind][0]) ** 0.7 * (1 + 0.2 * rng().standard_normal())
            at += 120 / (rpm * cylinders)
            rpm *= 0.94
        x = like(run[:round(s * RATE)], rec(*model), 0.5)
        return ends(add(s, (0, 0, x), (at, -3, shaped(noise(0.25, 40, 200), (0, 0), (0.25, -40))), (at + 0.06, -8, ring(0.3, [(310, 1, 0.05), (820, 0.5, 0.03)]))), 0.02, 0.2)
    return make


def door(opens, key, at, length, rate, rattle, boom):
    """A door of thin sheet: the latch, the leaf, the glass that rattles in it."""
    def make():
        x = rec(key, at, length, rate, 50, 14000, raw=True)
        x = one(x)
        rows = [(0.01, 0, x)]
        for k in range(rattle):
            rows.append((0.05 + 0.035 * k + 0.01 * rng().random(), -13 - 3 * k, ring(0.06, [(1250, 1, 0.008), (2650, 0.8, 0.006), (4700, 0.4, 0.004)])))
        if boom:
            rows.append((0.012, -3, ring(0.25, [(boom, 1, 0.06), (boom * 1.7, 0.6, 0.04), (boom * 2.9, 0.3, 0.03)], 0.003)))
        return ends(add(length / rate + 0.3, *rows), 0.002, 0.08)
    return make


def horn(tones, seconds=1.5, rasp=3.0, hi=5000):
    """An electric horn: a plate of steel that strikes its magnet, so its tones are full of edges. It is a loop: whole turns."""
    def make():
        n = round(seconds * RATE)
        t = np.arange(n) / RATE
        out = 0
        for f, a in tones:
            f = round(f * seconds) / seconds
            w = np.sin(2 * np.pi * f * t)
            out = out + a * np.tanh(rasp * (w + 0.35 * np.sin(4 * np.pi * f * t + 1) + 0.2))
        return band(np.tile(out - out.mean(), 3), 180, hi)[n:2 * n] + 0.02 * round_band(n, 800, 4000)
    return make


def rattle():
    """The boards and the chains of an empty flatbed on a bad road."""
    n = 6 * RATE
    out = np.zeros(n + RATE)
    for _ in range(95):
        i = rng().integers(n)
        f = rng().uniform(120, 420)
        b = ring(0.2, [(f, 1, 0.03), (2.3 * f, 0.6, 0.018), (4.1 * f, 0.3, 0.01)], 0.001) * rng().lognormal(-0.3, 0.6)
        out[i:i + len(b)] += b
    for _ in range(130):
        i = rng().integers(n)
        b = ring(0.12, [(rng().uniform(1500, 3800), 1, 0.012), (rng().uniform(4000, 7000), 0.6, 0.007)]) * 0.35 * rng().lognormal(-0.3, 0.6)
        out[i:i + len(b)] += b
    return unit(turned(out, n)) * round_slow(n, 2, 0.25, 0.3) + 0.35 * round_band(n, 60, 500, 1) * round_slow(n, 3, 0.3, 0.2)


def gravel():
    """Small stones under the tyres, and some that hit the sheet of the wheel arch."""
    n = 6 * RATE
    out = np.zeros(n + RATE)
    for _ in range(2600):
        i, k = rng().integers(n), rng().integers(60, 420)
        out[i:i + k] += rng().standard_normal(k) * np.exp(-np.arange(k) / (k / 5)) * rng().lognormal(-0.5, 0.8)
    x = unit(np.fft.irfft(np.fft.rfft(turned(out, n)) * _shape(n, 350, 5200), n))
    pings = np.zeros(n + RATE)
    for _ in range(40):
        i = rng().integers(n)
        b = ring(0.1, [(rng().uniform(500, 1400), 1, 0.014), (rng().uniform(1800, 3600), 0.6, 0.008)]) * rng().lognormal(-0.3, 0.5)
        pings[i:i + len(b)] += b
    return x * round_slow(n, 4, 0.15) + 0.28 * unit(turned(pings, n)) + 0.5 * round_band(n, 50, 260, 1) * round_slow(n, 5, 0.2)


def _shape(n, lo, hi):
    f = np.maximum(np.fft.rfftfreq(n, 1 / RATE), 1)
    return 1 / np.sqrt((1 + (lo / f) ** 2) * (1 + (f / hi) ** 4))


def L(make, loud=-15.0):
    return Sound(loud, [make], quality=4, loop=True)


def S(make, loud):
    return Sound(loud, [make])


SLAM, SCHOOL = 450225, 451707
SOUNDS = {
    'tractor_idle': L(diesel(0)), 'tractor_low': L(diesel(1)), 'tractor_high': L(diesel(2), -14.5),
    'tractor_start': S(starts('tractor', 4, 68, 190, 1.3, (ZETOR, 9, 5), 1.5, 0.9), -15.5),
    'tractor_stop': S(stops('tractor', 4, 66, (ZETOR, 37, 6)), -18),
    'tractor_door_open': S(door(True, SCHOOL, 0.4, 0.8, 1.15, 3, 0), -21), 'tractor_door_close': S(door(False, 332498, 0, 0.8, 1.2, 4, 170), -18),
    'tractor_horn': L(horn([(330, 1)], rasp=4, hi=4200), -12),
    'vaz_idle': L(vaz(0)), 'vaz_low': L(vaz(1)), 'vaz_high': L(vaz(2), -14),
    'vaz_start': S(starts('vaz', 4, 88, 260, 0.75, (OLD, 12, 5), 0.8, 0.35), -16.5),
    'vaz_door_open': S(door(True, 361823, 0, 0.6, 1.1, 1, 0), -22), 'vaz_door_close': S(door(False, 842579, 0, 0.5, 1.05, 2, 125), -18),
    'vaz_horn': L(horn([(415, 1), (505, 0.9)]), -12),
    'uaz_idle': L(uaz(0)), 'uaz_low': L(uaz(1)), 'uaz_high': L(uaz(2), -14),
    'uaz_start': S(starts('uaz', 4, 72, 210, 1.05, (UAZ, 1, 6), 1.1, 0.5), -16),
    'uaz_door_open': S(door(True, SCHOOL, 0.4, 0.8, 1.0, 3, 0), -21), 'uaz_door_close': S(door(False, 332498, 0, 0.9, 1.0, 5, 105), -17),
    'uaz_horn': L(horn([(390, 1)], rasp=5), -12),
    'gaz_idle': L(gaz(0)), 'gaz_low': L(gaz(1)), 'gaz_high': L(gaz(2), -14),
    'gaz_start': S(starts('gaz', 8, 58, 170, 1.25, (PICKUP, 60, 8), 1.4, 0.45), -15.5),
    'gaz_stop': S(stops('gaz', 8, 56, (PICKUP, 60, 8)), -18),
    'gaz_door_open': S(door(True, SLAM, 6.4, 0.9, 0.88, 2, 0), -21), 'gaz_door_close': S(door(False, SLAM, 0.15, 0.9, 0.9, 4, 85), -16.5),
    'gaz_horn': L(horn([(295, 1), (370, 0.8)], rasp=4, hi=4000), -11.5),
    'truck_rattle_loop': L(rattle, -18), 'gravel_roll_loop': L(gravel, -18),
}
