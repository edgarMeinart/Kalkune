// What the age of a house needs of its form (game/territory/age.gdshaderinc): the heights of its ground and of its eaves in the number of the
// material, and a face for the streaks under each window. Nothing of it is in the files of the tiles: it follows from them.

const STEP = 8, TURN = 32, WALL = /^k16_dt_ex_(?!roof|trim|metal|props)/;
export const OUTSIDE = /^k16_dt_ex_/;
const LENGTHS = [1.7, 1.1, 0.6], BELOW = 0.06, LIFT = 0.006, SIDE = 0.05, DEEP = 0.65;      // m
const BLOCK = 256, FLOOR = 0.5;      // m from the ground to the floor, where the ground is not known

/** The number for CUSTOM0.x: `material` + 256 x (ground modulo 32 m) + 65536 x (eaves over the ground), both in 1/8 m. */
export function packAge(material, ground, eaves) {
  const g = Math.round((((ground % TURN) + TURN) % TURN) * STEP) % BLOCK, e = Math.min(BLOCK - 1, Math.max(1, Math.round((eaves - ground) * STEP)));
  return material + BLOCK * (g + BLOCK * e);
}

/** house -> what `packAge` adds to the number of a material. `height(x, z)`: the ground. */
export function agesOf(houses, height) {
  return new Map(houses.map((h) => {
    const [x0, z0, x1, z1] = h.box, all = [[x0, z0], [x1, z0], [x1, z1], [x0, z1]].map(([x, z]) => height(x, z)).filter(Number.isFinite);
    return [h.id, packAge(0, all.length ? all.reduce((a, b) => a + b, 0) / all.length : h.y0 - FLOOR, h.ye)];
  }));
}

/** The upright triangles of the outer walls of each house: house -> [three points and the normal]. */
function wallsOf(meshes) {
  const out = new Map();
  for (const { material, fid, pos, nor, idx } of meshes) {
    if (!fid || !nor || !WALL.test(material)) continue;
    for (let t = 0; t < idx.length; t += 3) {
      const a = idx[t], b = idx[t + 1], c = idx[t + 2];
      if (Math.abs(nor[3 * a + 1]) > 0.1) continue;
      if (!out.has(fid[a])) out.set(fid[a], []);
      out.get(fid[a]).push([3 * a, 3 * b, 3 * c, nor[3 * a], nor[3 * a + 2], pos]);
    }
  }
  return out;
}

/** How far before the point (x, y, z) a wall with the normal (nx, nz) stands, −1 = there is none. */
function before(walls, x, y, z, nx, nz) {
  for (const [a, b, c, wx, wz, pos] of walls) {
    if (wx * nx + wz * nz < 0.98) continue;
    const d = (pos[a] - x) * nx + (pos[a + 2] - z) * nz;
    if (d < -0.05 || d > DEEP) continue;
    // in the plane: along the wall, and up
    const s = nz * x - nx * z, u = (k) => nz * pos[k] - nx * pos[k + 2] - s, v = (k) => pos[k + 1] - y;
    const side = (p, q) => u(p) * v(q) - u(q) * v(p), one = side(a, b), two = side(b, c), three = side(c, a);
    if ((one >= 0 && two >= 0 && three >= 0) || (one <= 0 && two <= 0 && three <= 0)) return d;
  }
  return -1;
}

/** The faces of the streaks as one mesh of the decals: uv = (along the window, 10 + down the streak). null = no window over a wall. */
export function stains(meshes, houses) {
  const walls = wallsOf(meshes), pos = [], nor = [], uv = [], fid1 = [], idx = [];
  for (const h of houses) {
    const own = walls.get(h.id);
    if (!own) continue;
    for (const [n, p] of h.panes.entries()) {
      const [x, y, z] = p.c, low = y - p.h / 2 - BELOW;
      for (const turn of [1, -1]) {
        const nx = -p.u[2] * turn, nz = p.u[0] * turn, d = before(own, x, low - 0.15, z, nx, nz);
        if (d < 0) continue;
        const long = LENGTHS.find((l) => Math.abs(before(own, x, low - l, z, nx, nz) - d) < 0.02);
        if (!long) break;
        // from the left to the right of who stands before the wall
        const half = p.w / 2 + SIDE, rx = nz * half, rz = -nx * half, ox = x + nx * (d + LIFT), oz = z + nz * (d + LIFT), at = pos.length / 3;
        pos.push(ox - rx, low, oz - rz, ox + rx, low, oz + rz, ox + rx, low - long, oz + rz, ox - rx, low - long, oz - rz);
        uv.push(0, 10, 1, 10, 1, 11, 0, 11);
        for (let k = 0; k < 4; k++) { nor.push(nx, 0, nz); fid1.push((h.id * 7 + n * 13) % 997); }
        idx.push(at, at + 2, at + 1, at, at + 3, at + 2);
        break;
      }
    }
  }
  return idx.length ? { name: 'stains', path: ['stains'], material: 'k16_dt_decal', pos: Float32Array.from(pos), nor: Float32Array.from(nor), uv: Float32Array.from(uv), uv1: null, uv2: null, col: null, fid: null, fid1: Float32Array.from(fid1), idx: Uint32Array.from(idx) } : null;
}
