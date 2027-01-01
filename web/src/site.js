// The site (k16.glb and kvartal.glb: 8 houses, the garages, the yard, the quarter) as few meshes for Godot, which has no
// BatchedMesh. The meshes of one section and one material are one mesh, small ones over all sections of a house. The leaves of the doors and the panes are such
// meshes too: each vertex has the number of its door and of its pane, and the shader turns or hides it
// (game/world/site.gdshader). The numbers are those of the server: the order of the houses, then `n` of the build.
import { picture } from './basis.js';
import { MeshoptSimplifier } from 'meshoptimizer';
import { openBasements } from './basement14.js';
import { createPack } from './pack.js';
import { IDENTITY, matrixOf, multiply, place, readFlat, turn } from './readFlat.js';
import { CLASSES, surfaceOf } from './surfaces.js';
import { laySiteRoads } from './territory/siteRoads.js';
import { isFloor, withoutParked } from './parkedCars.js';
import { thin } from './territory/solid.js';
import { flattenWay, reliefOf, yardCurbs } from './yardGround.js';
import { createHouses, cutKind, floorCode, houseOf } from './destruction/houses.js';
import { blowsOf, forced } from './doorKinds.js';
import { groundOf, SITE_RECT } from './destruction/ground.js';
import { leafCode, vertexCode } from './destruction/plans.js';
import { siteGrid } from './destruction/siteGrid.js';

const sectionOf = (name) => /__(K0_-?\d+_-?\d+|[KJTNQ]\d|V\d\d|[A-D])(?:_|$)/.exec(name)?.[1] ?? 'col';

// The Poly Haven plants and manholes at the entrances (props.js of the old game): for each material the distance (m) from which a
// level is used, its part of the triangles, its largest error as a part of the size of the model. Godot takes a level when
// its error is less than a pixel: EDGE x the distance, for a picture 1600 pixels wide.
const PROPS = { shrub_04: [[10, 0.3, 0.01], [25, 0.08, 0.04]], water_manhole_cover: [[6, 0.15, 0.01], [20, 0.03, 0.05]] };
const EDGE = 0.0017, PRUNE_ABOVE = 0.6;
// The walls and the fittings from afar: no point moves more than `FAR` m, and what is smaller is gone. The engine takes this form where `FAR` is less
// than a pixel, for each camera by its own field: at 270 m, in a sight much farther. The yard was 1.35 million triangles for a strip on the horizon.
export const FAR = 0.25;      // m
const LIGHTS = new Set(['k16_wt_beacon']);      // the red lamp of the water tower: small, but seen from the whole territory by night
const FAR_FROM = 200, FAR_GAIN = 0.8;      // triangles: fewer stay as they are; the part that may be left

/** The triangles of the far form, none when all of it is smaller, or null when it is not worth it. `MeshoptSimplifier` is ready. */
export function farForm(idx, pos) {
  const [far] = MeshoptSimplifier.simplify(idx, pos, 3, 3, FAR, ['Prune', 'ErrorAbsolute']);
  return far.length === 0 || (idx.length >= 3 * FAR_FROM && far.length < FAR_GAIN * idx.length) ? far : null;
}
const propLevels = new Map();
function levelsOf(key, name, { pos, idx }) {
  if (!propLevels.has(key)) {
    const table = PROPS[name] ?? PROPS.shrub_04;
    const levels = table.map(([, part, error], n) => {
      const target = Math.max(3, Math.floor(idx.length * part / 3) * 3);
      let [out] = MeshoptSimplifier.simplify(idx, pos, 3, target, error);
      if (n === table.length - 1 && out.length > PRUNE_ABOVE * idx.length) [out] = MeshoptSimplifier.simplify(idx, pos, 3, target, error, ['Prune']);
      return out.length >= 3 && out.length < idx.length ? out : idx;
    });
    propLevels.set(key, { edges: table.map(([d]) => d * EDGE), levels });
  }
  return propLevels.get(key);
}

// The part of a willow strand in its picture of 1024 x 1024: left, top, right, bottom. 4 strands of 256 texels side by side; outside of it no
// mip level has a leaf (tests/test_site.gd looks at the picture).
export const STRANDS = [[32, 28, 234, 984], [46, 22, 241, 940], [78, 22, 247, 970], [62, 4, 171, 876]];

/**
 * The strands of a willow (pond.js of the old game), as few pixels as they need. A card of the file has 8 triangles: 2 parts, one above the
 * other, with a face for each side. Only 13 % of its picture is a leaf, and the willow at the pond took 7 ms of a frame of a Mac. So a card
 * ends where its strand ends, and has one face: the shader gives its other side the same light. `far` = the same strands, straight.
 * null = the packer mixed the cards: they stay as they are.
 */
export function strands(p) {
  if (p.idx.length % 24) return null;
  const n = p.pos.length / 3, cards = p.idx.length / 24, out = { ...p, idx: new Uint32Array(12 * cards) }, far = new Uint32Array(6 * cards), width = {};
  for (const k of ['pos', 'nor', 'uv', 'col']) if (p[k]) { width[k] = p[k].length / n; out[k] = new Float32Array(6 * cards * width[k]); }
  for (let c = 0; c < cards; c++) {
    const at = new Map();
    let left = Infinity, right = -Infinity;
    for (let j = 24 * c; j < 24 * c + 24; j++) {
      const k = p.idx[j], u = p.uv[2 * k], v = p.uv[2 * k + 1];
      at.set(`${u} ${v}`, k);
      left = Math.min(left, u); right = Math.max(right, u);
    }
    const rows = [...new Set([...at.values()].map((k) => p.uv[2 * k + 1]))].sort((a, b) => a - b), strand = Math.round(left * 4);
    if (at.size !== 6 || rows.length !== 3 || rows[0] !== 0 || rows[2] !== 1 || !STRANDS[strand] || Math.abs(right - left - 0.25) > 1e-3) return null;
    const [x0, y0, x1, y1] = STRANDS[strand], across = [x0 / 256, x1 / 256], down = [y0 / 1024 / rows[1], 1, (y1 / 1024 - rows[1]) / (1 - rows[1])];
    for (let row = 0; row < 3; row++) for (let side = 0; side < 2; side++) {
      const above = row === 2 ? 1 : 0, [a, b, d, e] = [`${left} ${rows[above]}`, `${right} ${rows[above]}`, `${left} ${rows[above + 1]}`, `${right} ${rows[above + 1]}`].map((k) => at.get(k)), s = across[side], t = down[row];
      if (a === undefined || b === undefined || d === undefined || e === undefined) return null;
      for (const [k, w] of Object.entries(width)) for (let q = 0; q < w; q++) {
        out[k][w * (6 * c + 2 * row + side) + q] = (p[k][w * a + q] * (1 - s) + p[k][w * b + q] * s) * (1 - t) + (p[k][w * d + q] * (1 - s) + p[k][w * e + q] * s) * t;
      }
    }
    const v = 6 * c;
    out.idx.set([v, v + 1, v + 2, v + 1, v + 3, v + 2, v + 2, v + 3, v + 4, v + 3, v + 5, v + 4], 12 * c);
    far.set([v, v + 1, v + 4, v + 1, v + 5, v + 4], 6 * c);
  }
  return { mesh: out, far };
}

// Where grass grows (game/plants/grass.gd): the lawn of the site and what stands on it. Not the willows: their boughs hang over it.
const LAWN = new Set(['k16_grass', 'k16_park_floor', 'k16_sands_turf']), GROUND = /^solid__K0_-?\d+_-?\d+$/;
const BLOCK = /^(solid|deco)__(?!T1).*_site$|^solid__K0_curbs$|^solid__(T1_G0|T2_G0|T2_L1)$/;

// The collision is in bodies of this size (m), so that a hole or a crater makes only few of them new.
const BODY = [8, 3, 8], GROUND_BODY = [16, 1000, 16], WHOLE_BODY = [32, 1000, 32], MOST = 9 * 1500;      // numbers of a body: more are divided

const RIM = 0.035, OVER = 0.01;      // m: the rim of a leaf goes so far over the gap round it and over the leaf

/** The leaf is steel: the material with the largest faces says it, not the handle. */
export function steelLeaf(parts, materials) {
  let best = 0, steel = false;
  for (const [{ pos, idx }, , mat] of parts) {
    let area = 0;
    for (let t = 0; t < idx.length; t += 3) {
      const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]], u = [0, 1, 2].map((k) => pos[b + k] - pos[a + k]), v = [0, 1, 2].map((k) => pos[c + k] - pos[a + k]);
      area += Math.hypot(u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]);
    }
    if (area > best) { best = area; steel = surfaceOf(materials[mat].name) === 'metal'; }
  }
  return steel;
}

/** What `breakLeaf` (destruction/leaf.js) needs of a door: its meshes as copies, their materials, the pane of each; its frame. */
export function leafOf({ parts, box, quat, at, steel, house, kind }, materials) {
  return { parts: parts.map(([{ pos, nor, uv, idx }, m, mat, pane]) => ({ name: materials[mat].name, pos: pos.slice(), nor: nor.slice(), uv: uv?.slice(), idx: idx.slice(), m, pane })), box, quat, at, steel, house, kind };
}

/** A frame round the leaf of a door, in its plane, only for the shadows: without it a lamp shone through the gap of 1 cm and drew bright lines on the walls behind a shut door. */
export function rimOf({ box: [lo, hi], quat, at }, part, code) {
  const size = [0, 1, 2].map((a) => hi[a] - lo[a]), thin = size.indexOf(Math.min(...size)), [u, v] = [0, 1, 2].filter((a) => a !== thin);
  const m = matrixOf({ rotation: quat, translation: at }), pos = [], idx = [];
  for (const d of [RIM, -OVER]) for (const [i, j] of [[0, 0], [1, 0], [1, 1], [0, 1]]) {
    const p = [0, 0, 0];
    p[thin] = (lo[thin] + hi[thin]) / 2;
    p[u] = i ? hi[u] + d : lo[u] - d;
    p[v] = j ? hi[v] + d : lo[v] - d;
    pos.push(...place(m, ...p));
  }
  for (let k = 0; k < 4; k++) { const n = (k + 1) % 4; idx.push(k, n, 4 + n, k, 4 + n, 4 + k, k, 4 + n, n, k, 4 + k, 4 + n); }      // both sides
  return { pos: Float32Array.from(pos), nor: Float32Array.from({ length: 24 }, (_, k) => +(k % 3 === 1)), idx: Uint32Array.from(idx), cut: Float32Array.from({ length: 16 }, (_, k) => (k % 2 ? leafCode(part) : code)) };
}

const SHEETS = /^k16_gar_(slate|zinc|white|blue|maroon)/, DROP = 0.05;      // m: the step between the sheets of two garages is 4 cm
const BOARD = 0.12;       // m: the board under the high end of a sheet

/** The height of the mesh over (x, z), or null. */
function heightOf({ pos, idx }, x, z) {
  let top = null;
  for (let t = 0; t < idx.length; t += 3) {
    const [a, b, c] = [3 * idx[t], 3 * idx[t + 1], 3 * idx[t + 2]], [bx, bz, cx, cz] = [pos[b] - pos[a], pos[b + 2] - pos[a + 2], pos[c] - pos[a], pos[c + 2] - pos[a + 2]];
    const d = bx * cz - cx * bz, u = ((x - pos[a]) * cz - cx * (z - pos[a + 2])) / d, w = (bx * (z - pos[a + 2]) - (x - pos[a]) * bz) / d;
    if (!(u >= 0 && w >= 0 && u + w <= 1)) continue;      // also an upright triangle: d = 0
    const y = pos[a + 1] + u * (pos[b + 1] - pos[a + 1]) + w * (pos[c + 1] - pos[a + 1]);
    if (top === null || y > top) top = y;
  }
  return top;
}

/**
 * The high end of each sheet: [corner, corner, how much its waves rise over the line between them]. `short` = the edges along the
 * waves, `sides` = the straight edges of the sheets. Not the end that lies under the next sheet of the same slope: a board there came
 * out between the waves of that one.
 */
function highEnds(p, short, sides, at, key) {
  const next = new Map(), out = [], done = new Set();
  for (const [a, b] of short) for (const [v, w] of [[a, b], [b, a]]) { const k = key(v); if (!next.has(k)) next.set(k, []); next.get(k).push(w); }
  const high = new Map(sides.map(([a, b]) => (at(a)[1] > at(b)[1] ? [a, b] : [b, a])).map((e) => [key(e[0]), e]));
  for (const [first, [v, low]] of high) {
    if (done.has(first)) continue;
    const seen = new Set([first]), way = [v];
    for (const w of way) for (const u of next.get(key(w)) ?? []) if (!seen.has(key(u))) { seen.add(key(u)); way.push(u); }
    // a sheet has an upper and a lower skin: the corner over the first one is not the other end
    const corners = way.filter((w) => high.has(key(w))), away = (w) => Math.hypot(at(w)[0] - at(v)[0], at(w)[2] - at(v)[2]);
    const other = corners.reduce((best, w) => (away(w) > away(best) ? w : best), v);
    if (away(other) < 0.3) continue;
    for (const w of corners) done.add(key(w));
    const [a, b, c] = [at(v), at(other), at(low)], part = 0.15 / Math.hypot(a[0] - c[0], a[2] - c[2]), [mx, mz, dx, dz] = [(a[0] + b[0]) / 2, (a[2] + b[2]) / 2, (a[0] - c[0]) * part, (a[2] - c[2]) * part];
    const after = heightOf(p, mx + dx, mz + dz);
    if (after !== null && after > heightOf(p, mx - dx, mz - dz)) continue;
    const wide = (b[0] - a[0]) ** 2 + (b[2] - a[2]) ** 2;
    out.push([v, other, Math.max(...way.map(at).map(([x, y, z]) => y - a[1] - (b[1] - a[1]) * ((x - a[0]) * (b[0] - a[0]) + (z - a[2]) * (b[2] - a[2])) / wide)) + 0.005]);
  }
  return out;
}

/**
 * A mesh of corrugated sheets with a hem on its straight ends and a board under its high end: under the higher of two roofs, and along
 * the ridge between two rows, the black inside was a row of dashes.
 */
export function hemmed(p) {
  const at = (v) => [p.pos[3 * v], p.pos[3 * v + 1], p.pos[3 * v + 2]], key = (v) => at(v).map((c) => Math.round(c * 1000)).join(), edges = new Map();
  for (let t = 0; t < p.idx.length; t += 3) for (let k = 0; k < 3; k++) {
    const a = p.idx[t + k], b = p.idx[t + (k + 1) % 3], [ka, kb] = [key(a), key(b)], id = ka < kb ? `${ka}|${kb}` : `${kb}|${ka}`;
    edges.set(id, edges.has(id) ? null : [a, b]);
  }
  const open = [...edges.values()].filter(Boolean), long = ([a, b]) => { const [p, q] = [at(a), at(b)]; return Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2]) > 0.3; };
  const ends = open.filter(long), boards = highEnds(p, open.filter((e) => !long(e)), ends, at, key);
  if (!ends.length) return p;
  const n = p.pos.length / 3, from = [...ends, ...boards].flatMap(([a, b]) => [a, b, a, b]), out = { ...p }, idx = [...p.idx];
  for (const k of ['pos', 'nor', 'uv', 'col']) {
    if (!p[k]) continue;
    const w = p[k].length / n;
    out[k] = new p[k].constructor(p[k].length + w * from.length);
    out[k].set(p[k]);
    from.forEach((v, i) => out[k].set(p[k].subarray(w * v, w * v + w), w * (n + i)));
  }
  [...ends, ...boards].forEach(([, , crest = 0], e) => {
    const v = n + 4 * e;
    for (const i of [v, v + 1]) out.pos[3 * i + 1] += crest;
    for (const i of [v + 2, v + 3]) out.pos[3 * i + 1] -= crest ? BOARD : DROP;
    idx.push(v, v + 1, v + 3, v, v + 3, v + 2, v, v + 3, v + 1, v, v + 2, v + 3);
  });
  out.idx = Uint32Array.from(idx);
  return out;
}

const SMALL = 1000;       // triangles: a draw call of fewer costs a slow processor more than they cost the card

/**
 * The small meshes of a house with the same material as one, over its sections: at the manor the site had 1,600 draw calls. Not the
 * glass, which the engine sorts by distance, nor what throws its own shadow. `of` = the meshes in it, `whole` = it belongs to no section.
 */
export function joinSmall(batches, materials) {
  const groups = new Map(), out = [];
  for (const b of batches) {
    const small = b.kind !== 'prop' && materials[b.material].alpha === 'OPAQUE' && b.batch.i < 3 * SMALL && !b.batch.hasLevels();
    const key = small ? `${b.kind}|${b.house}|${b.material}|${b.batch.painted()}` : b;
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(b);
  }
  for (const of of groups.values()) {
    if (of.length === 1) { out.push(of[0]); continue; }
    const { kind, house, material } = of[0], batch = new Batch();
    for (const b of of) batch.take(b.batch);
    out.push({ section: kind === 'part' ? `D${house}_all` : 'all', kind, material, house, whole: true, of, batch });
  }
  return out;
}

const SIZE = 8;       // numbers of a corner in `corners`: place, `cut`, normal
/**
 * The meshes of `list` as one, for a shadow. A drawn mesh has a corner once for each normal and each seam of a texture. A shadow needs its place, its code for holes and doors (`cut`), and if a
 * hole cuts it as a wall or as a floor (`holed` in holes.gdshaderinc: `normal.y` below or above 0.5). So a wall has the normal (1, 0, 0) and a floor (0, 1, 0). A triangle that goes from one to the
 * other keeps its own normals: the limit is somewhere on it.
 */
export function corners(list) {
  const all = list.reduce((n, b) => n + b.pos.length / 3, 0), idx = new Uint32Array(list.reduce((n, b) => n + b.idx.length, 0));
  const key = new Float32Array(SIZE * all), bits = new Uint32Array(key.buffer), to = new Uint32Array(all);      // the corners that are left, one after the other
  const mask = (1 << (33 - Math.clz32(all))) - 1, table = new Uint32Array(mask + 1);      // number + 1, 0 = free; at most half of it is taken
  let count = 0, first = 0, at = 0;
  for (const { pos, nor, cut, idx: from } of list) {
    const own = new Uint8Array(pos.length / 3), wall = (i) => Math.abs(nor[3 * i + 1]) < 0.5;
    for (let t = 0; t < from.length; t += 3) if (wall(from[t]) !== wall(from[t + 1]) || wall(from[t]) !== wall(from[t + 2])) own[from[t]] = own[from[t + 1]] = own[from[t + 2]] = 1;
    for (let i = 0; i < own.length; i++) {
      const k = SIZE * count;
      key[k] = pos[3 * i] + 0; key[k + 1] = pos[3 * i + 1] + 0; key[k + 2] = pos[3 * i + 2] + 0;      // + 0: no -0
      key[k + 3] = cut[2 * i] + 0; key[k + 4] = cut[2 * i + 1] + 0;
      if (own[i]) { key[k + 5] = nor[3 * i] + 0; key[k + 6] = nor[3 * i + 1] + 0; key[k + 7] = nor[3 * i + 2] + 0; }
      else { key[k + 5] = wall(i) ? 1 : 0; key[k + 6] = wall(i) ? 0 : 1; key[k + 7] = 0; }
      let h = 0;
      for (let q = 0; q < SIZE; q++) h = Math.imul(h ^ bits[k + q], 0x9E3779B1) ^ (h >>> 15);
      h = (h ^ (h >>> 13)) & mask;
      for (; table[h]; h = (h + 1) & mask) {
        const o = SIZE * (table[h] - 1);
        let q = 0;
        while (q < SIZE && bits[o + q] === bits[k + q]) q++;
        if (q === SIZE) break;
      }
      if (!table[h]) table[h] = ++count;
      to[first + i] = table[h] - 1;
    }
    for (const i of from) idx[at++] = to[first + i];
    first += own.length;
  }
  const pos = new Float32Array(3 * count), nor = new Float32Array(3 * count), cut = new Float32Array(2 * count);
  for (let i = 0; i < count; i++) {
    const k = SIZE * i, p = 3 * i;
    pos[p] = key[k]; pos[p + 1] = key[k + 1]; pos[p + 2] = key[k + 2];
    cut[2 * i] = key[k + 3]; cut[2 * i + 1] = key[k + 4];
    nor[p] = key[k + 5]; nor[p + 1] = key[k + 6]; nor[p + 2] = key[k + 7];
  }
  return { pos, nor, cut, idx };
}

/** One mesh for the shadows of all opaque materials of a section: a light draws it in one call in place of 10. `rims` = { section, house, made } of the doors. */
function casters(batches, materials, pack, rims) {
  const groups = new Map();
  for (const { batch, section, kind, house = -1, material } of batches) {
    const m = materials[material];
    if (kind === 'prop' || m.alpha !== 'OPAQUE') continue;
    const key = `${section}|${kind}|${house}|${!!m.both}`;
    if (!groups.has(key)) groups.set(key, { section, kind, house, both: !!m.both, list: [] });
    groups.get(key).list.push(batch.made);
  }
  for (const { section, house, made } of rims) groups.get(`${section}|part|${house}|false`)?.list.push(made);
  return [...groups.values()].map(({ list, ...rest }) => {
    const { pos, nor, cut, idx } = corners(list);
    return { ...rest, pos: pack.add(pos), nor: pack.add(nor), cut: pack.add(cut), idx: pack.add(idx) };
  });
}

/** The vertices of one mesh of the result; it grows. `code` = how holes cut a vertex (destruction/plans.js `vertexCode`): a number, or one for each vertex. */
class Batch {
  constructor() { this.list = []; this.n = 0; this.i = 0; }
  add(p, m, part, code = 0, lod = null) { this.list.push([p, m, part, code, lod]); this.n += p.pos.length / 3; this.i += p.idx.length; }
  hasLevels() { return !!this.list[0][4]; }
  painted() { return this.list.some(([p]) => p.col); }
  take(b) { this.list.push(...b.list); this.n += b.n; this.i += b.i; }
  /** The part of `made` that came from the batch `b`, `v` vertices and `t` numbers after its start. */
  give(b, v, t) {
    const { pos, nor, idx, cut } = this.made;
    b.made = { pos: pos.subarray(3 * v, 3 * (v + b.n)), nor: nor.subarray(3 * v, 3 * (v + b.n)), cut: cut.subarray(2 * v, 2 * (v + b.n)), idx: idx.subarray(t, t + b.i).map((i) => i - v) };
  }
  /** `whole` = no far form: a ground that is not the same as its neighbour leaves a crack of sky between them. */
  write(pack, whole = false) {
    const pos = new Float32Array(3 * this.n), nor = new Float32Array(3 * this.n), uv = new Float32Array(2 * this.n), idx = new Uint32Array(this.i);
    const col = new Float32Array(4 * this.n).fill(1);      // also when none has a colour: another form of the vertices is a pipeline more for each shader (docs/modules.md)
    // [how holes cut it, the leaf]; a plant or a manhole goes with the ground under it: it has the place of its middle
    const cut = new Float32Array(2 * this.n);
    let v = 0, t = 0;
    for (const [p, m, part, code] of this.list) {
      const count = p.pos.length / 3;
      for (let i = 0; i < count; i++) {
        pos.set(place(m, p.pos[3 * i], p.pos[3 * i + 1], p.pos[3 * i + 2]), 3 * (v + i));
        if (p.nor) nor.set(turn(m, p.nor[3 * i], p.nor[3 * i + 1], p.nor[3 * i + 2]), 3 * (v + i));
      }
      if (this.middle) for (let i = 0; i < count; i++) cut.set(code, 2 * (v + i));
      else for (let i = 0, leaf = part ? leafCode(part) : 0; i < count; i++) { cut[2 * (v + i)] = typeof code === 'number' ? code : code[i]; cut[2 * (v + i) + 1] = leaf; }
      if (p.uv) uv.set(p.uv, 2 * v);
      if (p.col) col.set(p.col, 4 * v);
      for (let i = 0; i < p.idx.length; i++) idx[t + i] = p.idx[i] + v;
      v += count;
      t += p.idx.length;
    }
    this.made = { pos, nor, idx, cut };
    const out = { pos: pack.add(pos), nor: pack.add(nor), uv: pack.add(uv), idx: pack.add(idx), cut: pack.add(cut), col: pack.add(col), painted: this.painted() };
    if (this.hasLevels()) {
      out.lods = this.list[0][4].edges.map((edge, n) => {
        const index = new Uint32Array(this.list.reduce((sum, [, , , , lod]) => sum + lod.levels[n].length, 0));
        let at = 0, first = 0;
        for (const [p, , , , lod] of this.list) {
          for (const i of lod.levels[n]) index[at++] = i + first;
          first += p.pos.length / 3;
        }
        return [edge, pack.add(index)];
      });
    } else {
      const far = whole ? null : farForm(idx, pos);
      if (far?.length) out.lods = [[FAR, pack.add(far)]];
      else if (far) out.small = true;      // nothing of it is as large as `FAR`
    }
    return out;
  }
}

/** The materials of a GLB that `wanted` takes, with their images only, as readFlat() gives them. */
function texturesOf(data, wanted) {
  const n = new DataView(data).getUint32(12, true), doc = JSON.parse(new TextDecoder().decode(new Uint8Array(data, 20, n))), number = new Map();
  const source = (t) => doc.textures[t.index].extensions?.KHR_texture_basisu?.source ?? doc.textures[t.index].source;
  const materials = doc.materials.filter(wanted);
  for (const m of materials) for (const t of [m.pbrMetallicRoughness?.baseColorTexture, m.pbrMetallicRoughness?.metallicRoughnessTexture, m.normalTexture]) if (t && !number.has(source(t))) number.set(source(t), number.size);
  const views = [...number.keys()].map((i) => doc.images[i]);
  return {
    doc: { ...doc, materials, images: views, textures: doc.textures.map((_, index) => ({ ...doc.textures[index], extensions: undefined, source: number.get(source({ index })) })) },
    image: (i) => { const v = doc.bufferViews[views[i].bufferView]; return new Uint8Array(data, 28 + n + (v.byteOffset ?? 0), v.byteLength); },
  };
}

// The lintel over the door at the foot of the shelter stairs. The last steps lie 0.16 m over the floor of the door: a standing player
// (1.75 m) hits the lintel with his head there and cannot go on. So it is drawn, but it stops nobody.
const inLintel = ([x, y, z]) => x > 38.45 && x < 39.55 && y > -7.25 && y < -6.75 && z > -348.15 && z < -347.75;

/**
 * @param {ArrayBuffer} site k16.glb @param {ArrayBuffer} quarter kvartal.glb @param {object} meta k16_meta.json @param {object} kv kvartal.json
 * @param {ArrayBuffer | null} [roads] site_roads.glb: the measured roads in place of the old ones
 * @param {(bodies: object[]) => void} [keep] gets the collision for destruction/index.js
 * @param {ArrayBuffer | null} [town] town_parts.glb: the walls and roofs of the quarter use its textures (`k16_share`)
 */
export async function buildSite(site, quarter, meta, kv, roads = null, keep = null, town = null) {
  const houses = createHouses(meta, kv), pack = createPack(), files = [await readFlat(site), await readFlat(quarter)];
  openBasements(files[0], meta.k14);
  const laid = roads ? await laySiteRoads(files[0], roads, meta.ground) : { solids: [], meshes: [] };
  if (roads) {
    const relief = reliefOf(meta.ground), curbs = yardCurbs(relief);
    flattenWay(files[1], relief);
    laid.meshes.push(...curbs.meshes);
    laid.solids.push(...curbs.solids);
  }
  // the materials: one of kvartal.glb with a known name is that one
  const materials = [], images = [], byName = new Map(), indexOf = [];
  const shared = new Set(files.flatMap(({ doc }) => doc.materials.map((m) => m.extras?.k16_share))), own = new Set(files.flatMap(({ doc }) => doc.materials.map((m) => m.name)));
  for (const [f, { doc, image }] of [...files, ...(town ? [texturesOf(town, (m) => shared.has(m.name) && !own.has(m.name))] : [])].entries()) {
    const first = images.length;
    for (let i = 0; i < (doc.images?.length ?? 0); i++) {
      const { bytes, raw = doc.images[i].raw } = picture(image(i));      // k16.glb came through flattenGlb, its pictures are ready
      images.push({ run: pack.add(bytes), type: doc.images[i].mimeType, raw });
    }
    const texture = (t) => (t ? { image: first + (doc.textures[t.index].extensions?.KHR_texture_basisu ?? doc.textures[t.index]).source, scale: t.scale ?? 1,
      nearest: doc.samplers?.[doc.textures[t.index].sampler ?? 0]?.minFilter === 9984, texels: doc.samplers?.[doc.textures[t.index].sampler ?? 0]?.magFilter === 9728 } : null);
    indexOf[f] = doc.materials.map((m) => {
      if (byName.has(m.name)) return byName.get(m.name);
      const p = m.pbrMetallicRoughness ?? {};
      materials.push({ name: m.name, color: p.baseColorFactor ?? [1, 1, 1, 1], rough: p.roughnessFactor ?? 1, metal: p.metallicFactor ?? 1, map: texture(p.baseColorTexture),
        orm: texture(p.metallicRoughnessTexture), normal: texture(m.normalTexture), emissive: m.emissiveFactor ?? null, alpha: m.alphaMode ?? 'OPAQUE', cutoff: m.alphaCutoff ?? 0.5,
        both: !!m.doubleSided, surface: CLASSES.indexOf(surfaceOf(m.name)), ground: groundOf(m.name) ?? null, ...m.extras });
      byName.set(m.name, materials.length - 1);
      return materials.length - 1;
    });
  }

  await MeshoptSimplifier.ready;
  propLevels.clear();
  const lawn = new Map(), block = [];
  const onLawn = (name) => { const part = kv.parts[+(/^solid__V(\d\d)_L0$/.exec(name)?.[1] ?? -1)]; return !!part && (!!part.cut || !!part.yard); };
  const doors = [], batches = new Map(), solids = new Map();
  const paneStart = [0];
  for (const h of [...meta.houses, kv.houses]) paneStart.push(paneStart.at(-1) + h.panes);
  const paneIndex = (name) => { const m = /^pane__(v|extra)?(\d+)$/.exec(name ?? ''); return m ? +m[2] + (m[1] === 'v' ? paneStart[meta.houses.length] : m[1] === 'extra' ? paneStart.at(-1) : 0) : -1; };
  const extras = meta.extraPanes ?? [];
  const paneHouse = (i) => (i >= paneStart.at(-1) ? extras[i - paneStart.at(-1)].h : paneStart.findIndex((s, h) => i >= s && i < paneStart[h + 1]));
  // the codes of the vertices of a part of a house
  const codes = (p, m, house, name) => {
    const { kind, floor } = house < 0 ? { kind: 0 } : cutKind(houses[house], name);
    if (!kind || !floor) return vertexCode(kind);
    const out = new Float32Array(p.pos.length / 3), at = (v) => place(m, p.pos[3 * v], p.pos[3 * v + 1], p.pos[3 * v + 2]);
    for (let i = 0; i < p.idx.length; i += 3) out[p.idx[i]] = out[p.idx[i + 1]] = out[p.idx[i + 2]] = floorCode(houses[house], kind, at(p.idx[i]), at(p.idx[i + 1]), at(p.idx[i + 2]));
    return out;
  };
  const batch = (section, kind, material, data) => {
    const key = `${section}|${kind}|${material}`;
    if (!batches.has(key)) {
      batches.set(key, { section, kind, material, ...data, batch: new Batch() });
      batches.get(key).batch.middle = kind === 'prop';
    }
    return batches.get(key).batch;
  };

  const withoutMachines = (p, m) => ({ ...p, idx: withoutParked(p.idx, (v) => place(m, p.pos[3 * v], p.pos[3 * v + 1], p.pos[3 * v + 2])) });
  for (const [f, file] of files.entries()) {
    const { doc } = file;
    const visit = (i, up, fn) => {
      const n = doc.nodes[i], m = multiply(up, matrixOf(n));
      if (n.mesh !== undefined) for (const p of doc.meshes[n.mesh].primitives) fn(f === 1 && !isFloor(doc.materials[p.material]?.name ?? '') ? withoutMachines(file.primitive(p), m) : file.primitive(p), m, indexOf[f][p.material], n.name);
      for (const c of n.children ?? []) visit(c, m, fn);
    };
    for (const root of doc.scenes[doc.scene ?? 0].nodes) {
      const node = doc.nodes[root], name = node.name ?? '', base = name.split('__')[0], house = houseOf(name);
      if (name.startsWith('door_')) {
        const m = matrixOf(node), lo = [Infinity, Infinity, Infinity], hi = [-Infinity, -Infinity, -Infinity];
        const door = { node, name, house, n: node.extras.n, kind: node.extras.kind ?? 'door', open: node.extras.open ?? Math.PI / 2, fixed: !!node.extras.fixed, at: m.slice(12, 15), quat: node.rotation ?? [0, 0, 0, 1],
          box: [lo, hi], section: name.startsWith('door_K20_') ? 'K20' : /^door_([KJTNQV]\d+)_/.exec(name)?.[1] ?? /^door_[A-Z]\w*?_([A-D])_/.exec(name)?.[1] ?? /^door_([A-D])_/.exec(name)?.[1] ?? 'A', parts: [] };
        visit(root, IDENTITY, (p, w, mat, title) => {
          door.parts.push([p, w, mat, paneIndex(title)]);
        });
        const local = (i, up) => {
          const n = doc.nodes[i];
          if (n.mesh !== undefined) for (const p of doc.meshes[n.mesh].primitives) {
            const { pos } = file.primitive(p);
            for (let v = 0; v < pos.length; v += 3) place(up, pos[v], pos[v + 1], pos[v + 2]).forEach((c, a) => { lo[a] = Math.min(lo[a], c); hi[a] = Math.max(hi[a], c); });
          }
          for (const c of n.children ?? []) local(c, multiply(up, matrixOf(doc.nodes[c])));
        };
        local(root, IDENTITY);
        doors.push(door);
        continue;
      }
      const pane = paneIndex(name);
      if (pane >= 0) {
        visit(root, IDENTITY, (p, m, mat) => batch(`P${paneHouse(pane)}_${Math.floor(meta.panes[pane]?.o[0] / 32 || 0)}`, 'part', mat, { house: paneHouse(pane) }).add(p, m, [0, 0, pane + 1], vertexCode(2)));
        continue;
      }
      const section = sectionOf(name);
      if (base === 'solid' || base === 'col') {
        visit(root, IDENTITY, (p, m, mat) => {
          // the yard of a house (`_site`) is never cut by holes, as the ground
          // bullets and the aim go through the wire fence of the water tower, players do not
          const veil = materials[mat].name === 'k16_wt_mesh';
          // a wall that is drawn and lets no light through hides what is behind it (game/core/occluders.gd)
          const hides = base === 'solid' && materials[mat].alpha === 'OPAQUE';
          const { surface, ground } = materials[mat], yard = house < 0 || (/_site$/.test(name) && !/__Q[1-8]_/.test(name));
          const size = ground !== null ? GROUND_BODY : yard || (house === 7 && cutKind(houses[7], name).kind === 0) ? WHOLE_BODY : BODY;
          for (let i = 0; i < p.idx.length; i += 3) {
            const t = [0, 1, 2].map((k) => { const v = 3 * p.idx[i + k]; return place(m, p.pos[v], p.pos[v + 1], p.pos[v + 2]); });
            if (thin(t.flat(), 0, 3, 6)) continue;
            if (house === 7 && t.every(inLintel)) continue;
            const cell = [0, 1, 2].map((k) => Math.floor((t[0][k] + t[1][k] + t[2][k]) / 3 / size[k]));
            const key = `${house}|${section}|${surface}|${ground}|${yard}|${veil}|${hides}|${cell}`;
            let to = solids.get(key);
            if (!to) solids.set(key, to = { house, section, surface, ground, yard, veil, hides, list: [] });
            to.list.push(...t[0], ...t[1], ...t[2]);
          }
        });
        if (base === 'col') continue;
      }
      if (GROUND.test(name)) visit(root, IDENTITY, (p, m, mat) => { if (LAWN.has(materials[mat].name)) { if (!lawn.has(mat)) lawn.set(mat, []); lawn.get(mat).push([p, m]); } });
      else if (BLOCK.test(name) || onLawn(name)) visit(root, IDENTITY, (p, m) => block.push([p, m]));
      const prop = base.startsWith('prop'), willow = base.startsWith('pond_leaves'), middle = [0, 0];
      if (prop) {
        const lo = [Infinity, Infinity], hi = [-Infinity, -Infinity];
        visit(root, IDENTITY, (p, m) => { for (let v = 0; v < p.pos.length; v += 3) { const q = place(m, p.pos[v], p.pos[v + 1], p.pos[v + 2]); for (const k of [0, 1]) { lo[k] = Math.min(lo[k], q[2 * k]); hi[k] = Math.max(hi[k], q[2 * k]); } } });
        for (const k of [0, 1]) middle[k] = (lo[k] + hi[k]) / 2;
      }
      // the models of one entrance are one mesh with levels of detail
      const own = prop ? `${base}${house}_${/_(\d+)_\d+$/.exec(name)?.[1]}` : section + (willow ? name : '');
      visit(root, IDENTITY, (mesh, m, mat) => {
        const slim = willow ? strands(mesh) : null, p = slim?.mesh ?? (SHEETS.test(materials[mat].name) ? hemmed(mesh) : mesh), far = slim?.far;
        const lod = prop ? levelsOf(`${f}|${node.mesh}|${p.idx.length}`, materials[mat].name, p) : far ? { edges: [110 * EDGE], levels: [far] } : null;
        batch(own, prop ? 'prop' : 'static', mat, { house }).add(p, m, null, prop ? middle : codes(p, m, house, name), lod);
      });
    }
  }

  for (const { section, material, mesh } of laid.meshes) {
    const mat = byName.get(material);
    batch(section, 'static', mat, { house: -1 }).add(mesh, IDENTITY, null, 0, null);
    if (LAWN.has(material)) lawn.get(mat).push([mesh, IDENTITY]);
  }

  // the number of a door = its place in this list
  doors.sort((a, b) => a.house - b.house || a.n - b.n);
  for (const d of doors) { d.steel = steelLeaf(d.parts, materials); d.blows = blowsOf(d.kind, d.steel); }
  const rims = [];
  for (const [i, d] of doors.entries()) {
    const lid = d.kind === 'hatch' || d.kind === 'lift', section = `D${d.house}_${d.section}`, code = vertexCode(houses[d.house].key === 'G' ? 0 : 2);
    for (const [p, m, mat, pane] of d.parts) batch(section, 'part', mat, { house: d.house }).add(p, m, [i + 1, lid ? 1 : 0, pane + 1], code);
    if (!lid) rims.push({ section, house: d.house, made: rimOf(d, [i + 1, 0, 0], code) });
  }

  // the floor finishes (parquet, linoleum, tile, grating) are not in the collision: the steps need them (game/audio/floors.gd)
  const floors = [];
  const finish = (p, m, mat) => {
    if (/^k16_furn_(?!carpet)/.test(materials[mat].name)) return;      // the top of a table is no floor; a carpet is
    for (let t = 0; t < p.idx.length; t += 3) {
      const [a, b, c] = [0, 1, 2].map((k) => { const v = 3 * p.idx[t + k]; return place(m, p.pos[v], p.pos[v + 1], p.pos[v + 2]); });
      const x = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1]), y = (b[2] - a[2]) * (c[0] - a[0]) - (b[0] - a[0]) * (c[2] - a[2]), z = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
      const n = Math.hypot(x, y, z);
      if (n > 0.02 && -y / n > 0.9) floors.push([...a, ...b, ...c, materials[mat].surface]);
    }
  };
  for (const [f, file] of files.entries()) {
    const visit = (i, up) => {
      const n = file.doc.nodes[i], m = multiply(up, matrixOf(n));
      if (n.mesh !== undefined) for (const p of file.doc.meshes[n.mesh].primitives) finish(file.primitive(p), m, indexOf[f][p.material]);
      for (const c of n.children ?? []) visit(c, m);
    };
    for (const root of file.doc.scenes[file.doc.scene ?? 0].nodes) if (file.doc.nodes[root].name?.startsWith('deco__')) visit(root, IDENTITY);
  }

  const divide = (list) => {
    if (list.length <= MOST) return [list];
    // at the middle of the longer side of the ground
    const mid = [0, 2].map((k) => { const v = []; for (let i = 0; i < list.length; i += 9) v.push(list[i + k] + list[i + 3 + k] + list[i + 6 + k]); return v.sort((a, b) => a - b); });
    const k = mid[0].at(-1) - mid[0][0] > mid[1].at(-1) - mid[1][0] ? 0 : 1, at = mid[k][mid[k].length >> 1], parts = [[], []];
    for (let i = 0; i < list.length; i += 9) parts[list[i + 2 * k] + list[i + 3 + 2 * k] + list[i + 6 + 2 * k] < at ? 0 : 1].push(...list.slice(i, i + 9));
    return parts.some((p) => !p.length) ? [list] : parts.flatMap(divide);
  };
  for (const { material, ...road } of laid.solids) solids.set(road, { house: -1, ...road, surface: CLASSES.indexOf(surfaceOf(material)), yard: true });
  const bodies = [...solids.values()].flatMap(({ list, ...b }) => divide(list).map((part) => ({ ...b, faces: Float32Array.from(part) })));
  keep?.(bodies, doors.map((d) => (d.blows && !forced(d.kind) ? leafOf(d, materials) : null)));
  const ground = siteGrid(bodies.filter((b) => b.house < 0 && b.ground !== null).map((b) => ({ pos: b.faces })), SITE_RECT, 1);
  const collision = bodies.map((b) => ({ ...b, faces: pack.add(b.faces) }));
  const facesOf = (list) => {
    const faces = new Float32Array(3 * list.reduce((n, [p]) => n + p.idx.length, 0));
    let at = 0;
    for (const [p, m] of list) for (const v of p.idx) { faces.set(place(m, p.pos[3 * v], p.pos[3 * v + 1], p.pos[3 * v + 2]), at); at += 3; }
    return pack.add(faces);
  };
  const colorsOf = (list) => {
    const colors = new Float32Array(4 * list.reduce((n, [p]) => n + p.idx.length, 0)).fill(1);
    let at = 0;
    for (const [p] of list) for (const v of p.idx) { if (p.col) colors.set(p.col.subarray(4 * v, 4 * v + 4), at); at += 4; }
    return pack.add(colors);
  };
  const written = joinSmall([...batches.values()], materials).map(({ batch: b, of, ...rest }) => {
    const out = { ...rest, ...b.write(pack, materials[rest.material].ground !== null || LIGHTS.has(materials[rest.material].name)) };
    let v = 0, t = 0;
    for (const { batch } of of ?? []) { b.give(batch, v, t); v += batch.n; t += batch.i; }      // for the casters: they stay in their sections
    return out;
  });
  return pack.finish({
    ground: { ...ground, h: pack.add(ground.h) },
    materials, images, classes: CLASSES,
    lawn: [...[...lawn].map(([mat, list]) => ({ material: materials[mat].name, faces: facesOf(list), colors: colorsOf(list) })), { block: true, faces: facesOf(block) }],
    batches: written,
    casters: casters([...batches.values()], materials, pack, rims),
    doors: doors.map(({ parts, node, ...d }) => d), collision, floors: pack.add(new Float32Array(floors.flat())),
  });
}
