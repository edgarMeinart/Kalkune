#!/usr/bin/env python3
"""Makes the atlas of the marks that shots and blasts leave: game/fx/marks.webp (colour, opacity) and game/fx/marks_n.webp (relief, Y up),
and that of the particles: game/fx/particles.webp. Run it after tools/flames.py --set blast.

    tools/marks.py [--preview <sheet.png>]          needs numpy, scipy and Pillow; the same seed gives the same file

4 x 4 tiles of 256 px in the order of `Mark` in game/fx/fx.gd. Each mark is a height field: a bore, a crater that broke along facets, cracks,
and a veil of dust; its colour follows the height (fresh material in the facets, dark in the bore), the relief is the slope of the same field.
"""
import sys
import numpy as np
from scipy import ndimage as nd
from PIL import Image

S, T, OUT = 2, 256, 'game/fx/marks'
N = S * T
V, U = np.mgrid[-1:1:N * 1j, -1:1:N * 1j]
R, A = np.hypot(U, V), np.arctan2(V, U)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(rng, cells, octaves=5, fall=0.5):
    """Soft noise 0..1 over a tile."""
    out, amp, all_ = 0, 1.0, 0
    for o in range(octaves):
        c = int(cells * 2 ** o)
        if c > N // 2:
            break
        k = nd.zoom(rng.random((c + 3, c + 3)), (N + 2 * N // c) / (c + 3), order=3)[N // c // 2:, N // c // 2:][:N, :N]
        out, all_, amp = out + amp * k, all_ + amp, amp * fall
    out = out / all_
    lo, hi = np.percentile(out, [1, 99])
    return np.clip((out - lo) / (hi - lo), 0, 1)


def facets(rng, many, tilt=0.5):
    """Broken faces: each cell is a small plane; 0..1."""
    p = rng.uniform(-1, 1, (many, 2))
    best = np.full((N, N), 9.0)
    out = np.zeros((N, N))
    wu, wv = U + 0.05 * (noise(rng, 6) - 0.5), V + 0.05 * (noise(rng, 6) - 0.5)
    for q in p:
        d = np.hypot(wu - q[0], wv - q[1])
        face = rng.uniform(0.3, 0.7) + tilt * ((wu - q[0]) * rng.normal() + (wv - q[1]) * rng.normal())
        out = np.where(d < best, face, out)
        best = np.minimum(best, d)
    return np.clip(out, 0, 1)


def outline(rng, radius, rough, lobes=7):
    """The distance to a ragged ring, in parts of its radius: < 1 inside."""
    k = np.zeros_like(A)
    for i in range(1, lobes):
        k += np.cos(i * A + rng.uniform(0, 6.28)) * rng.uniform(0.3, 1.0) / i
    return R / (radius * (1 + rough * k + rough * 0.9 * (noise(rng, 9) - 0.5)))


def cracks(rng, many, far, width=0.008):
    """Lines that run out of the middle and fork; 0..1."""
    img = np.zeros((N, N))
    def run(a, at, left, w):
        while left > 0:
            step = 0.012
            a += rng.normal() * 0.16
            at = at + step * np.array([np.cos(a), np.sin(a)])
            left -= step
            x, y = ((at + 1) / 2 * N).astype(int)
            if not (2 < x < N - 3 and 2 < y < N - 3):
                return
            img[y - 1:y + 2, x - 1:x + 2] = np.maximum(img[y - 1:y + 2, x - 1:x + 2], w * min(1.0, left / far * 2 + 0.2))
            if rng.random() < 0.035:
                run(a + rng.choice([-1, 1]) * rng.uniform(0.5, 1.0), at, left * 0.6, w * 0.8)
    for i in range(many):
        run((i + rng.random()) / many * 6.283, np.zeros(2), far * rng.uniform(0.5, 1.0), 1.0)
    return np.clip(nd.gaussian_filter(img, width * N / 4) * 1.6, 0, 1)


def col(*c):
    return np.array(c, float)


def mix(a, b, k):
    return a * (1 - k[..., None]) + b * k[..., None]


def crater(seed, fresh, deep, dust, radius=0.5, bore=0.14, rough=0.16, many=60, fork=8, far=0.8, halo=0.35, facet=0.6, lip=0.0):
    """-> colour (sRGB 0..1), opacity, height (in parts of half a tile)."""
    rng = np.random.default_rng(seed)
    d = outline(rng, radius, rough)
    hole = outline(rng, bore, 0.14)
    broke = facets(rng, many)
    grain = noise(rng, 30, 4, 0.75)
    inside = 1 - smooth(0.93, 1.03, d)
    slope = np.clip(1 - d, 0, 1)
    h = -inside * (0.05 + 0.13 * slope ** 0.7) * (1 - facet * 0.5 + facet * broke) - 0.3 * (1 - smooth(0.55, 1.1, hole)) + lip * np.exp(-((d - 1.05) / 0.1) ** 2)
    h += 0.008 * (grain - 0.5) * inside
    line = cracks(rng, fork, far) if fork else np.zeros((N, N))
    h -= 0.03 * line * (1 - inside * 0.6)
    shade = 0.74 + 0.5 * (broke - 0.5) + 0.3 * (grain - 0.5)
    rgb = np.ones((N, N, 3)) * fresh * shade[..., None]
    rgb = mix(rgb, deep, smooth(0.15, 0.8, slope) * 0.55)
    rgb = mix(rgb, col(0.045, 0.04, 0.038), 1 - smooth(0.7, 1.25, hole))
    veil = np.exp(-((R / (radius * 1.55)) ** 2) * 1.6) * (0.35 + 0.65 * noise(rng, 5)) * smooth(1.0, 0.72, R)
    rgb = mix(np.ones((N, N, 3)) * dust, rgb, np.maximum(inside, 0))
    rgb = mix(rgb, col(0.06, 0.055, 0.05), line * 0.85)
    alpha = np.maximum(np.maximum(inside, halo * veil), line * 0.8 * smooth(1.0, 0.8, R))
    return rgb, alpha, h


def wood(seed):
    """A small round bore; the fibres tear along the grain (the x axis)."""
    rng = np.random.default_rng(seed)
    hole = outline(rng, 0.1, 0.1)
    fibre = nd.gaussian_filter(rng.random((N, N)), (1.2, 46))
    fibre = np.clip((fibre - np.percentile(fibre, 2)) / np.ptp(np.percentile(fibre, [2, 98])), 0, 1)
    tear = np.zeros((N, N))
    for i in range(26):      # splinters that came off: long thin wedges
        y, l, w = rng.normal() * 0.075, rng.uniform(0.15, 0.75), rng.uniform(0.008, 0.028)
        s = rng.choice([-1, 1])
        x = U * s
        tear = np.maximum(tear, (x > -0.03) * smooth(l, l * 0.3, x) * (1 - smooth(0.4, 1.0, np.abs(V - y * (1 + 0.6 * x)) / (w * (1 - np.clip(x / l, 0, 1) * 0.85)))))
    lifted = np.zeros((N, N))
    for i in range(7):
        y, l = rng.normal() * 0.09, rng.uniform(0.2, 0.5)
        x = U * rng.choice([-1, 1])
        lifted = np.maximum(lifted, (x > 0.05) * smooth(l, l * 0.6, x) * np.exp(-((V - y) / 0.012) ** 2))
    rgb = mix(np.ones((N, N, 3)) * col(0.62, 0.45, 0.27), col(0.80, 0.63, 0.42), fibre)
    rgb = mix(rgb, col(0.9, 0.76, 0.55), lifted * 0.7)
    rgb = mix(rgb, col(0.05, 0.035, 0.025), 1 - smooth(0.75, 1.5, hole))
    h = -0.07 * tear * (0.5 + 0.5 * fibre) + 0.03 * lifted - 0.3 * (1 - smooth(0.6, 1.15, hole))
    return rgb, np.maximum(np.maximum(tear, lifted), 1 - smooth(0.9, 1.45, hole)), h


def metal(seed):
    """A punched hole: a bright rim bent inward, bare steel where the paint came off, burnt at its edge."""
    rng = np.random.default_rng(seed)
    d, paint = outline(rng, 0.2, 0.05), outline(rng, 0.4, 0.26)
    scratch = nd.gaussian_filter(rng.random((N, N)), (0.8, 6))
    scratch = np.clip((scratch - scratch.min()) / np.ptp(scratch), 0, 1)
    rgb = np.ones((N, N, 3)) * col(0.66, 0.67, 0.69) * (0.75 + 0.5 * scratch)[..., None]
    rgb = mix(rgb, col(0.86, 0.87, 0.89), np.exp(-((d - 1.15) / 0.14) ** 2) * 0.9)
    rgb = mix(rgb, col(0.20, 0.17, 0.15), np.exp(-((paint - 0.98) / 0.07) ** 2) * 0.7)
    rgb = mix(rgb, col(0.02, 0.02, 0.022), 1 - smooth(0.82, 1.02, d))
    soot = np.exp(-(R / 0.5) ** 2 * 2.2) * 0.45 * (0.6 + 0.4 * noise(rng, 6))
    bare = 1 - smooth(0.9, 1.0, paint)
    rgb = mix(np.ones((N, N, 3)) * col(0.07, 0.065, 0.06), rgb, bare)
    h = 0.05 * np.exp(-((d - 1.25) / 0.25) ** 2) - 0.34 * (1 - smooth(0.7, 1.2, d)) - 0.012 * bare
    return rgb, np.maximum(bare, soot * smooth(1.0, 0.7, R)), h


def tile_hole(seed):
    """Glaze: a shell-shaped chip with thin rings, the red body of the tile in it, long thin cracks."""
    rgb, alpha, h = crater(seed, col(0.72, 0.60, 0.50), col(0.42, 0.30, 0.24), col(0.85, 0.84, 0.80), radius=0.34, bore=0.1, rough=0.2, many=24, fork=11, far=0.95, halo=0.12, facet=0.3)
    ring = (0.5 + 0.5 * np.sin(R * 95)) * smooth(0.14, 0.2, R) * (1 - smooth(0.3, 0.36, R))
    return rgb * (1 - 0.12 * ring[..., None]), alpha, h + 0.006 * ring


BLOOD = col(0.235, 0.012, 0.012)


def wet(mass, rng, edge=0.5):
    """Blood with the thickness `mass`: dark where it is thick, darker at its dried edge."""
    a = smooth(edge - 0.12, edge + 0.05, mass)
    thick = smooth(edge, edge + 0.9, mass)
    rgb = mix(np.ones((N, N, 3)) * col(0.34, 0.02, 0.016), BLOOD * 0.55, thick)
    rgb = mix(rgb, BLOOD * 0.6, np.exp(-((mass - edge) / 0.09) ** 2) * 0.6)
    return rgb * (0.85 + 0.3 * noise(rng, 12)[..., None]), a * (0.72 + 0.28 * thick), 0.05 * np.sqrt(np.clip(mass - edge, 0, 1))


def drop(mass, x, y, r, a=0.0, long=1.0):
    u, v = (U - x) * np.cos(a) + (V - y) * np.sin(a), -(U - x) * np.sin(a) + (V - y) * np.cos(a)
    u = np.where(u > 0, u / long, u)      # a tail away from the middle
    w = r * (1 - 0.5 * np.clip(u / r, 0, 1))
    return np.maximum(mass, np.clip(1.5 - (u / r) ** 2 - (v / w) ** 2, 0, 1.5))


def splat(seed, wide):
    """What a body throws on the wall behind it: an uneven patch, and drops that flew outward, each with its tail. `wide` rad: the fan."""
    rng = np.random.default_rng(seed)
    far = wide < 3
    mid = outline(rng, 0.2 if far else 0.25, 0.42, 9)
    if far:
        mid = np.hypot((U + 0.5) / 0.26, V / 0.17) * (1 + 0.5 * (noise(rng, 5) - 0.5))
    mass = np.clip(1.35 - mid, 0, 1) * (0.75 + 0.6 * noise(rng, 7))
    for i in range(190 if far else 150):
        a = rng.normal() * wide if far else rng.uniform(-np.pi, np.pi)
        d = min(0.9 if not far else 1.35, 0.16 + abs(rng.normal()) * (0.52 if far else 0.27))
        r = (0.006 + 0.03 * rng.random() ** 3.5) * (1.1 - 0.5 * d)
        x, y = np.cos(a) * d - (0.5 if far else 0), np.sin(a) * d
        if abs(x) < 0.93 and abs(y) < 0.93:
            mass = drop(mass, x, y, r, a, rng.uniform(1.0, 1.5 + 5 * d * rng.random()))
    for i in range(0 if far else 5):      # it begins to run
        x, l = rng.uniform(-0.18, 0.18), rng.uniform(0.15, 0.5)
        run_ = (V > 0) * (V < l) * np.clip(1.5 - ((U - x - 0.012 * np.sin(V * 20 + i)) / (0.013 + 0.008 * (V > l - 0.03))) ** 2, 0, 1.1)
        mass = np.maximum(mass, run_)
    return wet(mass, rng, 0.45)


def drops(seed):
    rng = np.random.default_rng(seed)
    mass = np.zeros((N, N))
    for i in range(6):
        x, y, r = rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), rng.uniform(0.06, 0.19)
        edge = r * (1 + 0.035 * np.cos(9 * np.arctan2(V - y, U - x) + i) + 0.03 * np.cos(17 * np.arctan2(V - y, U - x)))
        mass = np.maximum(mass, np.clip(1.4 - np.hypot(U - x, V - y) / edge * 0.95, 0, 1.2))
        for j in range(9):
            a, d = rng.uniform(0, 6.28), r * rng.uniform(1.2, 2.3)
            mass = drop(mass, x + np.cos(a) * d, y + np.sin(a) * d, rng.uniform(0.006, 0.018), a, 1.6)
    return wet(mass, rng, 0.45)


def scorch(seed):
    """Soot: black in the middle, long uneven rays, grey ash between them, nothing at the edge."""
    rng = np.random.default_rng(seed)
    ray = np.zeros_like(A)
    for f in (9, 17, 31, 53):
        ray += np.cos(f * A + 2.5 * np.cos(3 * A + rng.uniform(0, 6)) + rng.uniform(0, 6.28)) / f ** 0.5
    ray = (ray - ray.min()) / np.ptp(ray)
    cloud = noise(rng, 5, 6, 0.6)
    reach = 0.46 + 0.3 * ray * (0.4 + 0.8 * noise(rng, 3)) + 0.2 * noise(rng, 4)
    a = np.exp(-(R / reach) ** 2.2 * 1.5) * (0.62 + 0.5 * cloud) * smooth(1.0, 0.8, R)
    ash = smooth(0.1, 0.35, R) * cloud * noise(rng, 14, 4)
    rgb = mix(np.ones((N, N, 3)) * col(0.055, 0.05, 0.047), col(0.24, 0.22, 0.20), ash * 0.6)
    return rgb, np.clip(a, 0, 0.94), 0.006 * cloud * a


def sand(seed):
    """A hole in a sack: torn cloth round it, pale sand that runs out below."""
    rng = np.random.default_rng(seed)
    hole, torn = outline(rng, 0.16, 0.25), outline(rng, 0.3, 0.3)
    weave = 0.5 + 0.25 * np.sin(U * 150) + 0.25 * np.sin(V * 150)
    rgb = mix(np.ones((N, N, 3)) * col(0.60, 0.54, 0.40) * (0.8 + 0.3 * weave)[..., None], col(0.10, 0.085, 0.06), 1 - smooth(0.7, 1.2, hole))
    run_ = np.exp(-(U / (0.06 + 0.1 * np.clip(V, 0, 1))) ** 2) * smooth(0.0, 0.12, V) * smooth(0.9, 0.35, V) * (0.5 + 0.5 * noise(rng, 20))
    rgb = mix(rgb, col(0.80, 0.70, 0.50), run_ * 0.9)
    return rgb, np.maximum(1 - smooth(0.85, 1.05, torn), run_ * 0.8), -0.25 * (1 - smooth(0.6, 1.3, hole)) + 0.02 * (weave - 0.5) * (torn < 1)


def normal(h, strength=1.0):
    dy, dx = np.gradient(nd.gaussian_filter(h, 1.0), 2.0 / N)
    n = np.stack([-dx * strength, dy * strength, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def less(x):      # N -> T
    return x.reshape(T, S, T, S, *x.shape[2:]).mean((1, 3))


PALE, GREY = col(0.90, 0.88, 0.83), col(0.56, 0.54, 0.51)
old = np.asarray(Image.open('models/fx/decals.png').convert('RGBA')) / 255.0
old_n = np.asarray(Image.open('models/fx/decals_n.png').convert('RGB')) / 255.0
TILES = {
    0: lambda: crater(3, PALE, GREY, col(0.84, 0.82, 0.78), radius=0.42, fork=7, far=0.75),
    1: lambda: crater(8, PALE, GREY, col(0.84, 0.82, 0.78), radius=0.55, rough=0.24, fork=6, far=0.9),
    2: lambda: crater(15, col(0.28, 0.22, 0.17), col(0.12, 0.09, 0.07), col(0.25, 0.20, 0.16), radius=0.3, bore=0.2, fork=0, halo=0.3, facet=0.2, lip=0.03),
    3: lambda: crater(21, col(0.80, 0.42, 0.28), col(0.40, 0.17, 0.11), col(0.72, 0.42, 0.32), radius=0.58, rough=0.2, many=90, fork=4, far=0.8, halo=0.3, facet=0.8),
    4: lambda: wood(4), 5: lambda: wood(9), 6: lambda: metal(5), 7: lambda: tile_hole(6),
    8: lambda: crater(31, col(0.40, 0.39, 0.37), col(0.10, 0.10, 0.10), col(0.46, 0.44, 0.41), radius=0.48, rough=0.2, many=130, fork=0, halo=0.3, facet=0.9),
    9: lambda: splat(41, 9.0), 10: lambda: splat(44, 0.2), 11: lambda: drops(46), 12: lambda: scorch(51), 15: lambda: sand(61)}
color, relief = old.copy(), old_n.copy()
for i, make in TILES.items():
    rgb, a, h = make()
    edge = smooth(1.0, 0.94, np.maximum(np.abs(U), np.abs(V)))      # no tile bleeds into its neighbour
    at = np.s_[i // 4 * T:(i // 4 + 1) * T, i % 4 * T:(i % 4 + 1) * T]
    small = less(a * edge)
    weight = less((a * edge + 1e-4)[..., None] * np.clip(rgb, 0, 1)) / less(a * edge + 1e-4)[..., None]
    color[at] = np.concatenate([weight, small[..., None]], -1)
    relief[at] = less(normal(h * edge)) * 0.5 + 0.5
to = lambda x: Image.fromarray((np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8))
to(color).save(OUT + '.webp', quality=92, alpha_quality=95, exact=True, method=6)
to(relief).save(OUT + '_n.webp', quality=93, method=6)
if '--preview' in sys.argv:
    light = np.array([-0.45, 0.6, 0.66])
    n = relief * 2 - 1
    lit = np.clip(n @ light / np.linalg.norm(light), 0, 1)[..., None] * 1.1 + 0.25
    wall = np.array([0.55, 0.53, 0.5])
    to(wall * (1 - color[..., 3:]) + color[..., :3] * lit * color[..., 3:]).save(sys.argv[sys.argv.index('--preview') + 1])

# ---------------------------------------------------------------- the particles: game/fx/particles.webp, 4 x 4 tiles
# The tiles of the old atlas stay (sparks, chips, the glow, the flame of a rocket); smoke and dust come from the books of tools/flames.py, and the
# three old muzzle flashes that nothing draws are now the splash of a raindrop, a leaf and a drop of blood or water that tears.
atlas = np.asarray(Image.open('models/fx/particles.png').convert('RGBA')) / 255.0
books = (np.asarray(Image.open('game/fx/blasts.webp').convert('RGB')) / 255.0) ** 2
B = books.shape[0] // 8
SPLASH, LEAF, TORN = 8, 9, 3


def put(i, rgb, a):
    atlas[i // 4 * T:(i // 4 + 1) * T, i % 4 * T:(i % 4 + 1) * T] = np.concatenate([np.clip(rgb, 0, 1), a[..., None]], -1)


def frame(book, n):
    r, c = 4 + n // 4, n % 4 + (4 if book == 2 else 0)
    img = np.asarray(books[r * B:(r + 1) * B, c * B:(c + 1) * B])
    return nd.zoom(img, (T / B, T / B, 1), order=1)


for i, (book, n) in {0: (1, 7), 1: (2, 6)}.items():
    f = frame(book, n)
    part = f[..., 1] / np.maximum(f[..., 2], 0.02)
    grey = np.clip((0.3 + 0.7 * part), 0, 1) ** (1 / 2.2)
    put(i, np.repeat(grey[..., None], 3, -1), np.clip(f[..., 2] * 1.1, 0, 1))


def splash():
    """The crown of a drop on wet ground: a low ring seen from the side, thin jets with a bead at the end."""
    rng = np.random.default_rng(71)
    a = np.exp(-((np.hypot(U / 0.42, (V - 0.62) / 0.11) - 1) / 0.34) ** 2) * 0.9
    for i in range(11):
        x, h = (i - 5) / 5 * 0.4 + rng.normal() * 0.02, rng.uniform(0.25, 1.15) * (1.1 - 0.5 * abs(i - 5) / 5)
        t = np.clip((0.62 - V) / h, 0, 1)
        axis = x * (1 + 0.55 * t)
        a = np.maximum(a, np.exp(-((U - axis) / (0.03 + 0.028 * (1 - t))) ** 2) * (V < 0.64) * (V > 0.62 - h) * (1 - 0.4 * t))
        a = np.maximum(a, np.clip(1.3 - np.hypot(U - x * 1.55, V - 0.62 + h) / 0.055, 0, 1))
    a = np.maximum(a, np.exp(-(U / 0.3) ** 2 - ((V - 0.45) / 0.28) ** 2) * 0.4)
    return np.ones((N, N, 3)), np.clip(a, 0, 1)


def leaf():
    """A leaf of a birch: serrated, with its veins; the particle gives the colour."""
    u, v = U / 0.8, V / 0.62
    half = np.clip(1 - u ** 2, 0, 1) ** 0.75 * (0.85 - 0.35 * u) * (1 + 0.06 * np.sin(u * 44))
    a = 1 - smooth(0.94, 1.02, np.abs(v) / np.maximum(half, 1e-3))
    stalk = (np.abs(V) < 0.025) * (U < -0.7) * (U > -0.97)
    vein = np.maximum(np.exp(-(v / 0.035) ** 2), 0.7 * np.exp(-((np.abs(np.sin((u - np.abs(v) * 0.7) * 11))) / 0.16) ** 2) * (np.abs(v) < half))
    tone = 0.72 + 0.2 * noise(np.random.default_rng(5), 6) + 0.16 * vein - 0.12 * (v > 0)
    return np.repeat(tone[..., None], 3, -1), np.maximum(a, stalk)


def torn():
    """A drop in flight, no glass ball: a thick front and threads behind it, a small bright edge."""
    rng = np.random.default_rng(9)
    d = np.hypot(U, V) * (1 + 0.35 * (noise(rng, 4) - 0.5))
    a = 1 - smooth(0.42, 0.56, d)
    for i in range(5):
        q = rng.uniform(-0.6, 0.6, 2)
        a = np.maximum(a, 1 - smooth(0.06, 0.11, np.hypot(U - q[0], V - q[1])))
    bright = 0.62 + 0.38 * np.exp(-(((U + 0.17) / 0.14) ** 2 + ((V + 0.2) / 0.1) ** 2))
    return np.repeat(bright[..., None], 3, -1), a


for i, make in {SPLASH: splash, LEAF: leaf, TORN: torn}.items():
    rgb, a = make()
    put(i, less(rgb), less(a))
to(atlas).save('game/fx/particles.webp', quality=92, alpha_quality=95, exact=True, method=6)
if '--preview' in sys.argv:
    to(atlas[..., :3] * atlas[..., 3:] + 0.25 * (1 - atlas[..., 3:])).save(sys.argv[sys.argv.index('--preview') + 1].replace('.png', '_particles.png'))
