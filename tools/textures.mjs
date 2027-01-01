#!/usr/bin/env bun
// Owner requirement 80: small textures whose texels show near the eye, as on the carpets (decision 97 of the old game, its
// web/sharedTextures.js). The release `models` keeps the full textures; here the models get copies without the mip levels above CAPS and
// with the filter NEAREST near the eye. A mip level is the picture that the maker of the model made for this size, nothing is computed
// anew. The first visit had 263 MB before.
// All models also get tight numbers for their vertices (geometry.mjs).
//   textures.mjs [directory]     writes the models there; without it to build/models, for the editor and the tests
import { read, write } from '../web/node_modules/ktx-parse';
import { existsSync, mkdirSync, readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assemble, tight } from './geometry.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), DIR = join(ROOT, 'models'), OUT = join(ROOT, 'build/models');
/** The largest side of a texture in px. trees.glb, the zombies and the BTR are as their makers made them, as in the old game. */
export const CAPS = {
  'k16.glb': 256, 'kvartal.glb': 256, 'chars_m.glb': 256, 'chars_f.glb': 256, 'lights.glb': 256, 'town_parts.glb': 256, 'detail_parts.glb': 256,
  'weapons.glb': 512, 'arsenal.glb': 512, 'arsenal2.glb': 512, 'attachments.glb': 512, 'c4.glb': 512, 'sacks.glb': 512, 'life_props.glb': 1024, 'turrets.glb': 1024, 'nest.glb': 1024, 'car.glb': 1024,
};
const capOf = (name) => CAPS[name] ?? (VEHICLE.test(name) ? 1024 : 0);
const VEHICLE = /^(car|veh_\w+)\.glb$/;                  // the cars keep their smooth look (requirement 74)
const LEAVES = /^k16_(pond_willow|treeline)$/;           // the trees too: these textures stay as they are
const NEAREST = 9728;

/** The KTX2 file `data` without the mip levels that are larger than `cap` px. */
export function cut(data, cap) {
  const c = read(data), size = Math.max(c.pixelWidth, c.pixelHeight);
  let k = 0;
  while (k < c.levels.length - 1 && size >> k > cap) k++;
  if (!k) return data;
  c.levels.splice(0, k);
  c.pixelWidth >>= k;
  c.pixelHeight >>= k;
  c.levelCount = c.levels.length;
  if (c.globalData) c.globalData.imageDescs = c.globalData.imageDescs.slice(k);
  return write(c, { keepWriter: true });
}

/** The model `file` (a GLB) with small textures; the same picture is in it once. */
export function small(file, cap, smooth = false) {
  const end = 20 + file.readUInt32LE(12), json = JSON.parse(file.toString('utf8', 20, end)), bin = file.subarray(end + 8);
  const trees = json.materials.filter((m) => LEAVES.test(m.name)).flatMap((m) => [m.pbrMetallicRoughness?.baseColorTexture, m.pbrMetallicRoughness?.metallicRoughnessTexture, m.normalTexture]).filter(Boolean).map((t) => json.textures[t.index]);
  const whole = new Set(trees.map((t) => t.extensions.KHR_texture_basisu.source));
  const images = new Map();      // the view of an image -> its new bytes
  json.images.forEach((image, i) => {
    if (image.bufferView === undefined) throw new Error('an image outside of the file');
    const v = json.bufferViews[image.bufferView], data = bin.subarray(v.byteOffset ?? 0, (v.byteOffset ?? 0) + v.byteLength);
    images.set(image.bufferView, image.mimeType !== 'image/ktx2' || whole.has(i) ? data : cut(data, cap));
  });
  if (!smooth) {
    // the trees get samplers of their own before the others change
    const own = trees.map((t) => json.samplers.push({ ...json.samplers[t.sampler] }) - 1);
    json.samplers.forEach((s, i) => { if (!own.includes(i)) s.magFilter = NEAREST; });
    trees.forEach((t, i) => { t.sampler = own[i]; });
  }
  return assemble(json, bin, images);
}

/** Writes what is not there or older than its source. `seen` gets [name, the streams that changed] (geometry.mjs). */
export function smallModels(to = OUT, seen = []) {
  mkdirSync(to, { recursive: true });
  const code = Math.max(...['textures.mjs', 'geometry.mjs'].map((n) => statSync(join(ROOT, 'tools', n)).mtimeMs)), names = readdirSync(DIR).filter((n) => n.endsWith('.glb'));
  let before = 0, after = 0;
  for (const name of names) {
    const from = join(DIR, name), at = join(to, name);
    before += statSync(from).size;
    if (to !== OUT || !existsSync(at) || statSync(at).mtimeMs < Math.max(code, statSync(from).mtimeMs)) {
      const file = readFileSync(from), streams = [];
      writeFileSync(at, tight(capOf(name) ? small(file, capOf(name), VEHICLE.test(name)) : file, streams));
      seen.push([name, streams]);
    }
    after += statSync(at).size;
  }
  return `models: ${names.length}, ${(before / 1e6).toFixed(0)} MB -> ${(after / 1e6).toFixed(0)} MB`;
}

if (import.meta.main) console.log(smallModels(process.argv[2]));
