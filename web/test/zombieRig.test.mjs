// The rigs of the zombies: the rows of the texture and the table of the large bones say the same as the clip.
import { expect, test } from 'bun:test';
import { existsSync } from 'node:fs';
import { buildRig, distantWeights, CUTS, LARGE, MOST_ROWS } from '../src/zombieRig.js';

const DIR = new URL('../../models/', import.meta.url).pathname;
const f16 = (h) => { const e = (h >> 10) & 31, m = h & 1023; return (h & 0x8000 ? -1 : 1) * (e ? 2 ** (e - 15) * (1 + m / 1024) : 2 ** -14 * (m / 1024)); };

test.skipIf(!existsSync(`${DIR}zombies_fat.glb`))('zombies_fat.glb: 2 looks with 3 levels, 31 clips, the same pose for the shader and for the hits', async () => {
  const out = await buildRig(await Bun.file(`${DIR}zombies_fat.glb`).arrayBuffer());
  const n = new DataView(out).getUint32(0, true), base = (4 + n + 3) & ~3, doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, n)));
  const half = new Uint16Array(out, base + doc.matrices[0], doc.matrices[1] / 2), poses = new Float32Array(out, base + doc.poses[0], doc.poses[1] / 4), rest = new Float32Array(out, base + doc.rest[0], doc.rest[1] / 4);
  expect(doc.distantWeights).toBe(true);
  expect(Object.keys(doc.meshes).sort()).toEqual(['z_fat_bare', 'z_fat_bare_1', 'z_fat_bare_2', 'z_fat_shirt', 'z_fat_shirt_1', 'z_fat_shirt_2']);
  expect([Object.keys(doc.clips).length, Object.keys(doc.hits)]).toEqual([29, ['HitChest', 'HitHead']]);
  expect(half.length).toBe(doc.rows * doc.bones.length * 12);
  const joint = (row, bone) => {          // from the texture: rows of the matrix
    const b = doc.bones.indexOf(bone), at = 4 * (row * 3 * doc.bones.length + 3 * b), p = rest.subarray(16 * b + 12, 16 * b + 15);
    return [0, 1, 2].map((r) => f16(half[at + 4 * r]) * p[0] + f16(half[at + 4 * r + 1]) * p[1] + f16(half[at + 4 * r + 2]) * p[2] + f16(half[at + 4 * r + 3]));
  };
  const table = (row, bone) => {          // from the table: columns
    const at = 12 * (row * LARGE.length + LARGE.indexOf(bone)), b = doc.bones.indexOf(bone), p = rest.subarray(16 * b + 12, 16 * b + 15);
    return [0, 1, 2].map((r) => poses[at + r] * p[0] + poses[at + 3 + r] * p[1] + poses[at + 6 + r] * p[2] + poses[at + 9 + r]);
  };
  for (const [clip, high] of [['Idle1', 1.4], ['BellyWalk', 1.4], ['LieBack', 0.2]]) {
    const [row, frames] = doc.clips[clip];
    for (const f of [0, frames - 1]) for (const bone of ['head', 'foot_l', 'hand_r']) joint(row + f, bone).forEach((v, c) => expect(Math.abs(v - table(row + f, bone)[c])).toBeLessThan(0.004));
    expect(table(row, 'head')[1]).toBeGreaterThan(high);
  }
  expect(table(doc.clips.LieBack[0], 'head')[1]).toBeLessThan(0.6);
  // the bits of a bone: which cut takes it off
  const cut = (bone) => (doc.info[doc.bones.indexOf(bone)] >> 6) - 1;
  expect([cut('head'), cut('hand_l'), cut('index_03_r'), cut('foot_r'), cut('spine_03')]).toEqual([0, 1, 2, 4, -1]);
  expect(CUTS.length).toBe(5);
  // a hit starts at rest: its first row moves nothing
  const row = doc.hits.HitChest[0], at = 4 * (row * 3 * doc.bones.length + 3 * doc.bones.indexOf('head'));
  [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0].forEach((v, i) => expect(Math.abs(f16(half[at + i]) - v)).toBeLessThan(0.002));
});

test.skipIf(!existsSync(`${DIR}clips_avg.bin`))('clips_<rig>.bin: more clips, those that nobody plays go out, and no rig is higher than the texture of a small graphics card', async () => {
  const read = async (name) => Bun.file(`${DIR}${name}`).arrayBuffer(), { pieces } = await Bun.file(new URL('../../game/zombies/climb.json', import.meta.url)).json(), seen = new Set();
  for (const rig of ['thin', 'avg', 'fat', 'fem', 'brute', 'siren', 'glutton']) {
    const out = await buildRig(await read(`zombies_${rig}.glb`), await read(`clips_${rig}.bin`)), n = new DataView(out).getUint32(0, true), base = (4 + n + 3) & ~3;
    const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, n))), poses = new Float32Array(out, base + doc.poses[0], doc.poses[1] / 4), rest = new Float32Array(out, base + doc.rest[0], doc.rest[1] / 4);
    expect(doc.rows).toBeLessThanOrEqual(MOST_ROWS);
    expect(doc.clips.DigOut).toBeUndefined();
    const joint = (row, bone) => {
      const at = 12 * (row * LARGE.length + LARGE.indexOf(bone)), b = doc.bones.indexOf(bone);
      return [0, 1, 2].map((r) => poses[at + r] * rest[16 * b + 12] + poses[at + 3 + r] * rest[16 * b + 13] + poses[at + 6 + r] * rest[16 * b + 14] + poses[at + 9 + r]);
    };
    for (const [name, [, frames, seconds, fps]] of Object.entries(doc.clips)) {
      expect((frames - 1) / fps).toBeCloseTo(seconds, 1);
      if (pieces[name]) { seen.add(name); expect(seconds).toBeCloseTo(pieces[name].s, 2); }
    }
    // a climb ends in the first pose of Idle1, which comes from the other file
    for (const [name, [row, frames]] of Object.entries(doc.clips)) if (/^(Haul.|FatHaul|BigHaul|Burst|SirenRise)$/.test(name)) for (const bone of LARGE) {
      joint(row + frames - 1, bone).forEach((v, c) => expect(Math.abs(v - joint(doc.clips.Idle1[0], bone)[c])).toBeLessThan(0.03));
    }
  }
  expect([...seen].sort()).toEqual(Object.keys(pieces).sort());
});

test.skipIf(!existsSync(`${DIR}clips_thin.bin`))('clips_<rig>.bin: more clips with their lengths, and no rig is higher than the texture of a small graphics card', async () => {
  const read = async (name) => Bun.file(`${DIR}${name}`).arrayBuffer(), ways = await Bun.file(new URL('../../game/zombies/dodge_clips.json', import.meta.url)).json();
  for (const rig of ['thin', 'avg', 'fat', 'fem', 'brute', 'siren', 'glutton']) {
    const out = await buildRig(await read(`zombies_${rig}.glb`), await read(`clips_${rig}.bin`)), doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, new DataView(out).getUint32(0, true))));
    expect(doc.rows).toBeLessThanOrEqual(MOST_ROWS);
    for (const [frames, seconds, fps] of Object.values(doc.clips).map((c) => c.slice(1))) expect((frames - 1) / fps).toBeCloseTo(seconds, 1);
    const has = Object.keys(ways).filter((n) => doc.clips[n]);
    expect(has.length).toBe({ thin: 5, fem: 5, avg: 2 }[rig] ?? 0);
    for (const n of has) expect(doc.clips[n][2]).toBeCloseTo(ways[n].s, 2);
  }
});

// A cloth panel, a knee and a small weight on a third joint.
// The first two bones agree on the first frame and diverge on the second.
test('distant skin keeps the swinging hem, skips a small bend, and never changes the near mesh', () => {
  const rest = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const bent = [-1, 0, 0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const pair = pose => Float32Array.from([...rest, ...pose]);
  const poses = [pair(rest), pair(bent), pair(rest)];
  const bones = [0, 1, 2, 0];
  const apply = (level, y, blend) => distantWeights(level, [0, y, 0], bones, blend, poses);
  const cloth = Float32Array.from([.9, .1, 0, 0]);
  expect(apply(0, .05, cloth)).toBe(cloth);
  for (const level of [1, 2]) {
    expect(apply(level, .9, cloth)).toEqual(cloth);
    expect(apply(level, .05, cloth)).toEqual(Float32Array.from([1, 0, 0, 0]));
    expect(apply(level, .05, [.4, .4, .1, .1])).toEqual([.5, .5, 0, 0]);
    expect(apply(level, .8, [.75, .2, .05, 0])).toEqual([.75 / .95, .2 / .95, 0, 0]);
  }
  expect(apply(1, .25, cloth)).toEqual(cloth);
  expect(apply(2, .25, cloth)).toEqual(Float32Array.from([1, 0, 0, 0]));
  expect(cloth).toEqual(Float32Array.from([.9, .1, 0, 0]));
});

test('distant skin sees translation and an influence outside the first slot', () => {
  const rest = new Float32Array(16), move = rest.slice();
  move[12] = .7;
  const poses = [rest, move], bones = [1, 0, 0, 0];
  const p = [0, 0, 0];
  expect(distantWeights(2, p, bones, [.18, .82, 0, 0], poses)).toEqual([.18, .82, 0, 0]);
  expect(distantWeights(2, p, bones, [.08, .92, 0, 0], poses)).toEqual([0, 1, 0, 0]);
  expect(distantWeights(2, p, bones, [0, 0, 0, 0], poses)).toEqual([0, 0, 0, 0]);
});
