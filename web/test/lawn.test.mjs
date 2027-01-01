import { expect, test } from 'bun:test';
import { numberOf } from '../src/territory/materials.js';
import { createPack } from '../src/pack.js';
import { grassFaces } from '../src/territory/tile.js';

const ground = (material, name = 'solid__W_1_2_ground') => ({ name, material, pos: new Float32Array(9), col: null, idx: [0, 1, 2] });

test('the ground of the town grows blades on its lawn and none on its asphalt', () => {
  for (const m of ['k16_town_grass', 'k16_town_asphalt']) expect(numberOf(m)).toBeGreaterThanOrEqual(0);      // the names are those of the files
  const rows = grassFaces(createPack(), [ground('k16_town_grass'), ground('k16_town_asphalt'), ground('k16_dt_rd_tar', 'solid__rd_1_2_pv_tar')]);
  expect(rows.map((r) => [r.material, 'colors' in r])).toEqual([['k16_town_grass', true], ['bare', false]]);
});
