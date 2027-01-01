#!/usr/bin/env bun
// The models and data of the game: not in git, but in a GitHub release (AGENTS.md section 2, no. 3).
//   models.mjs snapshot <web/public of kalkune-16>   copies its files to models/ and writes models.lock.json
//   models.mjs take <web/public of kalkune-16> <file>...   takes only these files (the town) and leaves all others as they are
//   models.mjs push                                  uploads what the release does not have
//   models.mjs pull                                  downloads what is missing and checks each hash
//   models.mjs native                                build/{flat,scene,site,body,rig,raw,tile} for the editor and the tests
//   models.mjs fresh                                 ends with 1 when the code or the models are not those that made build/ (check.sh)
// A published file never changes: its name in the release has its hash. The small files are one archive.
import { $ } from 'bun';
import { createHash } from 'node:crypto';
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, realpathSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { buildBody } from '../web/src/body.js';
import { flattenGlb } from '../web/src/flattenGlb.js';
import { buildCurtains } from '../web/src/curtains.js';
import { buildLamps } from '../web/src/lamps.js';
import { buildPlants } from '../web/src/plants.js';
import { buildSite } from '../web/src/site.js';
import { unpackGlb } from '../web/src/unpackGlb.js';
import { buildRig } from '../web/src/zombieRig.js';
import { rigFiles } from '../web/src/specialists.js';
import { smallModels } from './textures.mjs';
import { SET, write } from './tiles.mjs';
import { weatherNoise } from '../web/src/weatherNoise.js';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const DIR = join(ROOT, 'models'), LOCK = join(ROOT, 'models.lock.json'), REPO = 'edgarMeinart/Kalkune';
const STREAMED = ['detail', 'water', 'town'];                        // the host serves them
const SKELETON = /^(chars|anims)_|^job_outfits/, OWN = /\.glb$|^clips_\w+\.bin$/;      // OWN: a file of the release, not of the archive
const digest = (path) => createHash('sha256').update(readFileSync(path)).digest('hex');
const lock = () => JSON.parse(readFileSync(LOCK, 'utf8'));
const remote = (name, sha) => name.replace(/(\.tar\.gz|\.glb|\.bin)$/, `.${sha.slice(0, 16)}$1`);

async function snapshot(from) {
  rmSync(DIR, { recursive: true, force: true });
  mkdirSync(DIR, { recursive: true });
  for (const n of readdirSync(from)) if (!STREAMED.includes(n) && !n.startsWith('.')) cpSync(join(from, n), join(DIR, n), { recursive: true });
  await writeLock();
}

/** The port changes some models itself: a release of tiles must not bring their old state back. */
async function take(from, names) {
  if (existsSync(DIR) && realpathSync(DIR) !== DIR) throw new Error('models/ is a link to the models of another worktree: copy them first');
  await pull();
  // the small files are exactly those of the archive: one that a test left here must not go into the release
  for (const n of readdirSync(DIR)) if (!lock().files[n]) rmSync(join(DIR, n), { recursive: true });
  await $`tar -C ${DIR} -xzf ${join(DIR, 'data.tar.gz')}`;
  for (const n of names) cpSync(join(from, n), join(DIR, n));
  await writeLock();
}

/** The small files as one archive, and the hash of each file. */
async function writeLock() {
  const all = readdirSync(DIR).filter((n) => n !== 'data.tar.gz').sort(), own = all.filter((n) => OWN.test(n));
  await $`tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C ${DIR} -cf - ${all.filter((n) => !OWN.test(n))} | gzip -n > ${join(DIR, 'data.tar.gz')}`;
  const files = {};
  for (const n of [...own, 'data.tar.gz'].sort()) files[n] = { sha256: digest(join(DIR, n)), size: statSync(join(DIR, n)).size };
  writeFileSync(LOCK, `${JSON.stringify({ release: 'models', files }, null, 1)}\n`);
}

async function push() {
  const { release, files } = lock();
  if ((await $`gh release view ${release} -R ${REPO}`.quiet().nothrow()).exitCode) {
    await $`gh release create ${release} -R ${REPO} --title Models --notes ${'The models of models.lock.json. Each name has the hash of its content; a file never changes.'}`;
  }
  const have = new Set((await $`gh release view ${release} -R ${REPO} --json assets --jq '.assets[].name'`.text()).split('\n'));
  const out = join(ROOT, 'build/upload');
  mkdirSync(out, { recursive: true });
  for (const [n, { sha256 }] of Object.entries(files)) {
    const name = remote(n, sha256);
    if (have.has(name)) continue;
    cpSync(join(DIR, n), join(out, name));
    await $`gh release upload ${release} ${join(out, name)} -R ${REPO}`;
    rmSync(join(out, name));
  }
}

async function pull() {
  const { release, files } = lock();
  mkdirSync(DIR, { recursive: true });
  for (const [n, { sha256 }] of Object.entries(files)) {
    const path = join(DIR, n);
    if (existsSync(path) && digest(path) === sha256) continue;
    await $`gh release download ${release} -R ${REPO} -p ${remote(n, sha256)} -O ${path} --clobber`;
    if (digest(path) !== sha256) throw new Error(`${n}: the hash is wrong`);
    if (n === 'data.tar.gz') await $`tar -C ${DIR} -xzf ${path}`;
  }
}

// All code that makes the files of build/, without its comments, and what it reads: one hash.
const STAMP = join(ROOT, 'build/native.sha'), MADE = ['flat', 'scene', 'rig', 'tile'];
async function stamp() {
  const { outputs } = await Bun.build({ entrypoints: [join(ROOT, 'tools/models.mjs')], target: 'bun', minify: { whitespace: true } });
  const hash = createHash('sha256').update(await outputs[0].text()).update(readFileSync(LOCK));
  for (const n of readdirSync(join(ROOT, 'web/vendor/basis')).sort()) hash.update(readFileSync(join(ROOT, 'web/vendor/basis', n)));
  return hash.digest('hex');
}
const isFresh = async () => existsSync(STAMP) && readFileSync(STAMP, 'utf8') === await stamp();

async function fresh() {
  if (await isFresh()) return;
  console.error('build/ is older than the code or the models that make it (build/tile, build/flat, …): the tests would fail for no reason. Run tools/models.mjs native');
  process.exit(1);
}

async function native() {
  // the tests keep more tiles in build/tile than `write` makes here: old ones must go
  if (!await isFresh()) for (const n of MADE) rmSync(join(ROOT, 'build', n), { recursive: true, force: true });
  rmSync(STAMP, { force: true });
  console.log(smallModels());
  const from = (n) => join(n.endsWith('.glb') ? join(ROOT, 'build/models') : DIR, n);      // the models as in the web build
  const make = { flat: flattenGlb, scene: unpackGlb, rig: buildRig };
  for (const n of Object.keys(lock().files).filter((f) => f.endsWith('.glb'))) {
    const how = /^zombies_(?!gore)/.test(n) ? 'rig' : SKELETON.test(n) ? 'scene' : 'flat', to = join(ROOT, 'build', how, n), { binary, keep } = how === 'rig' ? rigFiles(n) : {};
    const all = binary ? [from(n), from(binary)] : [from(n)];
    if (existsSync(to) && statSync(to).mtimeMs > Math.max(...all.map((f) => statSync(f).mtimeMs))) continue;
    await Bun.write(to, await make[how](...await Promise.all(all.map((f) => Bun.file(f).arrayBuffer())), keep));
    // game/tests/test_textures.gd compares its images after GLTFDocument
    if (n === 'zombies_glutton.glb') await Bun.write(join(ROOT, 'build/scene', n), await unpackGlb(await Bun.file(join(DIR, n)).arrayBuffer()));
  }
  const file = (n) => Bun.file(from(n));
  await Bun.write(join(ROOT, 'build/site/models'), await buildSite(await file('k16.glb').arrayBuffer(), await file('kvartal.glb').arrayBuffer(), await file('k16_meta.json').json(), await file('kvartal.json').json(), await file('site_roads.glb').arrayBuffer(), null, await file('town_parts.glb').arrayBuffer()));
  const meta = await file('k16_meta.json').json();
  await Bun.write(join(ROOT, 'build/noise/models'), weatherNoise());
  await Bun.write(join(ROOT, 'build/lamps/models'), buildLamps(meta, await file('kvartal.json').json()));
  await Bun.write(join(ROOT, 'build/curtains/models'), await buildCurtains(meta, (n) => file(`curtains/${n}`).arrayBuffer()));
  await Bun.write(join(ROOT, 'build/plants/models'), await buildPlants((n) => file(n).arrayBuffer()));
  await write(SET);      // some tiles of the territory, from the host
  for (const b of ['m', 'f']) await Bun.write(join(ROOT, `build/body/chars_${b}.glb`), await buildBody(await file(`chars_${b}.glb`).arrayBuffer(), await file(`anims_${b}.glb`).arrayBuffer(), await file('chars_meta.json').json(), b));
  cpSync(realpathSync(DIR), join(ROOT, 'build/raw'), { recursive: true, force: true, filter: (p) => !/\.(glb|tar\.gz)$|\/clips_\w+\.bin$/.test(p) });
  cpSync(join(ROOT, 'data/sfx'), join(ROOT, 'build/raw/sfx'), { recursive: true });      // those that a script of ours makes
  writeFileSync(STAMP, await stamp());
}

const [op, arg, ...names] = process.argv.slice(2);
await { snapshot: () => snapshot(arg), take: () => take(arg, names), push, pull, native, fresh }[op]();
