// The body files: each look without the skin under its clothes, clips with whole key arrays.
import { expect, test } from 'bun:test';
import { existsSync } from 'node:fs';
import { buildBody } from '../src/body.js';
import { gridOf, uncovered } from '../src/covers.js';

const DIR = new URL('../../models/', import.meta.url).pathname;
const read = (n) => Bun.file(DIR + n).arrayBuffer();

test.skipIf(!existsSync(`${DIR}chars_m.glb`))('chars_m.glb: the men, the clips of all guns, coarser levels', async () => {
  const out = await buildBody(await read('chars_m.glb'), await read('anims_m.glb'), await Bun.file(`${DIR}chars_meta.json`).json(), 'm');
  const size = new DataView(out).getUint32(0, true), base = (4 + size + 3) & ~3;
  const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, size)));
  expect(Object.keys(doc.looks)).toEqual(['0', '1', '2', '3', '4', '10', '11', '12', '13', '14', '15', '16', '17', '18']);
  // an old man has a skin and eyes of his own, and the vest of all
  expect(doc.looks[13].map((n) => n.replace(/__\d+$/, ''))).toEqual(['skin_e10', 'head_e10', 'cloth_e10', 'eyes_e10', 'short_e10', 'vest', 'vest_1']);
  // the white T-shirt has the arrays of the other one, and hides the same skin
  expect(doc.looks[12]).toContain('cloth_y12__8');
  expect(doc.lods['cloth_y12__8']).toEqual(doc.lods['male_casualsuit06__8']);
  // each look has its own skin: what the clothes hide is gone, so it is smaller than the whole body of 26756 triangles
  const glb = base + doc.glb[0], json = new DataView(out).getUint32(glb + 12, true);
  const gltf = JSON.parse(new TextDecoder().decode(new Uint8Array(out, glb + 20, json)));
  const triangles = (name) => gltf.accessors[gltf.meshes.find((m) => m.name === name).primitives[0].indices].count / 3;
  for (const names of Object.values(doc.looks)) {
    const skin = names.find((n) => n.startsWith('body') || n.startsWith('skin_'));
    expect(triangles(skin)).toBeGreaterThan(3000);
    expect(triangles(skin)).toBeLessThan(20000);
    for (const [, run] of doc.lods[skin]) expect(run[1] / 12).toBeLessThan(triangles(skin));
  }
  expect(gltf.animations).toBeUndefined();
  const guns = await Bun.file(`${DIR}weapon_anims.json`).json(), has = new Set(doc.clips.map((c) => c.name));
  for (const [gun, { clips }] of Object.entries(guns)) for (const name of Object.keys(clips ?? {})) expect(has).toContain(`FP_${gun}_${name}`);
  const walk = doc.clips.find((c) => c.name === 'Walk'), [, , run] = walk.tracks.find(([bone, kind]) => bone === 'thigh_l' && kind === 'rotation');
  const keys = new Float32Array(out, base + run[0], run[1] / 4);
  expect(keys.length % 6).toBe(0);
  for (let i = 0; i < keys.length; i += 6) {
    expect(Math.hypot(...keys.subarray(i + 2, i + 6))).toBeCloseTo(1, 2);
    if (i) expect(keys[i]).toBeGreaterThan(keys[i - 6]);
  }
  expect(keys.at(-6)).toBeCloseTo(walk.length, 3);
});

test('skin under cloth is not in the coarser levels: it would come out through the skirt', () => {
  // a strip of skin of 4 squares of 10 cm; cloth lies 5 mm over the first 2 and a half of them
  const strip = (to, z) => { const p = [], index = []; for (let i = 0; i <= 4; i++) p.push(to * i / 4, 0, z, to * i / 4, 0.1, z); for (let i = 0; i < 4; i++) index.push(2 * i, 2 * i + 2, 2 * i + 1, 2 * i + 2, 2 * i + 3, 2 * i + 1); return { p: Float32Array.from(p), index: Uint32Array.from(index) }; };
  const skin = strip(0.4, 0), cloth = strip(0.25, 0.005);
  const normals = Float32Array.from({ length: 30 }, (_, i) => +(i % 3 === 2));
  const far = uncovered({ key: 'skin', rp: skin.p, rn: normals, index: skin.index }, [{ key: 'cloth', ...gridOf(cloth) }]);
  expect([...far.index]).toEqual([...skin.index.subarray(12)]);      // squares 3 and 4
  expect([...far.lock]).toEqual([0, 0, 0, 0, 1, 1, 1, 1, 0, 0]);     // square 3 is at the hem
});
