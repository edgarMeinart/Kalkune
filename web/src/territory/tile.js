// One tile of the territory for the game (docs/original-agents.md, sections 2j, 2s, 2v, 2w): the base tile, the detailed
// houses and streets and the waters become one. The rules are those of townWorker.js of the old game; the answer has the
// buffers of the surfaces, the squares of the collision, the rows of the parts, the things that fall, the height field.
import OFF from './townOff.json';            // posts of the tiles that stand on a carriageway
import { createPack } from '../pack.js';
import { agesOf, OUTSIDE, stains } from './age.js';
import { borderOf, onBorder } from './border.js';
import { cityOwns, fenceInRiver, hidesCity, nearCity, onBridge, withoutCity } from './citySide.js';
import { trisOf } from './cuts.js';
import { layerOf, numberOf } from './materials.js';
import { openHedges } from './hedges.js';
import { packHouses } from './houses.js';
import { readTile } from './readTile.js';
import { byGround, colorBeside, cornersOf, meshOf, scraps, smoothEdge } from './roadEdge.js';
import { solids } from './solid.js';
import { packed, surfaces } from './surface.js';
import { ownWalls, thingsOf } from './thingKinds.js';
import { fromAxis, packInstances, packThings, spanOf } from './things.js';
import { ROAD_GROUND } from './siteRoads.js';
import { onRelief, reliefOf } from '../yardGround.js';

const COLS = 32;                 // columns of the search across a tile
const HF_N = 129;                // height field nodes across a tile (2 m)
const PANEL = 2.5, PANEL_H = 2.0, PANEL_T = 0.12, SLEEPER = 0.6;
const KEEP = 1024, PART = 1023;      // `_FEATURE_ID_1` of the detail files
export const KEEP_BIT = 1 << 19;     // the holes never cut this surface
const GROUND = /^solid__W_\d+_\d+_ground$/;
const WATERS = new Set(['lake', 'river', 'flow']);      // whole: they are sorted by their middle
const GRASS = new Set(['k16_tinhabitedgrass', 'k16_sands_turf']);


/** The height field of the tile from the ground mesh (NaN where no ground face is: the site rectangle). */
export function heightField(meshes, tile) {
  const hf = new Float32Array(HF_N * HF_N).fill(NaN);
  const ground = meshes.filter((m) => GROUND.test(m.name) || m.name.startsWith('solid__wt_'));      // with the beds of the waters
  if (!ground.length) return hf;
  const cell = tile.size / (HF_N - 1);          // the nodes 2 m apart, the last one on the far edge (hfAt, terrain.addGrid)
  const { x0, z0, size } = tile;
  // the ground triangles by 8 m column
  const colOf = (x, z) => Math.min(COLS - 1, Math.max(0, Math.floor((x - x0) / size * COLS))) * COLS + Math.min(COLS - 1, Math.max(0, Math.floor((z - z0) / size * COLS)));
  const cols = new Map();
  for (const m of ground) {
    const { pos, idx } = m;
    for (let t = 0; t < idx.length; t += 3) {
      const a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
      const xa = pos[a], za = pos[a + 2], xb = pos[b], zb = pos[b + 2], xc = pos[c], zc = pos[c + 2];
      const i0 = Math.floor((Math.min(xa, xb, xc) - x0) / size * COLS), i1 = Math.floor((Math.max(xa, xb, xc) - x0) / size * COLS);
      const k0 = Math.floor((Math.min(za, zb, zc) - z0) / size * COLS), k1 = Math.floor((Math.max(za, zb, zc) - z0) / size * COLS);
      for (let i = Math.max(0, i0); i <= Math.min(COLS - 1, i1); i++) for (let k = Math.max(0, k0); k <= Math.min(COLS - 1, k1); k++) {
        const key = i * COLS + k;
        let l = cols.get(key);
        if (!l) cols.set(key, l = []);
        l.push(m, t);
      }
    }
  }
  const eps = 1e-6;
  for (let kz = 0; kz < HF_N; kz++) {
    const z = z0 + Math.min(kz * cell, size - 0.001);
    for (let ix = 0; ix < HF_N; ix++) {
      const x = x0 + Math.min(ix * cell, size - 0.001);
      const l = cols.get(colOf(x, z));
      if (!l) continue;
      for (let q = 0; q < l.length; q += 2) {
        const m = l[q], t = l[q + 1], pos = m.pos, idx = m.idx;
        const a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
        const xa = pos[a], za = pos[a + 2], xb = pos[b], zb = pos[b + 2], xc = pos[c], zc = pos[c + 2];
        const d = (zb - zc) * (xa - xc) + (xc - xb) * (za - zc);
        if (Math.abs(d) < 1e-12) continue;
        const l0 = ((zb - zc) * (x - xc) + (xc - xb) * (z - zc)) / d;
        const l1 = ((zc - za) * (x - xc) + (xa - xc) * (z - zc)) / d;
        const l2 = 1 - l0 - l1;
        if (l0 < -eps || l1 < -eps || l2 < -eps) continue;
        hf[kz * HF_N + ix] = l0 * pos[a + 1] + l1 * pos[b + 1] + l2 * pos[c + 1];
        break;
      }
    }
  }
  return hf;
}

function hfAt(hf, tile, x, z) {
  const cell = tile.size / (HF_N - 1);
  const fx = Math.min(HF_N - 1.000001, Math.max(0, (x - tile.x0) / cell)), fz = Math.min(HF_N - 1.000001, Math.max(0, (z - tile.z0) / cell));
  const i = Math.floor(fx), k = Math.floor(fz), tx = fx - i, tz = fz - k, a = k * HF_N + i;
  const v = (hf[a] * (1 - tx) + hf[a + 1] * tx) * (1 - tz) + (hf[a + HF_N] * (1 - tx) + hf[a + HF_N + 1] * tx) * tz;
  if (v === v) return v;
  // a node inside the site rectangle: the nearest node with a value
  for (const q of [a, a + 1, a + HF_N, a + HF_N + 1]) if (hf[q] === hf[q]) return hf[q];
  return 0;
}

/** The instances of the parts of a tile from its extras: Float32Array(n × 16) per part, and the fence boxes. */
function instances(extras, hf, tile) {
  const out = { fence_panel: [], fence_pillar: [], sleeper: [], pole: [], sign: [], barrier: [] };
  const boxes = [];          // the collision of the fence: [x, y, z, yaw, len]
  for (const f of extras.fence ?? []) {
    const [ax, az] = f.a, [bx, bz] = f.b;
    const L = Math.hypot(bx - ax, bz - az);
    if (L < 1e-3) continue;
    const ux = (bx - ax) / L, uz = (bz - az) / L;
    const yaw = Math.atan2(-uz, ux);
    const first = (PANEL - (f.s0 % PANEL) + PANEL) % PANEL;      // the first panel joint after a
    let s = first === PANEL ? 0 : first;
    if (f.s0 === 0) s = 0;
    const pillarAt = (sp) => {
      const px = ax + ux * sp, pz = az + uz * sp;
      out.fence_pillar.push(px, hfAt(hf, tile, px, pz) - 0.1, pz, yaw, 1);
    };
    while (s < L - 1e-6) {
      let len = PANEL;
      if (f.end && s + PANEL > L) len = L - s;          // the last panel of a polygon edge
      if (len < 0.4) break;
      const cx = ax + ux * (s + len / 2), cz = az + uz * (s + len / 2);
      const y = hfAt(hf, tile, cx, cz) - 0.1;
      out.fence_panel.push(ax + ux * s, y, az + uz * s, yaw, len / PANEL);
      boxes.push(cx, y, cz, yaw, len);
      pillarAt(s);
      if (f.end && s + len >= L - 1e-6) pillarAt(L);
      s += len;
    }
  }
  for (const r of extras.rails ?? []) {
    const pts = r.pts;
    let s = 0, next = (SLEEPER - (r.s0 % SLEEPER) + SLEEPER) % SLEEPER;
    for (let i = 0; i + 1 < pts.length; i++) {
      const [ax, az] = pts[i], [bx, bz] = pts[i + 1];
      const L = Math.hypot(bx - ax, bz - az);
      if (L < 1e-6) continue;
      const ux = (bx - ax) / L, uz = (bz - az) / L;
      const yaw = Math.atan2(-uz, ux);               // the long side of the sleeper (local z) across the track
      while (next <= s + L) {
        const t = next - s;
        const px = ax + ux * t, pz = az + uz * t;
        out.sleeper.push(px, hfAt(hf, tile, px, pz) - 0.06, pz, yaw, 1);      // its top 2 cm over the foot of the rails
        next += SLEEPER;
      }
      s += L;
    }
  }
  for (const [k, rows] of Object.entries(extras.inst ?? {})) {
    if (!out[k]) continue;
    for (const [x, y, z, yaw] of rows) out[k].push(x, y, z, yaw, 1);
  }
  // the same rows as those of the detail layer (thingKinds.js `frameOf`)
  const rows = {};
  for (const [k, list] of Object.entries(out)) {
    rows[k] = [];
    for (let i = 0; i < list.length; i += 5) rows[k].push([list[i], list[i + 1], list[i + 2], list[i + 3], 1, list[i + 4]]);
  }
  return { rows, boxes };
}

/** A collision mesh of the fence panels: 12 triangles per panel box. */
function fenceMesh(boxes) {
  const n = boxes.length / 5;
  const pos = new Float32Array(n * 8 * 3), idx = new Uint32Array(n * 36);
  const faces = [0, 1, 2, 0, 2, 3, 4, 6, 5, 4, 7, 6, 0, 4, 5, 0, 5, 1, 1, 5, 6, 1, 6, 2, 2, 6, 7, 2, 7, 3, 3, 7, 4, 3, 4, 0];
  for (let i = 0; i < n; i++) {
    const [cx, y, cz, yaw, len] = [boxes[i * 5], boxes[i * 5 + 1], boxes[i * 5 + 2], boxes[i * 5 + 3], boxes[i * 5 + 4]];
    const c = Math.cos(yaw), s = Math.sin(yaw);
    const ux = c, uz = -s, vx = s, vz = c;       // local x and z in the game frame
    let q = 0;
    for (const h of [0, PANEL_H + 0.35]) for (const [a, b] of [[-len / 2, -PANEL_T / 2], [len / 2, -PANEL_T / 2], [len / 2, PANEL_T / 2], [-len / 2, PANEL_T / 2]]) {
      pos[(i * 8 + q) * 3] = cx + ux * a + vx * b;
      pos[(i * 8 + q) * 3 + 1] = y - 0.3 + h;
      pos[(i * 8 + q) * 3 + 2] = cz + uz * a + vz * b;
      q++;
    }
    for (let f = 0; f < 36; f++) idx[i * 36 + f] = i * 8 + faces[f];
  }
  return { name: 'col__fence', material: 'k16_tinhabitedfence', pos, nor: null, uv: null, uv1: null, uv2: null, col: null, fid: null, fid1: null, idx };
}

/** Removes the triangles for which `gone(first index of the triangle)` is true. */
function dropTriangles(m, gone) {
  const { idx } = m;
  let n = 0;
  for (let t = 0; t < idx.length; t += 3) {
    if (gone(t)) continue;
    idx[n++] = idx[t]; idx[n++] = idx[t + 1]; idx[n++] = idx[t + 2];
  }
  if (n < idx.length) m.idx = idx.slice(0, n);
}

/**
 * The numbers of the parts of the detailed houses (detail.js): `_FEATURE_ID_1` = part + 1024 x keep becomes the number
 * in the whole territory (a room, or a pane for the glass) + KEEP_BIT x keep. `bases`: house -> [first room, first pane];
 * the triangles of a house without an entry go.
 */
function numberParts(meshes, bases) {
  for (const m of meshes) {
    if (!m.fid || !m.fid1) continue;
    const k = m.material === 'k16_dt_glass' ? 1 : 0;
    dropTriangles(m, (t) => !bases.has(m.fid[m.idx[t]]));
    let house = -1, base = 0;
    for (let v = 0; v < m.fid1.length; v++) {
      if (m.fid[v] !== house) {
        house = m.fid[v];
        base = bases.get(house)?.[k] ?? 0;
      }
      const f = m.fid1[v];
      m.fid1[v] = base + (f & PART) + (f >= KEEP ? KEEP_BIT : 0);
    }
  }
}

const inBoxes = (boxes, x, z) => boxes.some(([x0, z0, x1, z1]) => x > x0 && x < x1 && z > z0 && z < z1);
const without = (trees, boxes) => (trees && boxes?.length ? trees.filter((r) => !inBoxes(boxes, r[1], r[3])) : trees);

/** The triangles `cuts` ({material: {n, t}}, `n` = the size of the mesh they were made for, `t` = their numbers, or `r` = runs of
 * them: first, count, …) of the ground go. */
function cutGround(meshes, cuts, size) {
  for (const m of meshes) {
    const c = GROUND.test(m.name) ? cuts[m.material] : null;
    if (!c) continue;
    const tris = trisOf(c), at = size.get(m);
    // the numbers are those of the whole mesh: `at` = the first index of each triangle that is left -> its number
    let n = 0;
    const { idx } = m, kept = [];
    for (let t = 0; t < idx.length; t += 3) {
      if (tris.has(at.num[t / 3])) continue;
      kept.push(at.num[t / 3]);
      idx[n++] = idx[t]; idx[n++] = idx[t + 1]; idx[n++] = idx[t + 2];
    }
    m.idx = idx.slice(0, n);
    at.num = kept;
  }
}
const sizes = (meshes) => new Map(meshes.filter((m) => GROUND.test(m.name)).map((m) => [m, { n: m.idx.length, num: Array.from({ length: m.idx.length / 3 }, (_, t) => t) }]));
const fits = (size, cuts) => Object.entries(cuts).every(([mat, c]) => [...size].find(([m]) => m.material === mat)?.[1].n === c.n);

/** The plants of a water ([x, y, z, height, kind, …] of reeds.js) from their 4 x 16 bits (`plants` in detail_water.py). */
function plants(W, tile) {
  const b = Uint8Array.from(atob(W?.d ?? ''), (c) => c.charCodeAt(0)), v = new Uint16Array(b.buffer), out = [];
  for (let k = 0; k < v.length; k += 4) out.push(tile.x0 + v[k] / 100, W.y0 + v[k + 2] / 100, tile.z0 + v[k + 1] / 100, (v[k + 3] >> 2) / 100, v[k + 3] & 3);
  return out;
}

/**
 * A bed is dug into the ground, so it is never over it. Beside the bridges of the Daugava some heights of the beds are those of the
 * bridge (the laser scan saw it from above): spikes of 12 m on the bank. Such a corner gets the height of the ground of the tile.
 * `places` = x, y, z of a corner (or a reed) in every `step` numbers, `ground` = the height field of the tile before the water cut it.
 * Returns how many were wrong.
 */
export function lowerBeds(places, step, ground, tile) {
  const cell = tile.size / (HF_N - 1), node = (v, v0) => Math.min(HF_N - 2, Math.max(0, Math.floor((v - v0) / cell)));
  let n = 0;
  for (let v = 0; v < places.length; v += step) {
    const a = node(places[v + 2], tile.z0) * HF_N + node(places[v], tile.x0);
    // NaN (no ground there) is not higher than anything
    if (!(places[v + 1] > Math.max(ground[a], ground[a + 1], ground[a + HF_N], ground[a + HF_N + 1]) + 1)) continue;
    places[v + 1] = hfAt(ground, tile, places[v], places[v + 2]);
    n++;
  }
  return n;
}

/**
 * Puts the waters into a tile (blender/detail_water.py): the real bed and the running water take the place of the ground
 * triangles `cut`, of the flat water of the base tile (not of the lake) and of the invisible wall on its shores.
 */
function mergeWater(meshes, extras, file, size, msg) {
  const W = file.water ?? {};
  if (!fits(size, W.cut ?? {})) {
    console.warn(`town: the waters of ${msg.i},${msg.j} were made for another ground`);
    return null;
  }
  const ground = heightField(meshes, msg.tile), reeds = plants(W.reeds, msg.tile);
  for (const m of file.meshes) if (m.name.startsWith('solid__wt_')) lowerBeds(m.pos, 3, ground, msg.tile);
  lowerBeds(reeds, 5, ground, msg.tile);
  cutGround(meshes, W.cut ?? {}, size);
  for (let k = meshes.length - 1; k >= 0; k--) {
    const m = meshes[k];
    if (m.name.startsWith('water__') && m.material !== 'k16_lake_water') meshes.splice(k, 1);
    else if (W.shore && m.material === 'k16_tinhabitedshore' && m.idx.length === W.shore.n) {
      const tris = new Set(W.shore.t);
      dropTriangles(m, (t) => tris.has(t / 3));
    }
  }
  meshes.push(...file.meshes);
  extras.trees = without(extras.trees, W.clear);
  extras.reeds = [...(extras.reeds ?? []), ...reeds];
  extras.falls = W.falls;
  return { flow: W.flow ?? [] };
}

/** The rectangle [x0, z0, x1, z1] round the triangles of the meshes, null when they are less than 10 m². */
function leftOver(meshes) {
  let area = 0;
  const r = [Infinity, Infinity, -Infinity, -Infinity];
  for (const { pos, idx } of meshes) for (let t = 0; t < idx.length; t += 3) {
    const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]], s = Math.abs((pos[b] - pos[a]) * (pos[c + 2] - pos[a + 2]) - (pos[b + 2] - pos[a + 2]) * (pos[c] - pos[a])) / 2;
    if (s < 1e-3) continue;
    area += s;
    for (const v of [a, b, c]) { r[0] = Math.min(r[0], pos[v] - 3); r[1] = Math.min(r[1], pos[v + 2] - 3); r[2] = Math.max(r[2], pos[v] + 3); r[3] = Math.max(r[3], pos[v + 2] + 3); }
  }
  return area < 10 ? null : r;
}

/**
 * What is left of the old asphalt beside the new surfaces of a tile ended in teeth of 1 m (the cuts are whole triangles): its edge
 * becomes a line, as in the site (siteRoads.js).
 */
function smoothAsphalt(meshes, cuts) {
  const of = (test) => meshes.filter(test), isNew = (m) => m.name.startsWith('solid__rd_'), material = 'k16_tinhabitedasphalt', lawn = 'k16_tinhabitedgrass';
  const old = of((m) => GROUND.test(m.name) && m.material === material);
  if (!cuts[material] || !leftOver(old)) return;
  // dark patches of it lay in the new tar of the level crossings: they become tar
  const tar = of((m) => isNew(m) && m.material === 'k16_dt_rd_tar'), fresh = of(isNew).map((m) => [m.material, m]);
  if (tar.length) for (const m of old) {
    const by = byGround(scraps(m, Infinity), fresh, material), patch = by.get('k16_dt_rd_tar');
    if (!patch) continue;
    const color = colorBeside(patch, tar);      // that of the asphalt is its distance to the border
    meshes.push({ ...meshOf(cornersOf(patch).map((t) => t.map((p) => [...p.slice(0, 6), ...color])), 'tar'), name: tar[0].name, material: 'k16_dt_rd_tar' });
    m.idx = Uint32Array.from([...by].flatMap(([name, x]) => (name === 'k16_dt_rd_tar' ? [] : [...x.idx])));
  }
  const rect = leftOver(old);
  if (!rect) return;
  const grass = of((m) => isNew(m) && m.material === lawn);
  const edge = smoothEdge({ asphalt: old, grass, hard: of((m) => isNew(m) && m.material !== lawn), soft: of((m) => GROUND.test(m.name) && GRASS.has(m.material)) }, rect);
  for (const [m, cut] of edge.cut) dropTriangles(m, (t) => cut.has(t));
  if (edge.asphalt.length) meshes.push({ ...meshOf(edge.asphalt, 'asphalt'), name: old[0].name, material });
  if (edge.grass.length) meshes.push({ ...meshOf(edge.grass, 'grass'), name: grass[0].name, material: lawn });
}

/**
 * Puts the detail layer into a tile: the placeholder houses `drop` and the trees in `clear` go, the meshes of the
 * detail file come. A new road surface (`solid__rd_*`) replaces the ground triangles `gcut`, but only when the ground is
 * the one it was made for (`ccut`: the same for the curbs of the base). Returns the extras of the detail file.
 */
function mergeDetail(meshes, extras, file, size, msg) {
  const { drop, clear } = msg.detail;
  const gone = new Set(drop);
  for (const m of meshes) if (m.fid) dropTriangles(m, (t) => gone.has(m.fid[m.idx[t]]));
  extras.trees = without(extras.trees, clear);
  const D = file.detail ?? {};
  if (D.trees) extras.trees = [...(extras.trees ?? []), ...D.trees];
  const same = fits(size, D.gcut ?? {});
  if (!same) console.warn(`town: the roads of ${msg.i},${msg.j} were made for another ground`);
  else cutGround(meshes, D.gcut ?? {}, size);
  // the curbs of the base on the measured roads: the new surface has its own
  const curbs = D.ccut && meshes.find((m) => m.name === `solid__W_${msg.i}_${msg.j}_curbs`);
  if (same && curbs && curbs.idx.length === D.ccut.n) {
    const tris = trisOf(D.ccut);
    dropTriangles(curbs, (t) => tris.has(t / 3));
  }
  numberParts(file.meshes, msg.detail.bases);
  for (const m of file.meshes) if (same || !m.name.startsWith('solid__rd_')) meshes.push(m);
  if (same) smoothAsphalt(meshes, D.gcut ?? {});
  return D;
}

/** (x, z) -> the height of the ground at the nearest node of the height field. */
const groundAt = (hf, { x0, z0, size }) => (x, z) => {
  const at = (v, from) => Math.min(HF_N - 1, Math.max(0, Math.round((v - from) / size * (HF_N - 1))));
  return hf[at(z, z0) * HF_N + at(x, x0)];
};

/** The rows of the fence and of the sleepers without those on the bank of the city and on the bridges. */
const keepRows = (rows, fence) => rows.filter(([x, y, z]) => !cityOwns(x, z) && !onBridge(x, y, z) && !(fence && fenceInRiver(x, y, z)));

/** The pieces of the drawn meshes for the page: one or more for each shader (materials.js). `ages`: house -> what its walls and roofs add to the number of their material (age.js). */
export function drawn(pack, meshes, ages = null) {
  const by = new Map();
  for (const m of meshes) {
    if (m.name.startsWith('col__')) continue;
    const layer = layerOf(m.material);
    if (!layer) continue;
    if (!by.has(layer)) by.set(layer, []);
    by.get(layer).push(m.show ? { ...m, idx: m.show } : m);
  }
  const custom = {
    window: (m, v, out, at) => { out[at] = m.fid[v]; out[at + 1] = m.fid1[v]; },                       // house, window
    cable: (m, v, out, at) => { out[at] = numberOf(m.material); out[at + 1] = m.span?.[v] ?? 0; },
  };
  const material = (m, v, out, at) => { out[at] = Math.max(0, numberOf(m.material)) + (ages && m.fid && OUTSIDE.test(m.material) ? ages.get(m.fid[v]) ?? 0 : 0); out[at + 1] = m.fid1 ? m.fid1[v] : KEEP_BIT; };
  return [...by].flatMap(([layer, list]) => surfaces(list, custom[layer] ?? material, { pieces: !WATERS.has(layer) }).map((p) => packed(pack, layer, p)));
}

/** The triangles of the running water in squares of 4 m: the height of its surface over a point (territory.gd `water_depth`). */
function waterCells(pack, meshes, tile) {
  const N = tile.size / 4, cells = Array.from({ length: N * N }, () => []), tris = [];
  const col = (v) => Math.min(N - 1, Math.max(0, Math.floor(v / 4)));
  for (const { pos, idx } of meshes) {
    for (let t = 0; t < idx.length; t += 3) {
      const p = [0, 1, 2].map((k) => 3 * idx[t + k]), xs = p.map((k) => pos[k] - tile.x0), zs = p.map((k) => pos[k + 2] - tile.z0), n = tris.length / 9;
      for (const k of p) tris.push(pos[k], pos[k + 1], pos[k + 2]);
      for (let i = col(Math.min(...xs)); i <= col(Math.max(...xs)); i++) for (let k = col(Math.min(...zs)); k <= col(Math.max(...zs)); k++) cells[i * N + k].push(n);
    }
  }
  const start = new Int32Array(N * N + 1);
  cells.forEach((c, i) => { start[i + 1] = start[i] + c.length; });
  return { start: pack.add(start), of: pack.add(Int32Array.from(cells.flat())), tris: pack.add(Float32Array.from(tris)) };
}

/** The ground as triangles for the module `plants`: that with grass, 'bare' (nothing grows there: it lies over grass), '' = the waters. */
function grassFaces(pack, meshes) {
  const out = [];
  for (const material of [...GRASS, 'bare', '']) {
    const faces = [], colors = [];
    for (const m of meshes) {
      const water = m.name.startsWith('water__') || /^solid__.*_lake$/.test(m.name);
      if (material ? water || (GRASS.has(m.material) ? m.material : 'bare') !== material || !/_ground$|^solid__(rd|wt)_/.test(m.name) : !water) continue;
      for (const v of m.idx) {
        faces.push(m.pos[3 * v], m.pos[3 * v + 1], m.pos[3 * v + 2]);
        if (GRASS.has(material)) { const w = m.col ? m.col.length / (m.pos.length / 3) : 0; colors.push(...(w ? [m.col[w * v], m.col[w * v + 1], m.col[w * v + 2], 1] : [1, 1, 1, 1])); }
      }
    }
    if (faces.length) out.push({ material, faces: pack.add(Float32Array.from(faces)), ...(GRASS.has(material) && { colors: pack.add(Float32Array.from(colors)) }) });
  }
  return out;
}

// the wires between two posts of the base tiles
const spansOf = (rows) => rows.slice(1).map((b, i) => [rows[i][0], rows[i][2], b[0], b[2]]).filter(([ax, az, bx, bz]) => { const L = Math.hypot(bx - ax, bz - az); return L > 30 && L < 36; });
const isWire = (m) => m.name.startsWith('deco__') && m.material === 'k16_dt_st_wire';

/**
 * @param {object} msg   { i, j, url, tile: { x0, z0, size }, detail: { url, drop, clear, bases } | null, water: url | null }
 * @param {(url: string) => Promise<ArrayBuffer>} get
 * @returns {Promise<ArrayBuffer>} a pack (pack.js)
 */
export async function buildTile(msg, get) {
  const { url, tile } = msg;
  // without its detail file a tile shows the placeholder houses, without its waters the flat ones; the game asks again (`missing`)
  let missing = null;
  const optional = (u, what) => (u ? get(u).then(readTile).catch((e) => { missing = `no ${what}: ${e.message}`; return null; }) : null);
  const [buf, more, wet] = await Promise.all([get(url), optional(msg.detail?.url, 'detail'), optional(msg.water, 'water')]);
  const { meshes, extras } = await readTile(buf);
  const off = url.includes(`/${OFF.version}/`) ? OFF.tiles[`${msg.i},${msg.j}`] : null;
  for (const k in off ?? {}) if (extras.inst?.[k]) extras.inst[k] = extras.inst[k].filter((_, n) => !off[k].includes(n));
  for (const k of more?.detail?.icut ?? []) if (extras.inst) delete extras.inst[k];      // the measured poles and signs come with the detail
  const size = sizes(meshes);
  const water = wet && mergeWater(meshes, extras, wet, size, msg);      // before the height field: the bed is the ground there
  const hf = heightField(meshes, tile);
  // the posts and the signs of the other bank go first: a thing finds its instance by the number of its row
  const city = nearCity([tile.x0, tile.z0]);
  if (city) for (const [k, rows] of Object.entries(extras.inst ?? {})) extras.inst[k] = keepRows(rows);
  extras.fence = borderOf(extras.fence, tile, tile.size);
  const { rows, boxes } = instances(extras, hf, tile);
  const detail = more && mergeDetail(meshes, extras, more, size, msg);      // after the height field: the new roads have holes in the base ground
  if (boxes.length) meshes.push(fenceMesh(boxes));
  if (detail?.inst && city) for (const [k, list] of Object.entries(detail.inst)) detail.inst[k] = list.filter(([x, , z]) => !cityOwns(x, z));      // the city has its own lamps and signs
  // what falls: the walls of the generator for it go, each thing gets its own
  const lists = [[extras.inst, null], [detail?.inst, detail?.brk]];
  const things = thingsOf(lists), own = ownWalls(lists);
  for (const m of meshes) {
    if (!m.name.startsWith('col__st_')) continue;
    dropTriangles(m, (t) => own(m.pos, m.idx[t], m.idx[t + 1], m.idx[t + 2]));
    if (m.material === 'k16_dt_st_metal') openHedges(m, extras.trees ?? []);
  }
  const pack = createPack(), ground = solids(pack, meshes, tile), inhabited = detail?.houses?.filter((h) => msg.detail.bases.has(h.id)) ?? [];
  const streaks = stains(meshes, inhabited);
  if (streaks) meshes.push(streaks);
  // The other bank of the Daugava belongs to the city: the meshes there stay solid, but are not drawn. The parts go, and so
  // does the wood outside the fence that would stand in the view.
  if (city) {
    for (const m of meshes) if (!m.name.startsWith('col__')) m.show = withoutCity(m.pos, m.idx);
    for (const k of ['fence_panel', 'fence_pillar', 'sleeper']) rows[k] = keepRows(rows[k], k !== 'sleeper');
    if (extras.trees) extras.trees = extras.trees.filter((r) => !cityOwns(r[1], r[3]) && !hidesCity(r[1], r[3]));
    const R = extras.reeds;                       // five numbers for each plant (`plants`)
    if (R) extras.reeds = R.filter((_, k) => !cityOwns(R[k - k % 5], R[k - k % 5 + 2]));
  }
  if (extras.trees) extras.trees = extras.trees.filter((r) => !onBorder(r[1], r[3], 0.8));
  const spans = [...spansOf(extras.inst?.pole ?? []), ...(detail?.spans ?? [])];
  for (const m of meshes) if (isWire(m)) { m.span = spanOf(m, spans); m.nor = fromAxis(m); }
  // [kind, x, y, z, yaw, scale, lean x, lean z, width, height]: the last four only for the measured trees of the yards
  const trees = Float32Array.from((extras.trees ?? []).flatMap((r) => (r.length > 6 ? r : [...r, 0, 0, 1, 1])));
  const draw = [[{ ...rows, ...extras.inst }, null], [detail?.inst, detail?.brk]];
  const { entries, numbers } = packInstances(pack, draw);
  return pack.finish({
    i: msg.i, j: msg.j, missing, surfaces: drawn(pack, meshes, agesOf(inhabited, groundAt(hf, tile))), solids: ground, entries, things: packThings(pack, things, lists, numbers, spans, tile), hf: pack.add(hf), trees: pack.add(trees),
    reeds: pack.add(Float32Array.from(extras.reeds ?? [])), falls: extras.falls ?? [], lit: detail?.lit ?? [], grass: grassFaces(pack, meshes),
    water: water ? { flow: water.flow, ...waterCells(pack, meshes.filter((m) => m.material === 'k16_flow_water'), tile) } : null, houses: packHouses(pack, detail?.houses ?? [], msg.detail?.bases),
  });
}

/** One interior of a detailed house: its meshes and their collision. `msg`: { url, tile, bases } */
export async function buildChunk(msg, get) {
  const { meshes } = await readTile(await get(msg.url));
  numberParts(meshes, msg.bases);
  const pack = createPack();
  return pack.finish({ surfaces: drawn(pack, meshes), solids: solids(pack, meshes, msg.tile) });
}

/** What stands at the measured roads of the site (site_roads.glb) and the roads: the site itself has their collision (site.js). */
export async function buildSiteRoads(msg, get) {
  const relief = reliefOf(msg.ground), { meshes: raw, detail } = await readTile(await get(msg.url)), all = raw.map((m) => (ROAD_GROUND.test(m.name) ? onRelief(m, relief) : m)), meshes = all.filter((m) => m.material !== 'k16_tinhabitedgrass').map((m) => (m.material === 'k16_dt_rd_tar' || m.material === 'k16_dt_rd_dirt' ? scraps(m)[0] : m));      // the site draws the lawn and the scraps (siteRoads.js)
  const lists = [[undefined, undefined], [detail.inst, detail.brk]], things = thingsOf(lists), own = ownWalls(lists), spans = detail.spans ?? [];
  for (const m of meshes) {
    if (m.name.startsWith('col__')) dropTriangles(m, (t) => own(m.pos, m.idx[t], m.idx[t + 1], m.idx[t + 2]));
    if (isWire(m)) { m.span = spanOf(m, spans); m.nor = fromAxis(m); }
  }
  const pack = createPack(), { entries, numbers } = packInstances(pack, lists);
  return pack.finish({
    surfaces: drawn(pack, meshes), solids: solids(pack, meshes.filter((m) => m.name.startsWith('col__')), msg.tile), entries, things: packThings(pack, things, lists, numbers, spans, msg.tile),
    clear: detail.clear ?? [], houses: packHouses(pack, [], new Map()), grass: grassFaces(pack, meshes),
  });
}
