import { expect, test } from 'bun:test';
import { agesOf, packAge, stains } from '../src/territory/age.js';
import { OPAQUE } from '../src/territory/materials.js';

/** The same numbers as in age.gdshaderinc. */
const read = (x) => ({ material: x & 255, ground: (Math.floor(x / 256) % 256) / 8, eaves: Math.floor(x / 65536) / 8 });

test('the number of a wall holds its material and the heights of its house, exactly in 32 bits', () => {
  expect(OPAQUE.length).toBeLessThan(256);
  for (const [m, g, e] of [[110, -9.7, -3.7], [0, 31.99, 45], [7, 12.5, 300], [3, -40, -41]]) {
    const x = packAge(m, g, e), { material, ground, eaves } = read(Math.fround(x));
    expect(material).toBe(m);
    expect(Math.abs(((ground - g) % 32 + 48) % 32 - 16)).toBeLessThan(0.07);
    expect(eaves).toBeGreaterThan(0);
    if (e > g && e - g < 31) expect(Math.abs(eaves - (e - g))).toBeLessThan(0.07);
  }
});

const wall = (fid, [x0, x1], [y0, y1], z) => ({
  material: 'k16_dt_ex_plaster', fid: new Float32Array(4).fill(fid), nor: Float32Array.of(0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1),
  pos: Float32Array.of(x0, y0, z, x1, y0, z, x1, y1, z, x0, y1, z), idx: Uint32Array.of(0, 1, 2, 0, 2, 3),
});

test('a window over a wall has a streak on the face of the wall; one over a door or of another house has none', () => {
  const house = (id, panes) => ({ id, box: [0, 0, 10, 10], ye: 6, panes });
  const pane = (x) => ({ c: [x, 2, 9.8], u: [1, 0, 0], w: 1, h: 1.2 });
  const walls = [wall(5, [0, 4], [0, 1.4], 10)];
  const m = stains(walls, [house(5, [pane(2), pane(8)]), house(6, [pane(2)])]);
  expect(m.idx.length).toBe(6);
  const ys = [1, 4, 7, 10].map((k) => m.pos[k]);
  expect(Math.max(...ys)).toBeCloseTo(1.34, 5);
  expect(Math.min(...ys)).toBeGreaterThan(0);      // it ends over the ground
  for (const k of [2, 5, 8, 11]) expect(m.pos[k]).toBeCloseTo(10.006, 5);
  expect(stains(walls, [house(6, [pane(2)])])).toBe(null);
  expect(agesOf([house(5, [])], () => 2).get(5)).toBe(packAge(0, 2, 6));
});
