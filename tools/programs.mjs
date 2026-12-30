#!/usr/bin/env bun
// Writes build/web/programs.bin: the texts of the shaders that the first picture needs (web/src/shaderStore.js). It opens the page in a
// Chromium with ?collect: the page notes the programs and compiles none, so a computer without a graphics card can do it.
// Then it opens the page again as on a card with other limits (card.mjs), and fails when that first picture asks for a program that the file does not have.
//   programs.mjs [--profile <dir of agent_queue.py>]
import { existsSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { fit, pack, unpack } from '../web/src/shaderStore.js';
import { MAC } from './card.mjs';
import { slowMath } from './fastMath.mjs';
import { open, serve } from './page.mjs';
import { mark } from './rare.mjs';

const ROOT = join(dirname(dirname(fileURLToPath(import.meta.url))), 'build/web');
const SMALL = 16384;      // bytes in a block of uniforms with the limits of card.mjs
const { values: o } = parseArgs({ options: { profile: { type: 'string' } } });
const binary = [process.env.CHROME, '/usr/sbin/chromium', '/usr/bin/google-chrome', '/usr/bin/chromium'].find((f) => f && existsSync(f));
if (!binary) throw new Error('no Chromium: set CHROME');
const own = o.profile ? null : mkdtempSync(join(tmpdir(), 'k16-programs-'));
// the texts that reach the driver now: those that the engine cannot wait for
const before = `window.sources = new Set(); { const P = WebGL2RenderingContext.prototype, f = P.shaderSource; P.shaderSource = function (s, text) { sources.add(text); f.call(this, s, text); }; }`;
const server = serve(ROOT), pages = [];
/** The page after its first picture. */
async function look(before) {
  const page = await open(`http://127.0.0.1:${server.port}/?debug&collect&server=ws://127.0.0.1:9`, { profile: o.profile ?? own, binary, before, flags: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--no-sandbox'] });
  pages.push(page);
  await page.until(() => page.log.some(([, text]) => /site: ready/.test(text)), 600000);
  return page;
}
try {
  const page = await look(before);
  // what shows for the first time in a fight and on the pages over the game: small programs that a frame waits for
  const ask = (c) => page.eval(`(kalkune.debug(${JSON.stringify(JSON.stringify(c))}), kalkune.answer)`), gd = (code) => ask({ run: code });
  for (const ev of [{ t: 'hurt', by: 1, dmg: 20 }, { t: 'siege', sec: 'home', kind: 'assault', st: 'prep', wave: 0, waves: 3, left: 0, total: 0, lives: 3, next: 90 }]) await gd(`module("net").event.emit(${JSON.stringify(ev)})`);
  for (const key of ['KeyM', 'KeyM']) { await page.key(key, true); await page.key(key, false); await Bun.sleep(2000); }
  // the grey picture after the own death, the sight of a BTR, a charge on the ground
  await gd('module("hud").grade(0.6, 0.0)');
  await gd('module("hud").get("_sight").set("visible", true)');
  const feet = await gd('player.position'), [x, y, z] = String(JSON.parse(feet).value ?? feet).match(/-?[\d.]+/g).map(Number);
  await gd(`module("weapons").charges.add({"id": 9001, "by": 0, "fuse": 0.0, "p": [${x - 1}, ${y}, ${z - 1}], "n": [0, 1, 0], "yaw": 0.0})`);
  await ask({ place: [x, y, z, Math.PI / 4, -0.6] });
  await Bun.sleep(6000);
  await gd('module("hud").grade(0.0, 0.0)');
  await gd('module("hud").get("_sight").set("visible", false)');
  await gd('module("weapons").charges.remove(9001)');
  await gd('module("menu").open_over_game("settings")');
  await Bun.sleep(3000);
  // the BTR, the other bodies and the far town come after the first picture (game/core/files.gd), and here a frame takes seconds
  const whole = async () => (await gd('world.get_node("/root/Files").is_whole()')).includes('true');
  for (let i = 0; i < 300 && !await whole(); i++) await Bun.sleep(1000);
  if (!await whole()) throw new Error('the files after the first picture did not come in 5 minutes');
  // the far town comes some seconds after the start, and its picture has other programs: once by day and once by night, over the roofs and to each side
  const town = async () => (await gd('module("territory").city != null')).includes('true');
  for (let i = 0; i < 30 && !await town(); i++) await Bun.sleep(1000);
  if (await town()) {
    for (const hour of [13, 23]) {
      await gd(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
      // the last place is near enough to the far town for its own ground and the water of the river in the picture of the game
      for (const [x, y, z] of [[-36, 60, -44], [45, 40, -470]]) for (let i = 0; i < 4; i++) { await ask({ place: [x, y, z, i * Math.PI / 2, -0.1] }); await Bun.sleep(1500); }
    }
  } else console.log('programs.mjs: the far town did not come, so its programs are not in the file');
  const n = await page.eval('kalkune.programs.used.length');
  const programs = mark(JSON.parse(await page.eval('JSON.stringify(kalkune.programs.used)'))), file = Buffer.from(await pack(programs));
  const bad = [...new Set(page.faults)];      // a world with a hole has not all programs
  if (bad.length) throw new Error(`the page has ${bad.length} faults: ${bad.slice(0, 5).map((t) => t.slice(0, 200)).join('; ')}`);
  if (n < 147) throw new Error(`only ${n} programs, about 152 are normal: the page ended before the whole world was in its picture`);
  const [texts, slow] = await page.eval(`((slow) => { const all = [...new Set([...sources, ...kalkune.programs.used.flatMap((p) => p.slice(0, 2))])]; return [all.length, all.filter(slow).map((t) => t.split('\\n').find(slow))]; })(${slowMath})`);
  if (slow.length) throw new Error(`${slow.length} shaders call isnan() or isinf() (tools/fastMath.mjs says why not): ${slow[0]}`);
  await Bun.write(join(ROOT, 'programs.bin'), file);
  await page.quit();
  const has = new Set((await unpack(new Blob([file]).stream())).map(([v, f, writes]) => JSON.stringify([fit(v, SMALL), fit(f, SMALL), writes ?? null]))), other = await look(MAC);
  const asked = await other.eval('kalkune.programs.used.map(([v, f, writes]) => JSON.stringify([v, f, writes ?? null]))'), missing = asked.filter((p) => !has.has(p));
  // the names of its own uniforms and what it is for
  const titleOf = (p) => { const [v, f] = JSON.parse(p); return `[${[...new Set([...`${v}${f}`.matchAll(/^uniform[^;\n]* m_(\w+)/gm)].map((m) => m[1]))].join(' ')}] ${f.split('\n', 40).filter((l) => /^#define [A-Z_0-9]+ *$/.test(l)).map((l) => l.slice(8)).join(' ')}`; };
  if (missing.length) throw new Error(`the first picture of a card with other limits asks for ${missing.length} programs that are not in the file: ${missing.map(titleOf).join('; ')}`);
  console.log(`a card with other limits: ${asked.length} programs, all are in the file`);
  console.log(`programs.bin: ${n} programs, ${programs.filter((p) => p[3]).length} of them rare, ${texts} texts without slow mathematics, ${(file.length / 1024).toFixed(0)} KB`);
} finally {
  for (const page of pages) page.close();
  server.stop(true);
  if (own) rmSync(own, { recursive: true, force: true });
}
