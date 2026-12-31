// Downloads a model and makes it readable for Godot, away from the thread of the game.
import { createGet } from './again.js';
import { createKept } from './kept.js';
import { prepare } from './basis.js';
import { buildBody } from './body.js';
import { flattenGlb } from './flattenGlb.js';
import { buildCurtains } from './curtains.js';
import { buildLamps } from './lamps.js';
import { buildPlants } from './plants.js';
import { createDestruction } from './destruction/index.js';
import { levels } from './levels.js';
import { sharp } from './sharp.js';
import { buildSite } from './site.js';
import { unpackGlb } from './unpackGlb.js';
import { buildRig } from './zombieRig.js';
import { rigFiles } from './specialists.js';
import { weatherNoise } from './weatherNoise.js';

const again = createGet({ kept: createKept({ base: self.location.href, fetch: (...a) => fetch(...a) }), seen: (file) => self.postMessage({ seen: file }) });
let tries;      // of the file that a message asks for
/** The bytes of a file; the page hears how much of a large one is here. */
const buffer = (url) => again(url, { tries, told: (got, total) => { if (total > 1e6) self.postMessage({ url, got, total }); } });
const json = async (url) => JSON.parse(new TextDecoder().decode(await buffer(url)));
let site = null;      // what the destruction needs of the site
let destruction = null;
const MAKE = {
  flat: async (url) => flattenGlb(await buffer(url)),
  scene: async (url) => unpackGlb(await buffer(url)),
  rig: async (url) => {
    const { binary, keep } = rigFiles(url);
    const [data, more] = await Promise.all([buffer(url), buffer(binary)]);
    return buildRig(data, more, keep);
  },
  raw: buffer,
  picture: async (url) => {
    const image = await createImageBitmap(new Blob([await buffer(url)]), { colorSpaceConversion: 'none' }), side = image.width;
    const c = new OffscreenCanvas(side, side).getContext('2d', { willReadFrequently: true });
    c.drawImage(image, 0, 0);
    return levels(c.getImageData(0, 0, side, side).data, side).buffer;
  },
  // `url` = trees.glb: the largest levels of its pictures are in trees_top.bin
  sharp: async (url) => sharp(...await Promise.all([buffer(url), buffer(url.replace('.glb', '_top.bin'))])),
  noise: async () => weatherNoise(),
  lamps: async (url) => buildLamps(await json(`${url}/k16_meta.json`), await json(`${url}/kvartal.json`)),
  curtains: async (url) => buildCurtains(await json(`${url}/k16_meta.json`), (name) => buffer(`${url}/curtains/${name}`)),
  plants: async (url) => buildPlants((name) => buffer(`${url}/${name}`)),
  // `url` = chars_<m or f>.glb: the clips of anims_<m or f>.glb and the looks of chars_meta.json belong to it
  body: async (url) => {
    const [data, more, meta] = await Promise.all([buffer(url), buffer(url.replace('chars_', 'anims_')), json(url.replace(/chars_\w\.glb/, 'chars_meta.json'))]);
    return buildBody(data, more, meta, /chars_(\w)\.glb/.exec(url)[1]);
  },
  // `url` = the directory of the models
  site: async (url) => {
    const [k16, kvartal, m, q, roads, town] = await Promise.all([buffer(`${url}/k16.glb`), buffer(`${url}/kvartal.glb`), json(`${url}/k16_meta.json`), json(`${url}/kvartal.json`), buffer(`${url}/site_roads.glb`), buffer(`${url}/town_parts.glb`)]);
    self.postMessage({ here: true });      // the network is free for the files of later
    return buildSite(k16, kvartal, m, q, roads, (bodies, leaves) => { site = [m, q, bodies, leaves]; }, town);
  },
};

const PICTURES = new Set(['flat', 'rig', 'site', 'sharp']);

self.onmessage = async ({ data: { id, url, how, ask, patient, formats } }) => {
  tries = patient ? Infinity : undefined;
  try {
    if (PICTURES.has(how)) await prepare(formats, (file) => again(new URL(file, self.location.href).href));
    if (ask) destruction ??= createDestruction(...site);
    const bytes = ask ? destruction.ask(JSON.parse(ask)) : await MAKE[how](url);
    self.postMessage({ id, bytes }, [bytes]);
  } catch (e) {
    self.postMessage({ id, error: String(e?.message ?? e) });
  }
};
