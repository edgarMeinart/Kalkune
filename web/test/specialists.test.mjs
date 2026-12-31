// The specialists of the great siege: their models fit the skeletons, the clips and the times of their families.
import { expect, test } from 'bun:test';
import { existsSync, readFileSync } from 'node:fs';
import { rigFiles, sources } from '../src/specialists.js';
import { pieces } from '../src/specialistPieces.js';
import { buildRig, MOST_ROWS } from '../src/zombieRig.js';

const DIR = new URL('../../models/', import.meta.url).pathname, HAS = existsSync(`${DIR}zombies_witch.glb`);

test('a rig has the library of its family', () => {
  expect(rigFiles('models/zombies_fat.glb')).toEqual({ binary: 'models/clips_fat.bin', keep: [] });
  expect(rigFiles('./models/zombies_witch.glb')).toEqual({ binary: './models/clips_fem.bin', keep: [] });
  expect(rigFiles('zombies_gas.glb')).toEqual({ binary: 'clips_fat.bin', keep: ['Spit', 'Run1'] });
});

// The indexes in the library are only right for the same order of the joints, and the server knows the times of the family.
test.skipIf(!HAS)('each specialist has the joints and the clips of his family, and a limited number of triangles', () => {
  const meta = JSON.parse(readFileSync(`${DIR}zombies_meta.json`, 'utf8'));
  const open = (id) => { const b = readFileSync(`${DIR}zombies_${id}.glb`); return JSON.parse(b.toString('utf8', 20, 20 + b.readUInt32LE(12))); };
  const joints = ({ skins, nodes }) => skins[0].joints.map((i) => [nodes[i].name, (nodes[i].children ?? []).map((c) => skins[0].joints.indexOf(c)).filter((c) => c >= 0).sort((a, b) => a - b)]);
  expect(meta.looks.length).toBe(28);
  for (const [id, family] of Object.entries(sources)) {
    const doc = open(id), look = meta.looks.find((l) => l.id === id), most = family === 'brute' ? [14400, 4200, 1300] : [14000, 3500, 1100];
    expect([look.rig, look.kinds, look.source]).toEqual([id, [id], family]);
    expect(joints(doc)).toEqual(joints(open(family)));
    expect(meta.clips[id]).toEqual(meta.clips[family]);
    expect(doc.animations.map((a) => a.name).sort()).toEqual(Object.keys(meta.clips[id]).sort());
    ['', '_1', '_2'].forEach((suffix, level) => {
      const mesh = doc.meshes[doc.nodes.find((n) => n.name === `z_${id}${suffix}`).mesh];
      expect(doc.accessors[mesh.primitives[0].indices].count).toBe(3 * look.tris[level]);
      expect(look.tris[level]).toBeLessThanOrEqual(most[level]);
    });
  }
});

test.skipIf(!HAS)('the worker keeps what each specialist does, and makes his 5 torn parts', async () => {
  const skills = {
    sprinter: ['Run1', 'Run2'], jumper: ['Leap', 'LeapLand'], frog: ['Leap', 'LeapLand', 'Bite'], vomit: ['Spit', 'Run1'], gas: ['Spit', 'Run1'],
    sharkhead: ['Run2', 'Bite'], chainsawhead: ['Bite', 'Run1'], pinhead: ['Charge', 'Slam'], succubus: ['Bite'], incubus: ['Scream', 'Run1'], witch: ['Scream', 'Run1'],
  };
  expect(Object.keys(skills).sort()).toEqual(Object.keys(sources).sort());
  for (const [id, clips] of Object.entries(skills)) {
    const { binary, keep } = rigFiles(`${DIR}zombies_${id}.glb`);
    const out = await buildRig(await Bun.file(`${DIR}zombies_${id}.glb`).arrayBuffer(), await Bun.file(binary).arrayBuffer(), keep);
    const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, new DataView(out).getUint32(0, true))));
    for (const c of ['Idle1', 'Idle2', 'Crawl', ...clips]) expect(doc.clips[c]).toBeDefined();
    expect(doc.rows).toBeLessThanOrEqual(MOST_ROWS);
    expect(doc.fragments.length).toBe(5);
    // the chain and the jaws move: a second pair of texture coordinates
    expect(Boolean(doc.meshes[`z_${id}`].motion)).toBe(['chainsawhead', 'frog', 'sharkhead'].includes(id));
  }
}, 60000);

test('a detached hand includes the fingers, keeps the atlas and closes on the wrist', () => {
  const pos = Float32Array.of(0, -4, 0, 0, 0, 0, 1, 1, 0, -1, 1, 0, 0, 2, 1, 7, -4, 2, 5, -2, 0);
  const bones = new Float32Array(28), weights = new Float32Array(28);
  for (const [i, bone] of [0, 0, 1, 1, 2, 0, 0].entries()) {
    bones[i * 4] = bone;
    weights[i * 4] = 1;
  }
  const mesh = {
    pos, bones, weights, nor: pos, tan: weights, uv: Float32Array.from({ length: 14 }, (_, i) => i),
    idx: Uint32Array.of(0, 2, 3, 2, 3, 4, 0, 5, 6),
  };
  const [cut] = pieces(mesh, [0, 1, 1], [[0, 0, 0]], { add: a => a });
  expect([...cut.idx]).toEqual([0, 1, 2, 1, 2, 3]);
  expect([...cut.uv]).toEqual([0, 1, 4, 5, 6, 7, 8, 9]);
  const world = [...cut.pos].map((x, i) => x + cut.centre[i % 3]);
  expect(world).toEqual([0, 0, 0, 1, 1, 0, -1, 1, 0, 0, 2, 1]);
  expect(cut.support.length).toBe(12);
  expect(pos[1]).toBe(-4);
  expect(() => pieces(mesh, [0, 0, 0], [[0, 0, 0]], { add: a => a })).toThrow(/Empty cut/);
});
