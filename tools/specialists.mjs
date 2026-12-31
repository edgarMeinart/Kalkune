#!/usr/bin/env bun
// tools/build.sh, then tools/specialists.mjs <unpacked review pack> [--base <models>].
// The output is a sibling of the normal build. Pages only deploys build/web.
import { cpSync, copyFileSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { rigFiles, sources as roles } from '../web/src/specialists.js';
import { buildRig } from '../web/src/zombieRig.js';
import { tight } from './geometry.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));

function glb(dir, id, hash) {
  const name = 'zombies_' + id + '.glb', data = readFileSync(join(dir, name));
  if (data.length < 20 || data.toString('ascii', 0, 4) !== 'glTF' || data.readUInt32LE(4) !== 2 ||
      data.readUInt32LE(8) !== data.length || data.toString('ascii', 16, 20) !== 'JSON' ||
      (hash !== undefined && createHash('sha256').update(data).digest('hex') !== hash))
    throw Error('Damaged file: ' + name);
  return JSON.parse(data.toString('utf8', 20, 20 + data.readUInt32LE(12)));
}

// Each role uses its family's existing binary clips at doors, walls and vehicles.
// The indexes in those clips are only valid for this exact joint order.
function skeleton(doc) {
  const joints = doc.skins?.[0]?.joints;
  if (joints?.length !== 53 || new Set(joints).size !== 53) throw Error('Expected 53 different joints');
  return joints.map(i => {
    const n = doc.nodes[i];
    return [n.name, (n.children ?? []).map(j => joints.indexOf(j)).filter(j => j >= 0).sort((a, b) => a - b)];
  });
}

export function checkPack(pack, base = join(root, 'build/web/models')) {
  const meta = JSON.parse(readFileSync(join(pack, 'specialists.json'), 'utf8'));
  const original = JSON.parse(readFileSync(join(base, 'zombies_meta.json'), 'utf8'));
  const expected = Object.keys(roles);
  if (meta.revision !== 1 || meta.looks?.length !== expected.length ||
      !isDeepStrictEqual(Object.keys(meta.clips ?? {}).sort(), expected.sort()))
    throw Error('Expected the complete revision 1 specialist pack');
  const skeletons = {};
  for (const [id, source] of Object.entries(roles)) {
    const look = meta.looks.find(l => l.id === id);
    if (!look || look.rig !== id || look.source !== source || !isDeepStrictEqual(look.kinds, [id]) ||
        !(look.h > 0 && look.r > 0) || !/^[0-9a-f]{64}$/.test(look.sha256))
      throw Error('Wrong specialist or source skeleton: ' + id);
    const model = glb(pack, id, look.sha256);
    skeletons[source] ??= skeleton(glb(base, source));
    if (!isDeepStrictEqual(skeleton(model), skeletons[source])) throw Error('Incompatible skeleton: ' + id);
    const limit = source === 'brute' ? [14400, 4200, 1300] : [14000, 3500, 1100];
    if (model.materials?.length !== 1 || model.images?.length !== 4 || model.meshes?.length !== 3 ||
        !['', '_1', '_2'].every((suffix, level) => {
          const node = model.nodes.find(n => n.name === 'z_' + id + suffix && n.skin === 0);
          const parts = model.meshes[node?.mesh]?.primitives;
          return parts?.length === 1 && parts[0].material === 0 && look.tris[level] > 0 &&
            look.tris[level] <= limit[level] && model.accessors[parts[0].indices].count === 3 * look.tris[level];
        })) throw Error('Wrong meshes or material: ' + id);
    if (!original.clips[source] || !isDeepStrictEqual(meta.clips[id], original.clips[source]) ||
        !isDeepStrictEqual(model.animations.map(c => c.name).sort(), Object.keys(meta.clips[id]).sort()))
      throw Error('Incompatible clip names or timing: ' + id);
  }
  return meta;
}

// The same preview may show the seven replacement rigs under review in
// issue 274. Only overlay this closed list, never a model lock or .bin files.
export function ordinaryFiles(from, base) {
  const name = 'zombies_meta.json';
  const read = dir => JSON.parse(readFileSync(join(dir, name), 'utf8'));
  const original = read(base), candidate = read(from);
  const contract = meta => meta.looks.map(({ id, rig, kinds, h, r }) => ({ id, rig, kinds, h, r }));
  if (!isDeepStrictEqual(candidate.clips, original.clips) || !isDeepStrictEqual(contract(candidate), contract(original)))
    throw Error('Expected the ordinary looks in game order with the original capsules and timings');
  const files = [name];
  for (const [rig, clips] of Object.entries(original.clips)) {
    const model = glb(from, rig);
    if (!isDeepStrictEqual(skeleton(model), skeleton(glb(base, rig))) ||
        !isDeepStrictEqual(model.animations.map(c => c.name).sort(), Object.keys(clips).sort()))
      throw Error('Wrong ordinary rig or animation set: ' + rig);
    for (const look of candidate.looks.filter(l => l.rig === rig)) {
      for (const [i, suffix] of ['', '_1', '_2'].entries()) {
        const node = model.nodes.find(n => n.name === 'z_' + look.id + suffix && n.skin === 0);
        const mesh = model.meshes[node?.mesh];
        if (!mesh || mesh.primitives.length !== 1 || model.accessors[mesh.primitives[0].indices].count !== 3 * look.tris[i])
          throw Error('Missing or damaged ordinary mesh: ' + look.id + suffix);
      }
    }
    files.push('zombies_' + rig + '.glb');
  }
  return files;
}

// Read the packed models back through the same worker functions as Godot.
// Bad KTX2 references, missing actions or an oversized animation texture
// must fail locally before a server can assign the preview a whole horde.
export async function checkBakes(pack, base, onRig) {
  const skills = {
    sprinter: ['Run1', 'Run2'], jumper: ['Leap', 'LeapLand'], frog: ['Leap', 'LeapLand', 'Bite'],
    vomit: ['Spit', 'Run1'], gas: ['Spit', 'Run1'], sharkhead: ['Run2', 'Bite'], chainsawhead: ['Bite', 'Run1'],
    pinhead: ['Charge', 'Slam'], succubus: ['Bite'], incubus: ['Scream', 'Run1'], witch: ['Scream', 'Run1'],
  };
  for (const id of Object.keys(roles)) {
    const file = 'zombies_' + id + '.glb';
    const { binary, keep } = rigFiles(join(base, 'specialists', file));
    const data = await buildRig(await Bun.file(join(pack, file)).arrayBuffer(), await Bun.file(binary).arrayBuffer(), keep);
    const n = new DataView(data).getUint32(0, true);
    const table = JSON.parse(new TextDecoder().decode(new Uint8Array(data, 4, n)));
    for (const action of ['Idle1', 'Idle2', 'Crawl', ...skills[id]]) {
      if (!table.clips[action]) throw Error('Missing GPU clip ' + id + '/' + action);
    }
    if (table.fragments?.length !== 5 || table.fragments.some(f => f.idx[1] < 12 ||
        !f.centre.every(Number.isFinite) || f.support[1] < 48 || f.support[1] > 98 * 12))
      throw Error('Expected five detached parts with floor contacts on ' + id);
    if (['chainsawhead', 'frog', 'sharkhead'].includes(id)) {
      for (const suffix of ['', '_1']) {
        const name = 'z_' + id + suffix, mesh = table.meshes[name];
        if (!mesh.motion || mesh.motion[1] * 3 !== mesh.pos[1] * 2)
          throw Error('Missing secondary motion on ' + name);
        const [start, bytes] = mesh.motion;
        const uv = new Float32Array(data, ((4 + n + 3) & ~3) + start, bytes / 4);
        let moving = 0;
        for (let i = 0; i < uv.length; i += 2) {
          if (!uv[i]) continue;
          if (id === 'chainsawhead') {
            if (!(uv[i] >= 1 && uv[i] <= 2.583 && uv[i + 1] > 0 && uv[i + 1] < .15))
              throw Error('Cutter off the guide on ' + name);
          } else if (!(Math.hypot(uv[i] - 1, uv[i + 1]) < .35)) {
            throw Error('Invalid jaw hinge on ' + name);
          }
          moving++;
        }
        if (!moving || moving === uv.length / 2) throw Error('Expected only marked parts to move on ' + name);
      }
    }
    if (onRig) await onRig(id, data);
    console.log(id, table.rows, 'rows including', skills[id].join(', '));
  }
}

// Only the extra build has this entry in its sound index. As with other
// siege sounds, the browser requests the pack on the first siege.
export function addSounds(out) {
  const cues = JSON.parse(readFileSync(join(root, 'game/zombies/specialist_mix.json'), 'utf8'));
  const dir = join(out, 'models/sfx'), file = join(dir, 'packs.json');
  const index = JSON.parse(readFileSync(file, 'utf8'));
  const blocks = [];
  let size = 0;
  for (const title of Object.keys(cues)) {
    const name = title + '.ogg';
    const bytes = readFileSync(join(root, 'data/specialists', name));
    if (Object.hasOwn(index.files, name) || bytes.toString('ascii', 0, 4) !== 'OggS')
      throw Error('Expected a new Ogg cue: ' + name);
    index.files[name] = [index.packs.length, size, bytes.length];
    blocks.push(bytes);
    size += bytes.length;
  }
  index.packs.push('specialists.bin');
  writeFileSync(join(dir, 'specialists.bin'), Buffer.concat(blocks));
  writeFileSync(file, JSON.stringify(index));
}

// Match the normal export's vertex precision. The review archive and its
// checksums stay intact. The preview index describes the files sent to the browser.
export function writePreviewModel(input, output) {
  const data = tight(readFileSync(input));
  writeFileSync(output, data);
  return createHash('sha256').update(data).digest('hex');
}

if (import.meta.main) {
  if (process.argv.length !== 3 && !(process.argv.length === 5 && process.argv[3] === '--base'))
    throw Error('Use tools/specialists.mjs <directory containing specialists.json> [--base <ordinary models directory>]');
  const pack = resolve(process.argv[2]), web = join(root, 'build/web'), out = join(root, 'build/specialists');
  const extra = process.argv[4] && resolve(process.argv[4]);
  for (const input of [pack, extra].filter(Boolean)) {
    if (input === out || input.startsWith(out + '/')) throw Error('Keep source files outside build/specialists');
  }
  const ordinary = extra ? ordinaryFiles(extra, join(web, 'models')) : [];
  const meta = checkPack(pack);
  const html = readFileSync(join(web, 'index.html'), 'utf8');
  if (!html.includes('<head>') || html.includes('k16-specialists')) throw Error('Expected an ordinary web build');
  const stage = mkdtempSync(out + '-');
  try {
    cpSync(web, stage, { recursive: true });
    const models = join(stage, 'models'), dir = join(models, 'specialists');
    for (const file of ordinary) {
      const input = join(extra, file), output = join(models, file);
      if (file.endsWith('.glb')) writePreviewModel(input, output);
      else copyFileSync(input, output);
    }
    if (extra) ordinaryFiles(models, join(web, 'models'));
    mkdirSync(dir);
    for (const look of meta.looks) {
      const body = 'zombies_' + look.id + '.glb';
      look.sha256 = writePreviewModel(join(pack, body), join(dir, body));
    }
    writeFileSync(join(dir, 'specialists.json'), JSON.stringify(meta));
    checkPack(dir, models);
    await checkBakes(dir, models);
    addSounds(stage);
    writeFileSync(join(stage, 'index.html'), html.replace('<head>', '<head>\n\t\t<meta name="k16-specialists" content="1">'));
    execFileSync('bun', [join(root, 'tools/hashes.mjs'), stage], { stdio: 'inherit' });
    rmSync(out, { recursive: true, force: true });
    renameSync(stage, out);
  } finally {
    rmSync(stage, { recursive: true, force: true });
  }
  console.log('Local siege ready in build/specialists. Use a loopback server and ?specialists=1.');
}
