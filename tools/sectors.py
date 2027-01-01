#!/usr/bin/env python3
"""Writes data/sectors.json: the 29 sectors of the war (issue #105), from the map of the game.

  TILES=<local copy of all tiles> python3 tools/sectors.py     makes the list again
  python3 tools/sectors.py --check [file]                      checks a list without the map

The first run needs models/ (tools/models.mjs pull), web/node_modules, bun and NumPy. tools/sector_ground.mjs gives the ground round each
strongpoint as the player meets it; it stays in build/sectors/ until the map changes. Without TILES the tiles come as for tools/tiles.mjs.

The file: { v, m1, sectors, edges }. m = game metres, x and z on the ground, y up, 0 = the first floor of house 16.
  m1       the ids of the sectors for the playable test of milestone M1
  edges    [[id, id, [[x, z], ...]], ...] the line between two sectors that touch
  sectors  id, name [en, lv, ru], seed [x, z] (the sector of a point is that of the nearest seed), centre [x, z], area (km²), level 1..5, ring (links
           to Home), gate (can be attacked from outside), poly [[x, z], ...] (its corners are those of its neighbours), near [[id, road], ...]
    sp      { p [x, y, z], yaw } the strongpoint; yaw looks at the middle of the breach places, 0 = -z
    breach  [{ p, spots [[x, y, z, kind], ...] }, ...] where the dead climb out; kind = the number of web/src/destruction/ground.js
    gives   the gifts of a free sector (issue #112); stand [x, y, z, yaw] = the place of the tent or the vehicle
"""
import hashlib
import json
import math
import os
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'data/sectors.json'
BUILD = ROOT / 'build/sectors'

# id, name in English, Latvian and Russian, the seed, the wished strongpoint, breach places, what it gives.
# The strongpoints are those of the table in issue #105: places where people call for help, or computed ones. That of tirgonu is new: round the
# computed one only closed yards are left.
SECTORS = [
    ('home', ('Kalkūnes iela 16 (Home)', 'Kalkūnes iela 16 (mājas)', 'улица Калкунес, 16 (дом)'), (32, 5), (32, -14), 2, None),
    ('jubilejas', ('Jubilejas iela', 'Jubilejas iela', 'улица Юбилеяс'), (150, -300), (73, -156), 2, None),
    ('brick', ('Brick works, Ķieģeļu iela', 'Ķieģeļnīca, Ķieģeļu iela', 'Кирпичный завод, улица Кьегелю'), (110, -520), (49, -477), 2, 'car'),
    ('manor', ('Kalkūni manor', 'Kalkūnes muiža', 'Калкунская мыза'), (-230, -290), (-193, -262), 2, 'volunteer'),
    ('tower', ('Water tower of Randene', 'Randenes ūdenstornis', 'Водонапорная башня Рандене'), (-260, 170), (-128, 158), 2, 'lookout'),
    ('lake_road', ('Lake road farms', 'Viensētas ezera ceļa malā', 'Хутора у дороги к озеру'), (560, -60), (593, -41), 2, None),
    ('brick_end', ('End of Ķieģeļu iela', 'Ķieģeļu ielas gals', 'Конец улицы Кьегелю'), (620, -400), (423, -405), 2, 'volunteer'),
    ('south_field', ('South fields', 'Dienvidu lauki', 'Южные поля'), (520, 430), (531, 365), 3, 'car'),
    ('strad', ('Strādnieku iela, Randene', 'Strādnieku iela, Randene', 'улица Страдниеку, Рандене'), (-170, 640), (-231, 415), 3, 'volunteer'),
    ('darza', ('Dārza iela, Randene', 'Dārza iela, Randene', 'улица Дарза, Рандене'), (-780, 420), (-573, 338), 3, None),
    ('sidings', ('Railway sidings', 'Dzelzceļa rezerves ceļi', 'Запасные пути'), (-560, -330), (-453, -453), 2, 'dealer'),
    ('tirgonu', ('Tirgoņu iela', 'Tirgoņu iela', 'улица Тиргоню'), (-480, -740), (-450, -959), 3, None),
    ('transporta', ('Transporta iela', 'Transporta iela', 'улица Транспорта'), (-930, -640), (-909, -661), 3, 'volunteer'),
    ('birk', ('Birķeneļu iela crossing', 'Birķeneļu ielas pārbrauktuve', 'Переезд на улице Биркенелю'), (-1330, -90), (-1429, -33), 3, 'car'),
    ('mill', ('Ruins of the water mill', 'Ūdensdzirnavu drupas', 'Руины водяной мельницы'), (700, -690), (794, -780), 2, None),
    ('sands', ('The Sands', 'Smiltis', 'Пески'), (1230, -330), (1238, -371), 2, None),
    ('michur', ('Mičurinietis gardens', 'Dārziņi “Mičurinietis”', 'Сады «Мичуринец»'), (1390, 130), (1390, 260), 3, 'dealer'),
    ('lake', ('Mičurinieša ezers', 'Mičurinieša ezers', 'Озеро Мичуринца'), (1960, 180), (1787, 37), 3, None),
    ('galdnieki', ('Galdnieki', 'Galdnieki', 'Галдниеки'), (1220, 720), (1180, 720), 3, None),
    ('stables', ('Horse stables', 'Zirgu staļļi', 'Конюшня'), (500, 1130), (385, 1127), 3, None),
    ('papushina', ('Papušina', 'Papušina', 'Папушина'), (230, 1750), (294, 1814), 3, None),
    ('zemnieku', ('Zemnieku iela, Randene', 'Zemnieku iela, Randene', 'улица Земниеку, Рандене'), (-900, 1250), (-1184, 972), 3, 'dealer'),
    ('ziedoni', ('Ziedoņi farms', 'Ziedoņu viensētas', 'Хутора Зиедони'), (-420, 2180), (-613, 2128), 3, None),
    ('muitas', ('Muitas', 'Muitas', 'Муйтас'), (-2050, 720), (-1859, 714), 3, 'dealer'),
    ('jeruzaleme', ('Jeruzāleme fields', 'Jeruzālemes lauki', 'Поля Ерузалеме'), (-2680, -260), (-2654, -357), 3, None),
    ('bisu', ('Bišu iela, Grīva', 'Bišu iela, Grīva', 'улица Бишу, Грива'), (-1560, -1060), (-1496, -996), 3, None),
    ('martas', ('Martas iela, Grīva', 'Martas iela, Grīva', 'улица Мартас, Грива'), (-1420, -1480), (-1406, -1494), 2, 'dealer'),
    ('aptiekas', ('Aptiekas iela, Grīva', 'Aptiekas iela, Grīva', 'улица Аптиекас, Грива'), (-2080, -1420), (-2085, -1401), 3, 'car'),
    ('lielaa', ('Lielā iela by the Daugava', 'Lielā iela pie Daugavas', 'улица Лиела у Даугавы'), (-3300, -1230), (-3260, -1230), 3, 'btr'),
]
GATES = ('lielaa', 'jeruzaleme', 'muitas', 'ziedoni', 'lake')
# the sectors with live fights in M1: all land of the start of a war, and two held sectors that attack two of them
M1 = ('home', 'jubilejas', 'manor', 'tower', 'lake_road', 'south_field', 'brick', 'brick_end', 'strad', 'sidings', 'darza')
HOUSE16 = (32, 5)                    # the levels count from here

COUNT, NAMES = (24, 30), 3
LINK = 250.0                         # m: so long a border is a link without a road too
LEVELS = (450, 900, 1600, 2300)      # m from house 16: from here the next level
MOST_BYTES = 25_000 + 20_000         # the list and its spots (issues #105 and #116)

# the strongpoint
PAD, PAD_SLOPE = 9.0, 0.10           # m, the slope over the whole width
PAD_HOUSE, PAD_WATER = 9.0, 9.0      # m
PAD_FREE, PAD_BUMP = 6.0, 0.35       # m: no solid, tree or pole so near (the walls of #131 need 5.6), no ditch deeper than that in it
PAD_ROAD = 50.0                      # m: the way of a car from the road, without a gate
MOVE, AGAIN = 80, 5                  # m: the farthest move from the wished place, the step after a place without room for breach places
# the breach places
BREACH, APART = (45.0, 90.0), 60.0   # m from the strongpoint, from the next one
BEST = 75.0                          # m: nearer than that is better (issue #116)
BREACH_HOUSE, BREACH_ROAD = 6.0, 6.0
HIDDEN = 40.0                        # what a house between the strongpoint and the place counts against a metre to a house or a road
FRONT = math.radians(120)            # the largest angle between two of them, seen from the strongpoint
TOWARDS = 8.0                        # what the side of a neighbour counts
DETOUR = 1.5                         # the way on foot to the strongpoint against the straight line
# their spots (issue #116)
SPOTS, SPOT_R, SPOT_GAP, SPOT_FAR = 8, 7.0, 3.0, 25.0
SPOT_WALL, SPOT_WATER, SPOT_POLE, SPOT_SLOPE = 2.5, 4.0, 1.5, math.tan(math.radians(20))
SPOT_RAIL, SLEEPER = 1.5, 1.4        # m from the sleepers to the middle of a hole; half of the length of a sleeper
SOFT = (0, 5, 6)                     # soil, gravel, sand: asphalt and paving are legal too, but no place needs them
# the tent of a dealer, a car, the BTR: the free radius (m)
STANDS = {'dealer': 3.5, 'car': 2.8, 'btr': 5.5}
STAND, STAND_BREACH, STAND_SLOPE = (12, 60), 14.0, 0.10
STAND_ROAD, CAR = 25.0, 1.2           # m of the way of a vehicle to the road, half of its width with room
STAND_OFF = 3.0                      # m from the edge of a road
STAND_SIDE = 7.0                     # m beside the line behind the walls: new people of the squad come along it (#131)

CELL, HALF, N = 0.5, 176, 704        # the grid round a place: m, m, cells
FAR = 25.0                           # m: a longer distance to a thing does not count
CLIMB = 1.2                          # a steeper slope stops the dead
WALL, POLE, WATER, CURB, HOUSE, HIGH, GATE = 1, 2, 4, 8, 16, 32, 64      # `WHAT` of tools/sector_ground.mjs
RELIEF_ZERO, RELIEF_OFF = 114.49, 3.0                # the first floor of house 16 over the sea; the relief has one height for 8 m


# ---- geometry
def inside(poly, x, z):
    hit = False
    for (ax, az), (bx, bz) in zip(poly, poly[1:] + poly[:1]):
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            hit = not hit
    return hit


def seg_dist(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / ((dx * dx + dz * dz) or 1.0)))
    return math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dz)


def signed(poly):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1])) / 2


def centroid(poly):
    x0, z0 = poly[0]
    q = [(x - x0, z - z0) for x, z in poly]
    s = sx = sz = 0.0
    for a, b in zip(q, q[1:] + q[:1]):
        c = a[0] * b[1] - b[0] * a[1]
        s, sx, sz = s + c, sx + (a[0] + b[0]) * c, sz + (a[1] + b[1]) * c
    return x0 + sx / (3 * s), z0 + sz / (3 * s)


def crosses(a, b, c, d):
    side = lambda p, q, r: (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    return (side(a, b, c) > 0) != (side(a, b, d) > 0) and (side(c, d, a) > 0) != (side(c, d, b) > 0)


def nearest(seeds, x, z):
    """`sector_at`: the id of the nearest seed."""
    return min(seeds, key=lambda s: (seeds[s][0] - x) ** 2 + (seeds[s][1] - z) ** 2)


def cells_of(seeds, fence):
    """The ground inside the fence that is nearest to each seed: exact polygons with common corners. [[x, z, the sector behind the side that begins here], ...]"""
    corners = []

    def corner(p):
        for c in corners:
            if math.dist(c, p) < 0.02:
                return c
        corners.append((round(p[0], 1), round(p[1], 1)))
        return corners[-1]

    out = {}
    for i, a in seeds.items():
        poly = [(tuple(p), None) for p in fence]
        for j, b in seeds.items():
            if i == j:
                continue
            f = lambda p: (p[0] - (a[0] + b[0]) / 2) * (b[0] - a[0]) + (p[1] - (a[1] + b[1]) / 2) * (b[1] - a[1])
            cut = []
            for (p, side), (q, _) in zip(poly, poly[1:] + poly[:1]):
                fp, fq = f(p), f(q)
                on = lambda: tuple(p[k] + (q[k] - p[k]) * fp / (fp - fq) for k in (0, 1))
                if fp <= 0:
                    cut.append((p, side))
                    if fq > 0:
                        cut.append((on(), j))
                elif fq <= 0:
                    cut.append((on(), side))
            poly = cut
        out[i] = [(*corner(p), side) for p, side in poly]
    return out


def level_of(p):
    return 1 + sum(math.dist((p[0], p[2]), HOUSE16) >= d for d in LEVELS)


def rings(near):
    ring, todo = {'home': 0}, ['home']
    for a in todo:
        for b in near.get(a, ()):
            if b not in ring:
                ring[b] = ring[a] + 1
                todo.append(b)
    return ring


# ---- the check of a list, without the map
def check(data):
    """What is wrong in a list, as lines of text; [] = it is good."""
    out = []
    rows = {s['id']: s for s in data['sectors']}
    if len(rows) != len(data['sectors']):
        out.append('two sectors have the same id')
    if not COUNT[0] <= len(rows) <= COUNT[1]:
        out.append(f'{len(rows)} sectors, not {COUNT[0]} to {COUNT[1]}')
    if 'home' not in rows or sum(s['ring'] == 0 for s in rows.values()) != 1:
        return out + ['there is not exactly one Home']
    names = [n for s in rows.values() for n in set(s['name'])]
    for s in rows.values():
        if len(s['name']) != NAMES or not all(s['name']) or any(names.count(n) > 1 for n in s['name']):
            out.append(f'{s["id"]}: it needs {NAMES} names that no other sector has')

    # the ground: each side of a polygon is the side of one neighbour in the other direction, or a part of the fence
    sides = {}
    for i, s in rows.items():
        poly = [tuple(p) for p in s['poly']]
        if not 4 <= len(poly) <= 12:
            out.append(f'{i}: {len(poly)} corners')
        if signed(poly) <= 0:
            out.append(f'{i}: the corners go the wrong way round')
        for a, b in zip(poly, poly[1:] + poly[:1]):
            if (a, b) in sides:
                out.append(f'{i} and {sides[a, b]} lie over each other at {a}')
            sides[a, b] = i
        if abs(signed(poly) / 1e6 - s['area']) > 0.006 or math.dist(centroid(poly), s['centre']) > 1.5:
            out.append(f'{i}: the area or the centre is not that of its polygon')
    fence = {a: b for a, b in sides if (b, a) not in sides}
    ring = [next(iter(fence))] if fence else []
    while ring and fence.get(ring[-1]) not in (None, ring[0]) and len(ring) <= len(fence):
        ring.append(fence[ring[-1]])
    if len(ring) != len(fence) or not ring or fence.get(ring[-1]) != ring[0]:
        out.append('the sectors leave a gap or lie over each other: their outer sides are not one closed line')
    elif abs(signed(ring) - sum(signed([tuple(p) for p in s['poly']]) for s in rows.values())) > 1:
        out.append('the areas of the sectors are not the area inside the fence')
    lines = defaultdict(set)
    for (a, b), i in sides.items():
        if (b, a) in sides:
            lines[frozenset((i, sides[b, a]))].add(frozenset((a, b)))
    told = {frozenset(e[:2]): {frozenset(map(tuple, q)) for q in zip(e[2], e[2][1:])} for e in data['edges']}
    if told != lines or len(told) != len(data['edges']):
        out.append('the edges are not the common sides of the polygons')

    # the links
    near = {i: dict(s['near']) for i, s in rows.items()}
    for i, of in near.items():
        for j, road in of.items():
            if j not in rows or j == i:
                out.append(f'{i}: a link to {j}, which is no other sector')
            elif near[j].get(i) != road:
                out.append(f'{i} and {j}: the link is not the same from both sides')
            elif frozenset((i, j)) not in lines:
                out.append(f'{i} and {j}: a link without a common border')
        if len(of) != len(rows[i]['near']) or not 2 <= len(of) <= 6:
            out.append(f'{i}: {len(rows[i]["near"])} links, not 2 to 6 different ones')
    ring_of = rings(near)
    if len(ring_of) != len(rows):
        out.append(f'no way from Home to {sorted(set(rows) - set(ring_of))}')
    for pair, line in lines.items():
        i, j = sorted(pair)
        if sum(math.dist(*q) for q in line) >= LINK and j not in near[i]:
            out.append(f'{i} and {j}: a long border without a link')

    seeds = {i: s['seed'] for i, s in rows.items()}
    outer = {i for (a, b), i in sides.items() if (b, a) not in sides}
    for i, s in rows.items():
        poly, sp = s['poly'], s['sp']['p']
        own = lambda p: nearest(seeds, p[0], p[2]) == i and inside(poly, p[0], p[2])
        flat = lambda p, q: math.dist((p[0], p[2]), (q[0], q[2]))
        if not inside(poly, *s['seed']):
            out.append(f'{i}: the seed is not in the sector')
        if s['ring'] != ring_of.get(i):
            out.append(f'{i}: the ring is not the number of links to Home')
        if s['level'] != level_of(sp):
            out.append(f'{i}: the level does not fit the distance')
        if s['gate'] and i not in outer:
            out.append(f'{i}: a gate that does not touch the fence')
        if not own(sp):
            out.append(f'{i}: the strongpoint is not in the sector')
        if not 2 <= len(s['breach']) <= 3:
            out.append(f'{i}: {len(s["breach"])} breach places, not 2 or 3')
            continue
        for n, b in enumerate(s['breach'], 1):
            p, spots, here = b['p'], b['spots'], f'{i}, breach place {n}'
            if not own(p):
                out.append(f'{here}: not in the sector')
            if not BREACH[0] <= flat(p, sp) <= BREACH[1]:
                out.append(f'{here}: {flat(p, sp):.0f} m from the strongpoint')
            if any(flat(p, q['p']) < APART for q in s['breach'] if q is not b):
                out.append(f'{here}: another one is nearer than {APART:.0f} m')
            if len(spots) < SPOTS:
                out.append(f'{here}: {len(spots)} spots, not {SPOTS}')
            if any(flat(q, p) > SPOT_R or flat(q, sp) < SPOT_FAR or not own(q) or q[3] not in SOFT for q in spots):
                out.append(f'{here}: a spot is too far away, too near the strongpoint, in another sector or not on soft ground')
            if any(flat(q, r) < SPOT_GAP for k, q in enumerate(spots) for r in spots[:k]):
                out.append(f'{here}: two spots are nearer than {SPOT_GAP:.0f} m')
        x, z = (sum(b['p'][k] for b in s['breach']) / len(s['breach']) - sp[k] for k in (0, 2))
        if abs(math.remainder(s['sp']['yaw'] - math.atan2(-x, -z), math.tau)) > 0.02:
            out.append(f'{i}: the strongpoint does not look at its breach places')
        if ('stand' in s) != any(g in STANDS for g in s['gives']) or ('stand' in s and not own(s['stand'])):
            out.append(f'{i}: the place of the gift is missing or in another sector')
    if sum(s['gate'] for s in rows.values()) != len(GATES):
        out.append(f'there are not {len(GATES)} gates')
    m1 = data['m1']
    if not 5 <= len(set(m1)) == len(m1) <= 11 or 'home' not in m1 or not set(m1) <= set(rows):
        out.append('the test of M1 needs 5 to 11 sectors with Home')
    elif len(rings({i: [j for j in near[i] if j in m1] for i in m1})) != len(m1):
        out.append('the sectors of the test of M1 do not hang together')
    return out


# ---- the ground of the game
class Ground:
    """The ground round a place, n x n cells: `h` the heights, `kind`, `what` (tools/sector_ground.mjs)."""

    def __init__(self, x0, z0, h, kind, what, own, houses=(), waters=(), roads=(), rails=()):
        import numpy as np
        self.np, self.x0, self.z0, self.n, self.h, self.kind = np, x0, z0, len(h), h, kind
        at = (np.arange(self.n) + 0.5) * CELL
        self.x, self.z = np.meshgrid(x0 + at, z0 + at)
        self.none = np.isnan(h)
        house, water, road, mine = (what & HOUSE) > 0, (what & WATER) > 0, np.zeros(h.shape, bool), np.zeros(h.shape, bool)
        for ring in houses:
            self.fill(house, ring)
            self.draw(house, ring + ring[:1], CELL * 0.71)
        for ring in waters:
            self.fill(water, ring)
        for pts, half in roads:
            self.draw(road, pts, half)
        self.fill(mine, own)
        self.wall, self.pole, self.water = house | ((what & WALL) > 0), (what & POLE) > 0, water
        self.high, self.gate, self.road = house | ((what & HIGH) > 0), (what & GATE) > 0, road
        # m to the next one, at most FAR
        self.to_house, self.to_water, self.to_road, self.to_wall, self.to_pole = (self.away(m) for m in (house, water, road, self.wall | self.none, self.pole))
        gx, gz = np.gradient(np.where(self.none, 0, h), CELL)
        self.rise = np.hypot(gx, gz)
        # the cells where a burrow can open (the table of issue #116; free sky: no solid at any height)
        self.legal = mine & np.isin(kind, SOFT) & (self.to_wall >= SPOT_WALL) & (self.to_pole >= SPOT_POLE) & (self.to_water >= SPOT_WATER)
        track = np.zeros(h.shape, bool)
        for pts in rails:
            self.draw(track, pts, SLEEPER)
        self.legal &= self.away(track) >= SPOT_RAIL
        self.legal &= self.away((self.rise > SPOT_SLOPE) | ((what & CURB) > 0)) >= 1.0

    def part(self, pts, r=0.0):
        """The cells round some points."""
        lo = lambda v, v0: min(self.n, max(0, int((v - r - v0) / CELL) - 1))
        hi = lambda v, v0: min(self.n, max(0, int((v + r - v0) / CELL) + 2))
        return slice(lo(min(p[1] for p in pts), self.z0), hi(max(p[1] for p in pts), self.z0)), slice(lo(min(p[0] for p in pts), self.x0), hi(max(p[0] for p in pts), self.x0))

    def fill(self, mask, ring):
        """Adds the cells in a polygon."""
        c = self.part(ring)
        x, z = self.x[c], self.z[c]
        hit = self.np.zeros(x.shape, bool)
        for a, b in zip(ring, ring[1:] + ring[:1]):
            if a[1] != b[1]:
                k = slice(*self.np.searchsorted(z[:, 0], sorted((a[1], b[1])))) if x.size else slice(0)      # the rows between its ends
                hit[k] ^= x[k] < (b[0] - a[0]) * (z[k] - a[1]) / (b[1] - a[1]) + a[0]
        mask[c] |= hit

    def draw(self, mask, pts, r):
        """Adds the cells in `r` m of a line."""
        for a, b in zip(pts, pts[1:]):
            c = self.part((a, b), r)
            x, z, dx, dz = self.x[c], self.z[c], b[0] - a[0], b[1] - a[1]
            t = self.np.clip(((x - a[0]) * dx + (z - a[1]) * dz) / ((dx * dx + dz * dz) or 1), 0, 1)
            mask[c] |= self.np.hypot(x - a[0] - t * dx, z - a[1] - t * dz) <= r

    def away(self, mask):
        """m from each cell to the next cell of the mask, from edge to edge (never too much), at most FAR."""
        np, n, most = self.np, self.n, int(FAR / CELL)
        i = np.arange(n, dtype='f4')
        left = np.maximum.accumulate(np.where(mask, i, -1e4), 1)
        right = np.minimum.accumulate(np.where(mask, i, 1e5)[:, ::-1], 1)[:, ::-1]
        row = np.maximum(np.minimum(i - left, right - i) - 1, 0) ** 2
        out = row.copy()
        for v in range(1, most + 2):
            np.minimum(out[v:], row[:-v] + (v - 1) ** 2, out=out[v:])
            np.minimum(out[:-v], row[v:] + (v - 1) ** 2, out=out[:-v])
        return np.minimum(np.sqrt(out) * CELL, FAR)

    def cell(self, p):
        return int((p[1] - self.z0) / CELL), int((p[0] - self.x0) / CELL)

    def y(self, p):
        np = self.np
        fx, fz = (p[0] - self.x0) / CELL - 0.5, (p[1] - self.z0) / CELL - 0.5
        i, k = int(fx), int(fz)
        u, v = fx - i, fz - k
        q = self.h[k:k + 2, i:i + 2]
        return float(q[0, 0] * (1 - u) * (1 - v) + q[0, 1] * u * (1 - v) + q[1, 0] * (1 - u) * v + q[1, 1] * u * v) if np.isfinite(q).all() else math.nan

    def slope(self, p, r=PAD):
        """The largest difference of two opposite points at `r` m, for each metre between them; inf = there is no ground."""
        ring = [self.y((p[0] + r * math.cos(a * math.tau / 24), p[1] + r * math.sin(a * math.tau / 24))) for a in range(24)]
        return max(abs(a - b) for a, b in zip(ring, ring[12:])) / (2 * r) if all(map(math.isfinite, ring)) else math.inf

    def bump(self, p, r=PAD_FREE):
        """How far the ground in `r` m goes from a plane."""
        np = self.np
        c = self.part((p,), r)
        x, z = self.x[c] - p[0], self.z[c] - p[1]
        m = np.hypot(x, z) <= r
        a = np.stack([x[m], z[m], np.ones(m.sum())], 1)
        y = self.h[c][m].astype(float)
        return float(np.abs(a @ np.linalg.lstsq(a, y, rcond=None)[0] - y).max()) if np.isfinite(y).all() else math.inf

    def pad_faults(self, p):
        """Why a strongpoint cannot stand here."""
        c = self.cell(p)
        out = [f'{name} at {to[c]:.1f} m' for name, to, least in (('a house', self.to_house, PAD_HOUSE), ('water', self.to_water, PAD_WATER), ('a solid thing', self.to_wall, PAD_FREE), ('a tree or a pole', self.to_pole, PAD_FREE)) if to[c] < least]
        slope, bump = self.slope(p), self.bump(p)
        if not slope < PAD_SLOPE:
            out.append(f'a slope of {slope * 100:.1f} %' if slope < math.inf else 'a hole in the ground')
        if PAD_BUMP < bump < math.inf:
            out.append(f'uneven by {bump:.2f} m')
        return out

    def ways(self, start, by='leap'):
        """The length of the way from each cell to the start (a point or a mask), m, at most 8 % too short, inf = none. `leap`: the dead leap over a
        fence; `foot`: a person goes through the gates; `car`: no gate, and room for a car."""
        np, n = self.np, self.n
        free = {'leap': ~self.high, 'foot': ~self.wall | self.gate, 'car': np.minimum(self.to_wall, self.to_pole) >= CAR}[by] & ~self.pole & ~self.water & ~self.none & (self.rise < CLIMB)
        free[0] = free[-1] = free[:, 0] = free[:, -1] = False
        way = np.full(n * n, np.inf)
        front = np.flatnonzero(start & free) if isinstance(start, np.ndarray) else np.array([self.cell(start)[0] * n + self.cell(start)[1]])
        free = free.ravel()
        d = 0.0
        while len(front):
            way[front] = d
            free[front] = False
            # straight and diagonal steps in turn: a circle becomes an octagon
            steps = (1, -1, n, -n, n + 1, n - 1, -n + 1, -n - 1) if int(d / CELL) % 2 else (1, -1, n, -n)
            front = np.unique(np.concatenate([front + s for s in steps]))
            front = front[free[front]]
            d += CELL
        return way.reshape(n, n)


def spots_at(g, c):
    """8 legal spots in 7 m round a breach place, one 3 m from the next, the nearest first. None = there are not so many."""
    k, i = g.cell(c)
    r = int(SPOT_R / CELL) + 1
    kk, ii = g.np.nonzero(g.legal[k - r:k + r + 1, i - r:i + r + 1])
    cells = [(float(g.x[0, a + i - r]), float(g.z[b + k - r, 0])) for a, b in zip(ii.tolist(), kk.tolist())]
    out = []
    for q in sorted(cells, key=lambda q: (math.dist(c, q), q)):
        if math.dist(c, q) <= SPOT_R and all(math.dist(q, o) >= SPOT_GAP for o in out):
            out.append(q)
            if len(out) == SPOTS:
                return out
    return None


def breaches(g, sp, want, looks):
    """The breach places of a strongpoint: [(point, spots, whether the strongpoint sees it)], fewer than `want` when there is no room. The best is open ground on the side of a neighbour."""
    np = g.np
    dx, dz = g.x - sp[0], g.z - sp[1]
    far = np.hypot(dx, dz)
    ok = g.legal & (far >= BREACH[0] + 0.5) & (far <= BREACH[1] - 0.5) & (g.to_house >= BREACH_HOUSE) & (g.to_road >= BREACH_ROAD)
    ok[np.arange(g.n) % 4 > 0] = False      # a grid of 2 m
    ok[:, np.arange(g.n) % 4 > 0] = False
    if not ok.any():
        return []
    way = g.ways(sp)
    ok &= (way <= DETOUR * far) & (g.ways(sp, 'foot') < np.inf)      # a player walks to the hole to shut it: no closed yard
    turn = np.arctan2(dz, dx)
    good = g.to_house + g.to_road + TOWARDS * np.max([np.cos(turn - w) for w in looks], axis=0) - np.maximum(far - BEST, 0)
    kk, ii = np.nonzero(ok)
    # a hole behind a house: nobody at the strongpoint can fire at it
    t = np.linspace(0, 1, 2 * int(BREACH[1]))[:, None]
    line = ((sp[1] + t * dz[kk, ii] - g.z0) / CELL).astype(int), ((sp[0] + t * dx[kk, ii] - g.x0) / CELL).astype(int)
    seen = ~g.high[line].any(0)
    rows = sorted(zip((HIDDEN * ~seen - good[kk, ii]).round(3).tolist(), g.x[kk, ii].tolist(), g.z[kk, ii].tolist(), seen.tolist()))
    best = []
    # all in front of the walls; where this is not possible, on more sides
    for front in (FRONT, math.pi):
        out = []
        for _, x, z, open_ in rows:
            p, w = (x, z), math.atan2(z - sp[1], x - sp[0])
            if all(math.dist(p, q[0]) >= APART and abs(math.remainder(w - math.atan2(q[0][1] - sp[1], q[0][0] - sp[0]), math.tau)) <= front for q in out):
                spots = spots_at(g, p)
                if spots and all(way[g.cell(q)] < math.inf for q in spots):
                    out.append((p, spots, open_))
                    if len(out) == want:
                        return out
        best = max(best, out, key=len)
    return best


def grid_of(windows, tiles):
    """The files of tools/sector_ground.mjs; they are made again when the map, the page code or the windows change."""
    text = json.dumps(windows)
    code = [ROOT / 'web/tiles.json', ROOT / 'models.lock.json', ROOT / 'tools/sector_ground.mjs', *sorted((ROOT / 'web/src').rglob('*.js'))]
    key = hashlib.sha256(b''.join([text.encode()] + [p.read_bytes() for p in code])).hexdigest()[:12]
    out = BUILD / key
    if not (out / 'done').exists():
        out.mkdir(parents=True, exist_ok=True)
        (out / 'jobs.json').write_text(json.dumps({'cell': CELL, 'out': str(out), 'windows': windows}))
        subprocess.run(['bun', str(ROOT / 'tools/sector_ground.mjs'), str(out / 'jobs.json')], check=True, cwd=ROOT, env={**os.environ, **({'TILES': tiles} if tiles else {})})
        (out / 'done').touch()
    return out


def make():
    """(the list, lines about what the tool did, faults)"""
    import numpy as np
    meta = json.loads((ROOT / 'models/town_meta.json').read_text(encoding='utf-8'))
    pairs = lambda l: [(l[i] / 10, l[i + 1] / 10) for i in range(0, len(l), 2)]
    fence = [tuple(p) for p in meta['polygon']]
    if signed(fence) < 0:
        fence.reverse()
    seeds = {s[0]: s[2] for s in SECTORS}
    cells = cells_of(seeds, fence)
    roads = [(pairs(r['pts']), r['w'] / 2) for r in meta['roads'] if r['cls'] != 'path']
    rails = [pairs(r['pts']) for r in meta['rails']]
    sides = defaultdict(list)
    for i, poly in cells.items():
        for (ax, az, j), (bx, bz, _) in zip(poly, poly[1:] + poly[:1]):
            if j and list(seeds).index(i) < list(seeds).index(j):
                sides[i, j].append(((ax, az), (bx, bz)))
    near, edges = {i: {} for i in seeds}, []
    for (i, j), line in sorted(sides.items(), key=lambda e: [list(seeds).index(k) for k in e[0]]):
        road = any(crosses(a, b, c, d) for a, b in line for pts, _ in roads for c, d in zip(pts, pts[1:]))
        assert all(p[1] == q[0] for p, q in zip(line, line[1:])), f'{i} and {j} touch at two places'
        edges.append([i, j, [line[0][0], *[q for _, q in line]]])
        if road or sum(math.dist(*q) for q in line) >= LINK:
            near[i][j] = near[j][i] = road
    ring = rings(near)
    houses, waters = [pairs(h['p']) for h in meta['houses'] if not h.get('gone')], [pairs(r) for w in meta['water'] for r in w['rings'] if len(r) >= 6]

    out = grid_of([{'id': s[0], 'x0': s[3][0] - HALF, 'z0': s[3][1] - HALF, 'n': N} for s in SECTORS], os.environ.get('TILES'))
    raw = (ROOT / 'models/town_relief.bin').read_bytes()
    rx, rz, step, nx, nz = np.frombuffer(raw[:10], '<i2').tolist()
    relief = np.frombuffer(raw[10:], '<i2').reshape(nz, nx) / 10 - RELIEF_ZERO

    rows, notes, faults = [], [], []
    for id_, name, seed, wish, want, gift in SECTORS:
        x0, z0 = wish[0] - HALF, wish[1] - HALF
        raw = (out / f'{id_}.bin').read_bytes()
        part = lambda a, b, t: np.frombuffer(raw[a * N * N:b * N * N], t).reshape(N, N).copy()
        poly = [c[:2] for c in cells[id_]]
        own = lambda p: nearest(seeds, *p) == id_ and inside(poly, *p)
        touch = lambda pts, r=0: min(p[0] for p in pts) - r < x0 + 2 * HALF and max(p[0] for p in pts) + r > x0 and min(p[1] for p in pts) - r < z0 + 2 * HALF and max(p[1] for p in pts) + r > z0
        g = Ground(x0, z0, part(0, 4, '<f4'), part(4, 5, 'u1'), part(5, 6, 'u1'), poly, [r for r in houses if touch(r)], [r for r in waters if touch(r)], [r for r in roads if touch(*r)], [r for r in rails if touch(r, SLEEPER)])
        looks = lambda q: [math.atan2(seeds[j][1] - q[1], seeds[j][0] - q[0]) for j in near[id_]]
        from_road = g.ways(g.road, 'car')
        why = g.pad_faults(wish)
        found, tried, level = (wish, []), [], level_of((wish[0], 0, wish[1]))      # a move does not change the difficulty
        # the nearest place that is legal and has room for its breach places
        for q in sorted(((x, z) for x in range(wish[0] - MOVE, wish[0] + MOVE + 1) for z in range(wish[1] - MOVE, wish[1] + MOVE + 1) if math.dist((x, z), wish) <= MOVE), key=lambda q: (math.dist(q, wish), q)):
            c = g.cell(q)
            if level_of((q[0], 0, q[1])) != level or g.to_house[c] < PAD_HOUSE or g.to_water[c] < PAD_WATER or min(g.to_wall[c], g.to_pole[c]) < PAD_FREE or any(math.dist(q, t) < AGAIN for t in tried) or not own(q) or g.pad_faults(q):
                continue
            if from_road[c] > PAD_ROAD:
                if q == wish:
                    why = ['no way for a car from a road' if from_road[c] == math.inf else f'a car needs {from_road[c]:.0f} m from the road']
                tried.append(q)
                continue
            got = breaches(g, q, want, looks(q))
            if q == wish and len(got) < want:
                why = [f'room for {len(got)} breach places']
            if len(got) > len(found[1]):
                found = q, got
            if len(got) == want:
                break
            tried.append(q)
        sp, got = found
        if len(got) < want:
            faults.append(f'{id_}: {len(got)} breach places, not {want}, in {MOVE} m; the wished place: {", ".join(why) or "good"}')
            if len(got) < 2:
                continue
        p3 = lambda p: [round(p[0], 2), round(g.y(p), 2), round(p[1], 2)]
        mx, mz = (sum(b[0][k] for b in got) / len(got) - sp[k] for k in (0, 1))
        row = {'id': id_, 'name': list(name), 'seed': list(seed), 'centre': [round(v) for v in centroid(poly)], 'area': round(signed(poly) / 1e6, 2), 'level': 0, 'ring': ring[id_],
               'gate': id_ in GATES, 'sp': {'p': p3(sp), 'yaw': round(math.atan2(-mx, -mz), 2)},
               'breach': [{'p': p3(p), 'spots': [[*p3(q), int(g.kind[g.cell(q)])] for q in spots]} for p, spots, _ in got],
               'near': [[j, road] for j, road in near[id_].items()], 'poly': [list(p) for p in poly], 'gives': [gift] if gift else []}
        row['level'] = level_of(row['sp']['p'])
        if gift in STANDS:
            at = stand(g, sp, [b[0] for b in got], own, gift, (mx, mz), from_road)
            if at:
                row['stand'] = [*p3(at), round(math.atan2(at[0] - sp[0], at[1] - sp[1]), 2)]
            else:
                faults.append(f'{id_}: no place for the {gift}')
        for p in [row['sp']['p']] + [b['p'] for b in row['breach']]:
            off = p[1] - relief[round((p[2] - rz) / step), round((p[0] - rx) / step)]
            if abs(off) > RELIEF_OFF:
                faults.append(f'{id_}: the height at {p} is {off:.1f} m from the relief')
        rows.append(row)
        c = g.cell(sp)
        notes.append(f'{id_:12} {str(sp):15} moved {math.dist(sp, wish):4.1f} m  slope {g.slope(sp) * 100:4.1f} %  uneven {g.bump(sp):.2f} m  house {g.to_house[c]:4.1f}  water {g.to_water[c]:4.1f}  solid {g.to_wall[c]:4.1f}  tree {g.to_pole[c]:4.1f} m  '
                     f'breach {" ".join(str(round(math.dist(b[0], sp))) + ("" if b[2] else " (hidden)") for b in got)} m, middle {math.hypot(mx, mz):.0f} m' + (f'  the wished place: {", ".join(why)}' if sp != wish else ''))
    return {'v': 1, 'm1': list(M1), 'sectors': rows, 'edges': edges}, notes, faults


def stand(g, sp, places, own, gift, front, from_road):
    """The place of a tent or a vehicle: near the strongpoint, behind its walls when there is room; a vehicle at a road."""
    way, far, rows = g.ways(sp, 'foot'), math.hypot(*front), []
    for x in range(-STAND[1], STAND[1] + 1, 2):
        for z in range(-STAND[1], STAND[1] + 1, 2):
            p, d = (sp[0] + x, sp[1] + z), math.hypot(x, z)
            if STAND[0] <= d <= STAND[1] and abs(x * front[1] - z * front[0]) >= STAND_SIDE * far and own(p) and all(math.dist(p, b) >= STAND_BREACH for b in places):
                rows.append((d + (15 if x * front[0] + z * front[1] > 0 else 0), p))
    for _, p in sorted(rows):
        c = g.cell(p)
        near = way[c] <= 2 * math.dist(p, sp) and (gift == 'dealer' or from_road[c] <= STAND_ROAD)
        if near and min(g.to_wall[c], g.to_pole[c], g.to_water[c]) >= STANDS[gift] and g.to_road[c] >= STAND_OFF and g.slope(p, STANDS[gift]) < STAND_SLOPE:
            return p
    return None


def text_of(data):
    row = lambda v: json.dumps(v, ensure_ascii=False, separators=(',', ':'))
    return f'{{"v":{data["v"]},"m1":{row(data["m1"])},\n"sectors":[\n' + ',\n'.join(map(row, data['sectors'])) + '\n],\n"edges":[\n' + ',\n'.join(map(row, data['edges'])) + '\n]}\n'


def main(args):
    if args[:1] == ['--check']:
        faults = check(json.loads(Path(args[1] if len(args) > 1 else OUT).read_text(encoding='utf-8')))
        print('\n'.join(faults) or 'the list is good')
        return 1 if faults else 0
    data, notes, faults = make()
    text = text_of(data)
    print('\n'.join(notes))
    faults += check(json.loads(text))
    if len(text.encode()) > MOST_BYTES:
        faults.append(f'{len(text.encode())} bytes, more than {MOST_BYTES}')
    if faults:
        print('\n'.join(['', 'NOT WRITTEN:'] + faults), file=sys.stderr)
        return 1
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(text, encoding='utf-8')
    print(f'{OUT.relative_to(ROOT)}: {len(data["sectors"])} sectors, {sum(len(s["near"]) for s in data["sectors"]) // 2} links, {sum(len(s["breach"]) for s in data["sectors"])} breach places, {len(text.encode())} bytes')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
