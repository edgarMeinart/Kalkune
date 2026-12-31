import { test, expect, afterAll } from 'bun:test';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { addSounds, checkPack, ordinaryFiles, writePreviewModel } from '../../tools/specialists.mjs';
import { rigFiles, sources } from '../src/specialists.js';
import { pieces } from '../src/specialistPieces.js';
import { buildRig, MOST_ROWS } from '../src/zombieRig.js';
import { createSounds } from '../src/sounds.js';

const dir = mkdtempSync(join(tmpdir(), 'k16-specialists-'));
afterAll(() => rmSync(dir, { recursive: true }));

// The fields that the preflight reads, without any real model files.
function model(id, reversed = false) {
  const joints = Array.from({ length: 53 }, (_, i) => i);
  const doc = {
    skins: [{ joints: reversed ? [...joints].reverse() : joints }],
    nodes: [...joints.map(i => ({ name: 'joint' + i })), ...['', '_1', '_2'].map((suffix, mesh) => ({ name: 'z_' + id + suffix, mesh, skin: 0 }))],
    meshes: [0, 1, 2].map(indices => ({ primitives: [{ material: 0, indices }] })),
    materials: [{}], images: [{}, {}, {}, {}],
    accessors: [{ count: 300 }, { count: 150 }, { count: 60 }],
    animations: [{ name: 'Bite' }],
  };
  const entry = Buffer.from(JSON.stringify(doc));
  const header = Buffer.alloc(20);
  header.write('glTF');
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(20 + entry.length, 8);
  header.writeUInt32LE(entry.length, 12);
  header.write('JSON', 16);
  const file = Buffer.concat([header, entry]);
  writeFileSync(join(dir, 'zombies_' + id + '.glb'), file);
  return createHash('sha256').update(file).digest('hex');
}

function fixture() {
  const sources = { avg: ['chainsawhead', 'incubus'], brute: ['pinhead'], fat: ['vomit', 'gas'],
    fem: ['succubus', 'witch'], thin: ['sprinter', 'jumper', 'frog', 'sharkhead'] };
  const timing = { Bite: { dur: 1.27, hit: 0.5, loop: false } };
  const clips = {}, looks = [], base = {};
  for (const [source, ids] of Object.entries(sources)) {
    base[source] = timing;
    model(source);
    for (const id of ids) {
      looks.push({ id, source, rig: id, kinds: [id], h: 1.7, r: 0.25, tris: [100, 50, 20], sha256: model(id) });
      clips[id] = structuredClone(timing);
    }
  }
  writeFileSync(join(dir, 'zombies_meta.json'), JSON.stringify({ clips: base }));
  return { revision: 1, clips, looks };
}

function check(meta) {
  writeFileSync(join(dir, 'specialists.json'), JSON.stringify(meta));
  return checkPack(dir, dir);
}

test('the preview needs a complete, undamaged pack of the right revision', () => {
  const meta = fixture();
  expect(check(meta).looks).toHaveLength(11);
  expect(() => check({ ...meta, revision: 2 })).toThrow(/revision/);
  expect(() => check({ ...meta, looks: meta.looks.slice(1) })).toThrow(/complete/);
  meta.looks[1].sha256 = 'f'.repeat(64);
  expect(() => check(meta)).toThrow(/Damaged/);
});

test('reject a correct hash with wrong joints, triangle counts or hit times', () => {
  const meta = fixture();
  const first = meta.looks[0];
  first.sha256 = model(first.id, true);
  expect(() => check(meta)).toThrow(/skeleton/);
  first.sha256 = model(first.id);
  first.tris[1] = 51;
  expect(() => check(meta)).toThrow(/meshes/);
  first.tris[1] = 50;
  meta.clips.gas.Bite.hit += 0.1;
  expect(() => check(meta)).toThrow(/timing/);
});

test('preview hashes describe the web geometry and leave the source alone', () => {
  const input = join(import.meta.dir, '../../models/zombies_thin.glb');
  if (!existsSync(input)) return;
  const path = join(dir, 'preview.glb'), again = join(dir, 'again.glb');
  const hash = data => createHash('sha256').update(data).digest('hex');
  const original = readFileSync(input), digest = hash(original);
  const shipped = writePreviewModel(input, path);
  expect(hash(readFileSync(input))).toBe(digest);
  expect(hash(readFileSync(path))).toBe(shipped);
  expect(readFileSync(path).length).toBeLessThanOrEqual(original.length);
  expect(writePreviewModel(path, again)).toBe(shipped);
});

test('ordinary rigs keep the default file names and clip selection', () => {
  expect(rigFiles('models/zombies_fat.glb')).toEqual({ binary: 'models/clips_fat.bin', keep: [] });
  expect(() => rigFiles('models/specialists/zombies_mistake.glb')).toThrow(/Unknown/);
  for (const [role, source] of Object.entries(sources)) {
    const rig = rigFiles('./models/specialists/zombies_' + role + '.glb');
    expect(rig.binary).toBe('./models/clips_' + source + '.bin');
  }
});

const models = new URL('../../models/', import.meta.url).pathname;
test.skipIf(!existsSync(models + 'clips_avg.bin'))('the packed GPU clips include the field run, spit and rally for the roles that need them', async () => {
  for (const [id, action] of [['vomit', 'Spit'], ['gas', 'Spit'], ['incubus', 'Scream'], ['chainsawhead', 'Run1']]) {
    const { binary, keep } = rigFiles(models + 'specialists/zombies_' + id + '.glb');
    for (const selected of [[], keep]) {
      const out = await buildRig(await Bun.file(models + 'zombies_' + sources[id] + '.glb').arrayBuffer(),
        await Bun.file(binary).arrayBuffer(), selected);
      const n = new DataView(out).getUint32(0, true);
      const doc = JSON.parse(new TextDecoder().decode(new Uint8Array(out, 4, n)));
      expect(doc.rows).toBeLessThanOrEqual(MOST_ROWS);
      expect(Boolean(doc.clips[action])).toBe(selected.length > 0);
      expect(Boolean(doc.clips.Run1)).toBe(selected.length > 0);
      expect(doc.clips.DigOut).toBeUndefined();
    }
  }
});

test('the preview appends a single late pack and keeps the ordinary sound offsets', async () => {
  const sfx = join(dir, 'models/sfx');
  mkdirSync(sfx, { recursive: true });
  const original = { packs: ['pack_0.bin'], files: { 'old.ogg': [0, 0, 4] } };
  writeFileSync(join(sfx, 'packs.json'), JSON.stringify(original));
  writeFileSync(join(sfx, 'pack_0.bin'), 'OggS');
  addSounds(dir);
  const index = JSON.parse(readFileSync(join(sfx, 'packs.json'), 'utf8'));
  expect(index.packs).toEqual(['pack_0.bin', 'specialists.bin']);
  expect(index.files['old.ogg']).toEqual([0, 0, 4]);
  const reads = [];
  const sound = createSounds({ dir: sfx, get: async path => {
    reads.push(path);
    return Bun.file(path).arrayBuffer();
  } });
  await sound('old.ogg');
  expect(reads).not.toContain(join(sfx, 'specialists.bin'));
  const titles = Object.keys(index.files).filter(n => n.startsWith('z_sp_'));
  expect(titles).toHaveLength(9);
  for (const name of titles) {
    const data = await sound(name);
    expect(new TextDecoder().decode(new Uint8Array(data, 0, 4))).toBe('OggS');
    expect(Buffer.compare(Buffer.from(data), readFileSync(new URL('../../data/specialists/' + name, import.meta.url)))).toBe(0);
  }
  expect(reads.filter(r => r.endsWith('specialists.bin'))).toHaveLength(1);
  expect(() => addSounds(dir)).toThrow(/new Ogg/);
});


test('the optional 274 overlay only replaces matching ordinary models and their mesh counts', () => {
  const base = join(dir, 'original');
  mkdirSync(base);
  const name = 'zombies_meta.json';
  const first = { id: 'avg', rig: 'avg', kinds: ['walker'], h: 1.7, r: .3, tris: [83, 42, 18] };
  const meta = { looks: [first], clips: { avg: { Bite: { dur: 1.27, hit: .5, loop: false } } } };
  model('avg');
  writeFileSync(join(base, name), JSON.stringify(meta));
  writeFileSync(join(base, 'zombies_avg.glb'), readFileSync(join(dir, 'zombies_avg.glb')));
  const check = () => {
    writeFileSync(join(dir, name), JSON.stringify(meta));
    return ordinaryFiles(dir, base);
  };
  expect(check).toThrow(/mesh/);
  first.tris = [100, 50, 20];
  expect(check()).toEqual([name, 'zombies_avg.glb']);
  first.h = 1.85;
  expect(check).toThrow(/capsules/);
  first.h = 1.7;
  model('avg', true);
  expect(check).toThrow(/rig/);
});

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
