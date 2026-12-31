// A rig of the zombies (zombies_<rig>.glb) for game/zombies/horde.gd. The graphics card moves these bodies: each frame of
// each clip is a row of a texture with the matrices of all bones, so that a hundred bodies cost the thread of the game
// nothing but the number of a row. The same matrices of the large bones, as floats, give the game the place of a hit.
import { open, tangents } from './body.js';
import { sources } from './specialists.js';
import { pieces } from './specialistPieces.js';
import { createPack } from './pack.js';
import { multiply } from './readFlat.js';
import { picture } from './basis.js';
import { unpackGlb } from './unpackGlb.js';

export const FPS = 30;
/** Rows of the texture of a rig, as in build_clips.py of kalkune-16. WebGL 2 promises 2048, and each card that runs the game has 4096. */
export const MOST_ROWS = 3072;
/** The bones of the hit capsules and of the ragdoll: the first ones of the table `poses`. */
export const LARGE = ['pelvis', 'spine_01', 'spine_02', 'spine_03', 'neck_01', 'head', 'upperarm_l', 'lowerarm_l', 'hand_l', 'upperarm_r', 'lowerarm_r', 'hand_r',
  'thigh_l', 'calf_l', 'foot_l', 'thigh_r', 'calf_r', 'foot_r'];
/** The bodies of the ragdoll, in the order of `BODY` of the old actors.js. */
export const PARTS = ['pelvis', 'chest', 'head', 'upperarm_l', 'upperarm_r', 'lowerarm_l', 'lowerarm_r', 'thigh_l', 'thigh_r', 'calf_l', 'calf_r'];
/** The bones at which a part tears off, in the order of the bits of `lost`. */
export const CUTS = ['head', 'lowerarm_l', 'lowerarm_r', 'calf_l', 'calf_r'];
const PART_OF = { Root: 'pelvis', pelvis: 'pelvis', spine_01: 'pelvis', spine_02: 'chest', spine_03: 'chest', clavicle_l: 'chest', clavicle_r: 'chest', neck_01: 'head', head: 'head' };
const HITS = ['HitChest', 'HitHead'];
const partOf = (bone) => PART_OF[bone] ?? (/^(upperarm|lowerarm|thigh|calf)_/.test(bone) ? bone : `${/^(foot|ball)_/.test(bone) ? 'calf' : 'lowerarm'}_${bone.at(-1)}`);

const f32 = new Float32Array(1), u32 = new Uint32Array(f32.buffer);
function half(x) {
  f32[0] = x;
  const b = u32[0], sign = (b >>> 16) & 0x8000, e = ((b >>> 23) & 0xff) - 112;
  if (e >= 31) return sign | 0x7bff;
  if (e <= 0) return e < -10 ? sign : sign | (((b & 0x7fffff) | 0x800000) + (1 << (13 - e)) >> (14 - e));
  return sign | Math.min(0x7bff, (e << 10) + (((b & 0x7fffff) + 0x1000) >> 13));
}
/** The inverse of a turn and a move. */
function inverse(m) {
  const o = [m[0], m[4], m[8], 0, m[1], m[5], m[9], 0, m[2], m[6], m[10], 0, 0, 0, 0, 1];
  for (let r = 0; r < 3; r++) o[12 + r] = -(o[r] * m[12] + o[4 + r] * m[13] + o[8 + r] * m[14]);
  return o;
}
function compose([x, y, z, w], [a, b, c]) {
  return [1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0, 2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0,
    2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0, a, b, c, 1];
}
function sample({ times, values, n }, t) {
  let k = 0;
  while (k < times.length - 2 && times[k + 1] <= t) k++;
  const l = Math.min(k + 1, times.length - 1), span = times[l] - times[k], f = span > 0 ? Math.min(1, Math.max(0, (t - times[k]) / span)) : 0;
  const a = values.subarray(k * n, k * n + n), b = values.subarray(l * n, l * n + n);
  const s = n === 4 && a[0] * b[0] + a[1] * b[1] + a[2] * b[2] + a[3] * b[3] < 0 ? -1 : 1;
  const out = Array.from(a, (v, i) => v + (s * b[i] - v) * f);
  if (n === 4) { const len = Math.hypot(...out); return out.map((v) => v / len); }
  return out;
}

/** clips_<rig>.bin (blender/zombies/clipfile.py of the old game has its form): the differences of frames as numbers again. */
async function readClips(data) {
  const n = new DataView(data).getUint32(0, true), head = JSON.parse(new TextDecoder().decode(new Uint8Array(data, 4, n)));
  const raw = new Uint8Array(await new Response(new Blob([new Uint8Array(data, 4 + n)]).stream().pipeThrough(new DecompressionStream('deflate'))).arrayBuffer());
  const { bones } = head, high = raw.length / 2;
  let at = 0;
  const run = (rows, scale) => {      // one number of all frames
    const out = new Float32Array(rows);
    for (let f = 0, v = 0; f < rows; f++, at++) out[f] = (v += (raw[at] | raw[high + at] << 8) << 16 >> 16) / scale;
    return out;
  };
  const track = (n, times, scale) => {
    const parts = Array.from({ length: n }, () => run(times.length, scale)), values = new Float32Array(n * times.length);
    parts.forEach((p, i) => p.forEach((v, f) => { values[n * f + i] = v; }));
    return { times, values, n };
  };
  const clips = head.clips.map(({ name, rows, fps, ...info }) => {
    const times = Float32Array.from({ length: rows }, (_, f) => f / fps), tracks = Object.fromEntries(bones.map((b) => [b, { rotation: track(4, times, 8191) }]));
    tracks.pelvis.translation = track(3, times, 8192);
    return { name, fps, frames: rows, dur: (rows - 1) / fps, tracks, info };
  });
  return { ...head, clips };
}

/**
 * On a distant mesh drop the small influences once, here in the worker.
 * A weak influence far from its joint can move a loose hem more than a
 * strong one at the knee. Test the reduced blend on the rig's own poses.
 */
export function distantWeights(level, pos, joints, weights, samples, pairs = []) {
  if (!level || !samples.length) return weights;
  const out = weights.slice(), limit = level === 1 ? .036 : .096;
  for (let i = 0, v = 0; i < weights.length; i += 4, v += 3) {
    const top = Math.max(weights[i], weights[i + 1], weights[i + 2], weights[i + 3]);
    let cutoff = level === 1 ? Math.min(.2, top) : top;
    for (;;) {
      let sum = 0, kept = 0, next = 0;
      for (let j = i; j < i + 4; j++) {
        sum += weights[j];
        if (weights[j] >= cutoff) kept += weights[j];
        else next = Math.max(next, weights[j]);
      }
      if (!next) break;
      // Redistribute each dropped weight over the bones we keep. Estimate
      // how far its share of the vertex can move for each pair of bones.
      let error = 0;
      for (let a = i; a < i + 4; a++) if (weights[a] >= cutoff) {
        for (let b = i; b < i + 4; b++) if (weights[b] > 0 && weights[b] < cutoff) {
          const key = Math.min(joints[a], joints[b]) * samples.length + Math.max(joints[a], joints[b]);
          const poses = pairs[key] ??= extremes(samples[joints[a]], samples[joints[b]]);
          let worst = 0;
          for (let t = 0; t < poses.length; t++) {
            const d = poses[t];
            const x = d[0] * pos[v] + d[4] * pos[v + 1] + d[8] * pos[v + 2] + d[12];
            const y = d[1] * pos[v] + d[5] * pos[v + 1] + d[9] * pos[v + 2] + d[13];
            const z = d[2] * pos[v] + d[6] * pos[v + 1] + d[10] * pos[v + 2] + d[14];
            worst = Math.max(worst, x * x + y * y + z * z);
          }
          error += Math.sqrt(worst) * weights[a] * weights[b];
        }
      }
      // About two pixels at the beginning of each level (720p, 72 degrees, 9 or 24 m).
      if (error > limit * kept * sum) {
        cutoff = next;
        continue;
      }
      for (let j = i; j < i + 4; j++) out[j] = weights[j] >= cutoff ? weights[j] / kept : 0;
      break;
    }
  }
  return out;
}

// Keep the pose in which the axes of the two bones point farthest apart
// for each of x, y and z. Also keep the greatest translation.
function extremes(a, b) {
  const result = new Set();
  for (let c = 0; c < 16; c += 4) {
    let best = -1, selected = 0;
    for (let k = c; k < a.length; k += 16) {
      const x = a[k] - b[k], y = a[k + 1] - b[k + 1], z = a[k + 2] - b[k + 2];
      const n = x * x + y * y + z * z;
      if (n > best) { best = n; selected = k - c; }
    }
    result.add(selected);
  }
  return Array.from(result, start => {
    const m = new Float32Array(16);
    for (let i = 0; i < 16; i++) m[i] = a[start + i] - b[start + i];
    return m;
  });
}
/**
 * @param {ArrayBuffer} data zombies_<rig>.glb
 * @param {ArrayBuffer} [more] clips_<rig>.bin: more clips, and the names of those in `data` that go out or need only 15 rows a second
 * @param {string[]} [keep] actions used by this look even when its family omits them
 * @returns {Promise<ArrayBuffer>} a pack: { bones: [name], info: [bits for the shader], rest: run (16 floats for each bone), rows, matrices: run (half
 *   floats, RGBA, 3 texels for each bone), poses: run (12 floats for each bone of LARGE), clips: { name: [first row, frames, seconds, frames a second] },
 *   more: { name: {what clips_<rig>.bin says of a clip} }, hits: { name: [first row, frames, seconds] }, meshes: { name: { pos, nor, tan, uv, bones, weights, idx, material } }, materials, images }
 */
export async function buildRig(data, more, keep = []) {
  const src = open(await unpackGlb(data)), pack = createPack(), { doc } = src, skin = doc.skins[0], count = skin.joints.length;
  const names = skin.joints.map((j) => doc.nodes[j].name), parent = new Map();
  doc.nodes.forEach((n, i) => n.children?.forEach((c) => parent.set(c, i)));
  const up = skin.joints.map((j) => skin.joints.indexOf(parent.get(j)));       // the parent of each bone, −1 = the root
  const under = (i, bone) => { for (; i >= 0; i = up[i]) if (names[i] === bone) return true; return false; };
  const order = skin.joints.map((_, i) => i).sort((a, b) => depth(a) - depth(b));
  function depth(i) { let d = 0; while ((i = up[i]) >= 0) d++; return d; }

  const inverseBind = src.read(skin.inverseBindMatrices), bind = names.map((_, i) => inverse(inverseBind.slice(16 * i, 16 * i + 16)));
  const local = skin.joints.map((j) => ({ rotation: doc.nodes[j].rotation ?? [0, 0, 0, 1], translation: doc.nodes[j].translation ?? [0, 0, 0] }));
  const { out, slow, clips: added } = more ? await readClips(more) : { out: [], slow: [], clips: [] };
  const read = new Map(), values = (i) => { if (!read.has(i)) read.set(i, src.read(i)); return read.get(i); };
  const clips = doc.animations.filter((a) => !out.includes(a.name) || keep.includes(a.name)).map((a) => {
    const tracks = names.map(() => ({})), fps = slow.includes(a.name) ? FPS / 2 : FPS;
    let dur = 0;
    for (const { sampler, target } of a.channels) {
      const bone = names.indexOf(doc.nodes[target.node].name), s = a.samplers[sampler];
      if (bone < 0 || target.path === 'scale') continue;      // a torn limb is a matter of the shader: no clip sets a scale
      const times = values(s.input);
      dur = Math.max(dur, times.at(-1));
      tracks[bone][target.path] = { times, values: values(s.output), n: target.path === 'rotation' ? 4 : 3 };
    }
    return { name: a.name, tracks, dur, fps, frames: Math.ceil(dur * fps - 0.01) + 1 };
  });
  clips.push(...added.map((c) => ({ ...c, tracks: names.map((n) => c.tracks[n] ?? {}) })));
  /** The matrices bone × inverse bind at the time `t`; `only(bone)` = the bones that move, the others stay at the time 0. */
  const pose = (clip, t, only = () => true) => {
    const at = new Array(count);
    for (const i of order) {
      const tr = clip.tracks[i], k = only(i) ? t : 0;
      const m = compose(tr.rotation ? sample(tr.rotation, k) : local[i].rotation, tr.translation ? sample(tr.translation, k) : local[i].translation);
      at[i] = up[i] < 0 ? m : multiply(at[up[i]], m);
    }
    return at;
  };

  const plain = clips.filter((c) => !HITS.includes(c.name)), hits = clips.filter((c) => HITS.includes(c.name));
  const rows = clips.reduce((n, c) => n + c.frames, 0), width = 3 * count;
  const matrices = new Uint16Array(rows * width * 4), poses = new Float32Array(plain.reduce((n, c) => n + c.frames, 0) * LARGE.length * 12);
  if (rows > MOST_ROWS) throw new Error(`zombies: ${rows} rows, a texture has at least ${MOST_ROWS}`);
  const large = LARGE.map((n) => names.indexOf(n));
  if (large.includes(-1)) throw new Error('zombies: a bone is missing');
  const write = (row, bone, m) => {
    const at = 4 * (row * width + 3 * bone);
    for (let r = 0; r < 3; r++) for (let c = 0; c < 4; c++) matrices[at + 4 * r + c] = half(m[4 * c + r]);
  };
  const table = {}, additive = {};
  // Five poses a second and the last of each clip, grouped by bone and still at full precision.
  const stride = c => Math.max(1, Math.round(.2 * c.fps));
  const size = plain.reduce((sum, c) => sum + Math.ceil((c.frames - 1) / stride(c)) + 1, 0);
  const samples = Array.from({ length: count }, () => new Float32Array(16 * size));
  let offset = 0;
  let row = 0;
  for (const c of plain) {
    table[c.name] = [row, c.frames, c.dur, c.fps];
    for (let f = 0; f < c.frames; f++, row++) {
      const at = pose(c, f / c.fps);
      const skins = at.map((m, i) => multiply(m, Array.from(inverseBind.subarray(16 * i, 16 * i + 16))));
      skins.forEach((m, i) => write(row, i, m));
      if (f % stride(c) === 0 || f === c.frames - 1) {
        for (let i = 0; i < count; i++) samples[i].set(skins[i], offset);
        offset += 16;
      }
      large.forEach((b, k) => { const m = skins[b]; poses.set([m[0], m[1], m[2], m[4], m[5], m[6], m[8], m[9], m[10], m[12], m[13], m[14]], 12 * (row * LARGE.length + k)); });
    }
  }
  // A hit moves the upper body on top of any clip: the way of each bone from its first frame, in the frame of spine_01
  const spine = names.indexOf('spine_01');
  for (const c of hits) {
    additive[c.name] = [row, c.frames, c.dur];
    const from = pose(c, 0), frame = from[spine], back = inverse(frame), still = from.map(inverse);
    for (let f = 0; f < c.frames; f++, row++) {
      pose(c, f / FPS, (i) => under(i, 'spine_01')).forEach((m, i) => write(row, i, multiply(back, multiply(multiply(m, still[i]), frame))));
    }
  }

  const meshes = {}, pairs = [];
  let fragments;
  for (const node of doc.nodes) {
    if (node.mesh === undefined) continue;
    const p = doc.meshes[node.mesh].primitives[0], at = p.attributes, idx = Uint32Array.from(src.read(p.indices, true));
    const pos = src.read(at.POSITION), nor = src.read(at.NORMAL), uv = src.read(at.TEXCOORD_0), tan = tangents(pos, nor, uv, idx);
    for (let i = 0; i < idx.length; i += 3) [idx[i + 1], idx[i + 2]] = [idx[i + 2], idx[i + 1]];      // Godot: clockwise
    const bones = src.read(at.JOINTS_0), level = node.name.endsWith('_2') ? 2 : node.name.endsWith('_1') ? 1 : 0;
    const weights = distantWeights(level, pos, bones, src.read(at.WEIGHTS_0), samples, pairs);
    meshes[node.name] = { pos: pack.add(pos), nor: pack.add(nor), tan: pack.add(tan), uv: pack.add(uv), bones: pack.add(bones), weights: pack.add(weights), idx: pack.add(idx), material: p.material };
    if (node.name.startsWith('z_') && Object.hasOwn(sources, node.name.slice(2))) {
      const cuts = names.map((_, i) => CUTS.findIndex(c => under(i, c)) + 1);
      const joints = CUTS.map(c => bind[names.indexOf(c)].slice(12, 15));
      fragments = pieces({ pos, nor, tan, uv, bones, weights, idx }, cuts, joints, pack);
    }
    if (at.TEXCOORD_1 !== undefined && /^z_(chainsawhead|frog|sharkhead)(_[12])?$/.test(node.name))
      meshes[node.name].motion = pack.add(src.read(at.TEXCOORD_1));
  }
  const image = (t) => doc.textures[t.index].extensions?.KHR_texture_basisu?.source ?? doc.textures[t.index].source;
  return pack.finish({
    bones: names, rows, clips: table, more: Object.fromEntries(added.map((c) => [c.name, c.info])), hits: additive, meshes, fragments, distantWeights: true,
    info: names.map((n, i) => PARTS.indexOf(partOf(n)) | (under(i, 'spine_01') ? 16 : 0) | (under(i, 'spine_03') ? 32 : 0) | (CUTS.findIndex((c) => under(i, c)) + 1) << 6),
    rest: pack.add(new Float32Array(bind.flat())), matrices: pack.add(matrices), poses: pack.add(poses),
    materials: doc.materials.map((m) => ({ albedo: image(m.pbrMetallicRoughness.baseColorTexture), orm: image(m.pbrMetallicRoughness.metallicRoughnessTexture), normal: image(m.normalTexture), glow: image(m.emissiveTexture), strength: m.emissiveFactor[0], cutoff: m.alphaCutoff ?? 0.5 })),
    images: doc.images.map((i) => { const { bytes, raw } = picture(src.bytes(i.bufferView)); return { type: i.mimeType, run: pack.add(bytes), raw }; }),
  });
}
