"""Makes the flipbooks of fire and smoke: game/fx/flames.webp, burning liquid fuel (the flamethrower and all that it sets on fire, issue #260),
and with `--set blast` game/fx/blasts.webp: the fireball, the smoke and the dust of blasts, shots and engines.

    blender -b --factory-startup -P tools/flames.py -- <out.png> [--set fuel | blast] [--fast] [--only jet,ground,wall] [--preview <sheet.png>]

3 gas simulations (Mantaflow, no paid service). Their grids are added up here along the view, with the smoke before a flame taking its light:
no renderer, so a book costs seconds. The layout is that of volumes.png (game/fx/books.gdshaderinc), 256 px a frame, each channel is sqrt(value):
    R heat, G light on the smoke x opacity, B opacity
    book 0, the top half, 8 x 4: a rolling lump of the jet that burns out into black smoke with a glow in it
    book 1, bottom left, 4 x 4: a low fire on the ground; book 2, bottom right, 4 x 4: a tall fire that climbs a wall, a tree, a body
    the set blast: 0 = a fireball that burns out into smoke, 1 = a puff of smoke that rolls and thins out, 2 = a burst of dust with jets
"""
import os, shutil, sys, tempfile, time
import bpy
import numpy as np

ARGS = sys.argv[sys.argv.index('--') + 1:]
FAST, OUT = '--fast' in ARGS, os.path.abspath(ARGS[0])
opt = lambda name, other: ARGS[ARGS.index(name) + 1] if name in ARGS else other
SHEET = os.path.abspath(opt('--preview', 'preview.png'))
SET = opt('--set', 'fuel')
ONLY = opt('--only', 'jet,ground,wall,ball,puff,burst').split(',')
TMP, T = os.path.join(tempfile.gettempdir(), 'kal-flames'), 256


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def clear():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)


def domain(name, size, res, last, **gas):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, size[2] / 2))
    ob = bpy.context.object
    ob.scale = size
    bpy.ops.object.transform_apply(location=False, scale=True)
    d = ob.modifiers.new('Fluid', 'FLUID')
    d.fluid_type = 'DOMAIN'
    d = d.domain_settings
    d.domain_type = 'GAS'
    d.resolution_max = res
    d.cache_directory = os.path.join(TMP, name)
    shutil.rmtree(d.cache_directory, ignore_errors=True)
    d.cache_type = 'ALL'
    d.cache_frame_start, d.cache_frame_end = 1, last
    d.use_noise, d.noise_scale = not FAST, 2
    for k, v in gas.items():
        setattr(d, k, v)
    return ob


def source(at, radius, squash=(1, 1, 1), on=None, **flow):
    """A ball that gives fuel; `on` = [[frame, amount of fuel, scale] …]."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=radius, location=at)
    ob = bpy.context.object
    ob.scale = squash
    f = ob.modifiers.new('Fluid', 'FLUID')
    f.fluid_type = 'FLOW'
    f = f.flow_settings
    f.flow_type, f.flow_behavior, f.subframes = 'BOTH', 'INFLOW', 2
    for k, v in flow.items():
        setattr(f, k, v)
    for frame, fuel, scale in on or []:
        f.fuel_amount = fuel
        f.use_inflow = fuel > 0
        ob.scale = [s * scale for s in squash]
        f.keyframe_insert('fuel_amount', frame=frame)
        f.keyframe_insert('use_inflow', frame=frame)
        ob.keyframe_insert('scale', frame=frame)
    return ob


def bake(ob, last):
    sc = bpy.context.scene
    sc.render.fps = 24
    sc.frame_start, sc.frame_end = 1, last
    t = time.time()
    with bpy.context.temp_override(object=ob, active_object=ob, scene=sc):
        bpy.ops.fluid.bake_all()
    print('baked in %.0f s' % (time.time() - t), flush=True)


def grids(ob, frame):
    bpy.context.scene.frame_set(frame)
    d = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).modifiers['Fluid'].domain_settings
    n = np.array(d.domain_resolution) * (1 if FAST else 2)
    out = []
    for g in (d.density_grid, d.flame_grid):
        a = np.empty(len(g), np.float32)
        g.foreach_get(a)
        out.append(a.reshape(n[2], n[1], n[0]))      # z up, y away, x right
    return out


def view(density, flame, voxel, smoke, shine, cover, black, lumps=False):
    """The picture of the grids from the front, row 0 at the top: (heat, light x opacity, opacity)."""
    tau = density * smoke * voxel
    before = np.cumsum(tau, 1) - tau
    through = np.exp(-before)
    if lumps:      # the flame is nearly even in a young ball: hot clumps and cooler gaps come from its hottest part of each ray
        glow = (flame * np.exp(-before * 0.3))
        deep = glow.max(1) * 0.5 + glow.sum(1) * voxel * 0.6
        top = np.percentile(deep[deep > 1e-3], 98) if (deep > 1e-3).any() else 1.0
        heat = -np.log(1 - 0.97 * np.clip(deep / top, 0, 1) ** 2.2 * min(1.0, top / shine))
    else:
        heat = (flame ** 1.6 * through).sum(1) * shine * voxel
    sun = np.exp(-(np.cumsum(tau[::-1], 0)[::-1] - tau) * 0.8)
    part = 1 - np.exp(-tau)
    light = (part * through * sun).sum(1)
    soot = 1 - np.exp(-tau.sum(1))
    fire = 1 - np.exp(-(flame.sum(1)) * cover * voxel)
    opacity = 1 - (1 - soot * black) * (1 - fire)
    return np.stack([1 - np.exp(-heat), np.minimum(light * black, opacity), opacity], -1)[::-1]


def fit(img, x0, x1, z0, z1):
    """The part of a picture (0..1 of its sides, z from the bottom) as one tile."""
    h, w = img.shape[:2]
    ys = (1 - (z1 - (np.arange(T) + 0.5) / T * (z1 - z0))) * h - 0.5
    xs = (x0 + (np.arange(T) + 0.5) / T * (x1 - x0)) * w - 0.5
    def at(y, x):
        inside = ((y >= 0) & (y < h))[:, None] & ((x >= 0) & (x < w))[None]
        return img[np.clip(y, 0, h - 1)[:, None], np.clip(x, 0, w - 1)[None]] * inside[..., None]
    y, x = np.floor(ys).astype(int), np.floor(xs).astype(int)
    fy, fx = (ys - y)[:, None, None], (xs - x)[None, :, None]
    out = (at(y, x) * (1 - fx) + at(y, x + 1) * fx) * (1 - fy) + (at(y + 1, x) * (1 - fx) + at(y + 1, x + 1) * fx) * fy
    e = np.abs((np.arange(T) + 0.5) / T * 2 - 1)      # a free border: no frame bleeds into the next one
    k = 1 - smooth(0.88, 0.985, e)
    return out * k[:, None, None] * k[None, :, None]


def foot(rng, arch=0.0):
    """The lowest rows go out unevenly: fuel on grass has no straight edge."""
    x = np.linspace(0, 9, T)
    low = 0.05 + 0.05 * np.interp(x, np.arange(10), rng.random(10)) + arch * np.linspace(-1, 1, T) ** 2      # a round puddle from above
    up = 1 - (np.arange(T) + 0.5) / T
    return smooth(0.35, 1.0, up[:, None] / low[None])[..., None]


def jet():
    clear()
    res, last = (56 if FAST else 96), 46
    ob = domain('jet', (5, 5, 5), res, last, alpha=0.05, beta=0.3, vorticity=0.6, burning_rate=0.62, flame_smoke=2.6, flame_vorticity=1.8, flame_ignition=1.2, flame_max_temp=2.0,
                use_dissolve_smoke=True, dissolve_speed=90, noise_strength=1.8)
    rng = np.random.default_rng(5)
    many = 14
    for i in range(many):      # even over a ball: by chance they all went to one side
        z, a = 1 - 2 * (i + 0.5) / many, i * 2.39996 + rng.uniform(-0.35, 0.35)
        way = np.array([np.sqrt(1 - z * z) * np.cos(a), np.sqrt(1 - z * z) * np.sin(a), z])
        at = np.array([0, 0, 2.3]) + way * rng.uniform(0.2, 0.62)
        source(at, rng.uniform(0.14, 0.3), on=[[1, 2.0, 0.4], [6, 2.4, 1.5], [8, 0, 1.5]], temperature=1.0, density=0.12, use_initial_velocity=True, velocity_normal=3.2,
               velocity_coord=tuple(way * rng.uniform(1.4, 2.8)))
    bake(ob, last)
    out = []
    for i in range(32):
        at = 3 + i * 21 / 19 if i < 20 else 24 + (i - 19) * (last - 24) / 12      # most frames for the time that it burns
        img = view(*grids(ob, round(at)), 5 / (res * (1 if FAST else 2)), 5.5, 0.55, 2.6, 0.97, True)
        img[..., 1] *= 0.35                      # the soot of fuel is black, also in the sun
        img[..., 2] = img[..., 2] ** 0.7          # … and dense
        out.append(fit(img, 0.13, 0.87, 0.12, 0.86))
    return out


def ground():
    clear()
    res, first, last = (56 if FAST else 96), 30, 61
    size = (3.0, 1.5, 2.4)
    ob = domain('ground', size, res, last, alpha=0.3, beta=2.6, vorticity=0.5, burning_rate=1.25, flame_smoke=0.9, flame_vorticity=1.0, flame_ignition=1.3, flame_max_temp=2.3,
                use_dissolve_smoke=True, dissolve_speed=22, noise_strength=1.4)
    rng = np.random.default_rng(9)
    for i in range(11):      # the fuel lies in puddles: each has its own breath
        x = rng.uniform(-1.0, 1.0)
        r = rng.uniform(0.1, 0.24) * (1.15 - 0.6 * abs(x))
        on = [[1, 1.0, 1.0]]
        for f in range(6, last, 5):
            on.append([f, rng.uniform(0.35, 1.5), rng.uniform(0.7, 1.25)])
        source((x, rng.uniform(-0.35, 0.35), 0.06), r, (1.5, 1, 0.35), on=on, temperature=1.5, density=0.12, use_initial_velocity=True, velocity_coord=(rng.uniform(-0.3, 0.3), 0, 0.5))
    bake(ob, last)
    out = []
    for i in range(16):
        img = view(*grids(ob, first + 2 * i), size[0] / (res * (1 if FAST else 2)), 2.2, 4.2, 3.4, 0.8)
        out.append(fit(img, 0.06, 0.94, -0.02, (0.88 * size[0]) / size[2] - 0.02) * foot(rng, 0.2))
    return out


def wall():
    clear()
    res, first, last = (56 if FAST else 96), 34, 65
    size = (1.7, 1.2, 3.2)
    ob = domain('wall', size, res, last, alpha=0.3, beta=2.8, vorticity=0.45, burning_rate=0.8, flame_smoke=1.0, flame_vorticity=0.9, flame_ignition=1.3, flame_max_temp=2.4,
                use_dissolve_smoke=True, dissolve_speed=26, noise_strength=1.3)
    rng = np.random.default_rng(21)
    for i in range(8):      # it burns along its whole height, most at the bottom
        z = 0.12 + 1.5 * (i / 7) ** 1.3
        on = [[1, 1.0, 1.0]]
        for f in range(6, last, 6):
            on.append([f, rng.uniform(0.3, 1.4), rng.uniform(0.7, 1.2)])
        source((rng.uniform(-0.28, 0.28), rng.uniform(-0.1, 0.1), z), rng.uniform(0.1, 0.2), (1.2, 0.8, 1.2), on=on, temperature=1.5, density=0.12, use_initial_velocity=True, velocity_coord=(rng.uniform(-0.3, 0.3), 0, 0.8))
    bake(ob, last)
    out = []
    for i in range(16):
        img = view(*grids(ob, first + 2 * i), size[2] / (res * (1 if FAST else 2)), 2.0, 3.6, 3.2, 0.8)
        side = 0.92 * size[2] / size[0]
        out.append(fit(img, 0.5 - side / 2, 0.5 + side / 2, 0.0, 0.92) * foot(rng) * smooth(0.02, 0.3, (np.arange(T) + 0.5) / T)[:, None, None])
    return out


def spread(rng, many, low=-1.0):
    """Directions that are even over a ball (over its part above `low`), each a little off its place."""
    for i in range(many):
        z, a = 1 - (1 - low) * (i + 0.5) / many, i * 2.39996 + rng.uniform(-0.35, 0.35)
        yield np.array([np.sqrt(1 - z * z) * np.cos(a), np.sqrt(1 - z * z) * np.sin(a), z])


def ball():
    """A blast: many lumps of fire fly apart, roll, tear, and go out from the edge to the middle."""
    clear()
    res, last, size = (56 if FAST else 104), 44, 6.0
    ob = domain('ball', (size,) * 3, res, last, alpha=0.05, beta=0.55, vorticity=0.7, burning_rate=0.52, flame_smoke=2.6, flame_vorticity=2.2, flame_ignition=1.2, flame_max_temp=2.2,
                use_dissolve_smoke=True, dissolve_speed=110, noise_strength=2.4)
    rng = np.random.default_rng(33)
    for way in spread(rng, 24):
        source(np.array([0, 0, 2.5]) + way * rng.uniform(0.15, 0.5), rng.uniform(0.12, 0.3), on=[[1, 2.2, 0.5], [4, 2.6, 1.5], [6, 0, 1.5]], temperature=1.2, density=0.12, use_initial_velocity=True,
               velocity_normal=3.0, velocity_coord=tuple(way * rng.uniform(1.6, 4.4)))
    bake(ob, last)
    out = []
    for i in range(32):
        at = 2 + i * 20 / 21 if i < 22 else 22 + (i - 21) * (last - 22) / 10
        img = view(*grids(ob, round(at)), size / (res * (1 if FAST else 2)), 4.6, 0.6, 2.6, 0.97, True)
        img[..., 1] *= 0.6
        out.append(fit(img, 0.15, 0.85, 0.09, 0.79))
    return out


def gas(name, seed, many, size, last, smoke, first, low=-1.0, radius=(0.1, 0.26), speed=(0.6, 1.8), far=(0.05, 0.4), on=5, dense=1.0, clip=0.8, **settings):
    """A cloud without fire: 16 pictures. `smoke` = how dense it looks at its start and at its end."""
    clear()
    res = 56 if FAST else 104
    ob = domain(name, (size,) * 3, res, last, **{'alpha': 0.0, 'beta': 0.0, 'vorticity': 0.6, 'noise_strength': 1.8, **settings})
    rng = np.random.default_rng(seed)
    for way in spread(rng, many, low):
        source(np.array([0, 0, size / 2]) + way * rng.uniform(*far), rng.uniform(*radius), on=[[1, 1, 0.6], [on, 1, 1.3], [on + 1, 0, 1.3]], flow_type='SMOKE', temperature=0.0, density=dense * rng.uniform(0.5, 1.2),
               use_initial_velocity=True, velocity_normal=0.6, velocity_coord=tuple(way * rng.uniform(*speed)))
    bake(ob, last)
    out = []
    for i in range(16):
        k = i / 15
        density, flame = grids(ob, round(first + (last - first) * k ** 1.25))
        img = view(density, np.zeros_like(density), size / (res * (1 if FAST else 2)), smoke[0] + (smoke[1] - smoke[0]) * k, 1.0, 0.0, 1.0)
        lit = img[..., 1] / max(np.percentile((img[..., 1] / np.maximum(img[..., 2], 1e-3))[img[..., 2] > 0.5], 97), 1e-3) if (img[..., 2] > 0.5).any() else img[..., 1] * 2
        img[..., 1] = np.minimum(lit, img[..., 2])
        out.append(fit(img, 0.5 - clip / 2, 0.5 + clip / 2, 0.5 - clip / 2, 0.5 + clip / 2))
    return out


def puff():
    return gas('puff', 12, 26, 4.0, 46, (9.0, 4.5), 5, speed=(0.3, 2.4), far=(0.1, 0.5), clip=0.68, use_dissolve_smoke=True, dissolve_speed=130)


def burst():
    """Thin jets of dust that leave at once and tear off."""
    return gas('burst', 47, 40, 4.0, 30, (8.0, 4.0), 3, radius=(0.07, 0.17), speed=(1.0, 7.0), far=(0.02, 0.3), on=3, dense=1.2, clip=0.72, vorticity=0.8, noise_strength=2.4, use_dissolve_smoke=True, dissolve_speed=60)


def billows(rng, n, cells, octaves=4):
    """Rolling noise for `n` pictures of a tile, that goes outward and changes from one to the next: round bright lumps with dark creases, 0..1."""
    c = (np.arange(T) + 0.5) / T - 0.5
    x, y = np.meshgrid(c, c)

    def soft(grid, size, turn, z, grow):
        """Value noise on a turned grid: an upright one shows as rows and letters."""
        u, v = (x * np.cos(turn) - y * np.sin(turn)) * grow * size + size, (x * np.sin(turn) + y * np.cos(turn)) * grow * size + size
        i, j = np.floor(u).astype(int), np.floor(v).astype(int)
        f, g = smooth(0, 1, u - i), smooth(0, 1, v - j)
        k, w = int(z), smooth(0, 1, z % 1)
        layer = grid[k] * (1 - w) + grid[k + 1] * w
        return (layer[j, i] * (1 - f) + layer[j, i + 1] * f) * (1 - g) + (layer[j + 1, i] * (1 - f) + layer[j + 1, i + 1] * f) * g

    out = np.zeros((n, T, T), np.float32)
    amp, total = 1.0, 0.0
    for o in range(octaves):
        size = cells * 2 ** o
        grid = rng.random((n + 2, size * 3, size * 3)).astype(np.float32)
        for i in range(n):
            v = soft(grid, size, 0.5 + 1.3 * o, i * (0.11 + 0.07 * o), 1.3 - 0.5 * (i / n) ** 0.6)
            out[i] += amp * (1 - np.abs(2 * v - 1))
        total += amp
        amp *= 0.6
    out /= total
    low, high = np.percentile(out, [3, 97])
    return np.clip((out - low) / (high - low), 0, 1)


def finish(atlas):
    """The gas of the simulation is smoother than that of a blast: the billows give the fire its dark creases and tear the smoke at its edge."""
    rng = np.random.default_rng(7)
    for first, n, cols, left, cells, creases, rags in ((0, 32, 8, 0, 9, 0.8, 0.7), (4, 16, 4, 0, 4, 0.0, 0.6), (4, 16, 4, 4, 5, 0.0, 0.75)):
        lumps = billows(rng, n, cells)
        for i in range(n):
            r, c = first + i // cols, left + i % cols
            tile = atlas[r * T:(r + 1) * T, c * T:(c + 1) * T]
            b, age = lumps[i], i / (n - 1)
            o = tile[..., 2].copy()
            k = rags * (0.35 + 0.65 * age)
            new = np.clip((o - k * (1 - b) * (1.15 - o)) / (1 - 0.35 * k), 0, 1) * smooth(0, 0.06, o)
            light = tile[..., 1] / np.maximum(o, 0.02) * (0.62 + 0.55 * b)
            tile[..., 2] = new
            tile[..., 1] = np.minimum(light, 1) * new
            if creases:
                fire = tile[..., 0] * np.minimum(1, new / np.maximum(o, 0.02) * 1.3)
                tile[..., 0] = np.clip(fire * (1 - creases + creases * 1.6 * b ** 1.2), 0, 1)
    return atlas


def heat_color(h):      # books.gdshaderinc
    c = np.stack([np.interp(h, [0, .3, .6, .85, 1], v) for v in ([.3, .8, 1, 1, 1], [.01, .1, .3, .5, .72], [0, 0, .01, .06, .3])], -1)
    return c


def save(path, arr):
    h, w = arr.shape[:2]
    img = bpy.data.images.new('out', w, h, alpha=False)
    img.colorspace_settings.name = 'Non-Color'
    img.pixels.foreach_set(np.concatenate([np.clip(arr, 0, 1), np.ones((h, w, 1))], 2)[::-1].astype(np.float32).ravel())
    img.filepath_raw, img.file_format = path, 'PNG'
    img.save()


atlas = np.zeros((8 * T, 8 * T, 3), np.float32)
keep = os.path.join(TMP, 'atlas_%s%s.npy' % (SET, '_fast' if FAST else ''))
os.makedirs(TMP, exist_ok=True)
os.chdir(TMP)      # Mantaflow writes 25 MB (waveletNoiseTile.bin) where it runs
if os.path.exists(keep) and '--only' in ARGS:
    atlas = np.load(keep)
BOOKS = {'fuel': (('jet', jet, 8, 0, 0), ('ground', ground, 4, 4, 0), ('wall', wall, 4, 4, 4)), 'blast': (('ball', ball, 8, 0, 0), ('puff', puff, 4, 4, 0), ('burst', burst, 4, 4, 4))}
for name, make, cols, row, col in BOOKS[SET]:
    if name in ONLY:
        for i, f in enumerate(make()):
            r, c = row + i // cols, col + i % cols
            atlas[r * T:(r + 1) * T, c * T:(c + 1) * T] = f
np.save(keep, atlas)
if SET == 'blast':
    atlas = finish(atlas)
save(OUT, np.sqrt(np.clip(atlas, 0, 1)))
if '--preview' in ARGS:      # as the FIRE look draws it, over a grey day and over the night
    h, l, o = atlas[..., 0], atlas[..., 1], atlas[..., 2]
    fire = heat_color(h) * (h * h * smooth(0.05, 0.6, o))[..., None] * 4.0
    pics = []
    for sky, amb in ((0.35, 1.0), (0.004, 0.02)):
        c = fire + np.array([0.05, 0.042, 0.036]) * amb * (0.3 * o + l)[..., None] + sky * (1 - o[..., None])
        c = c / (1 + 0.35 * c.max(-1, keepdims=True))
        pics.append(np.clip(c, 0, 1) ** (1 / 2.2))
    save(SHEET, np.concatenate(pics, 1)[::2, ::2])
print('flames: done', OUT, os.path.getsize(OUT))
