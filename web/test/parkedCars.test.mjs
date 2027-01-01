import { expect, test } from 'bun:test';
import { BOXES, isFloor, withoutParked } from '../src/parkedCars.js';

test('the faces of a machine go, those of its floor and beside it stay', () => {
  const b = BOXES[0], pos = [];
  const face = (x, y, z) => { pos.push([x, y, z], [x + 0.1, y, z], [x, y + 0.1, z]); };
  face(b.x, b.y + 1, b.z);
  face(b.x + 5 * b.s, b.y + 1, b.z - 5 * b.c);
  face(b.x, b.y + 4, b.z);
  const idx = new Uint32Array(9).map((_, i) => i);
  expect([...withoutParked(idx, (v) => pos[v])]).toEqual([3, 4, 5, 6, 7, 8]);
  expect(withoutParked(idx.slice(3), (v) => pos[v]).length).toBe(6);
  expect(isFloor('k16_kv_conc_floor') && isFloor('k16_kv_gravel') && !isFloor('k16_kv_paint')).toBe(true);
});
