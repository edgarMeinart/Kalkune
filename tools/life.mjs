#!/usr/bin/env bun
// The small life of the map in a window on a private server: the crows that fly up before a player, a shot into a bottle of gas, a radio, a well,
// a swing, the cat, laundry, notes, smoke and televisions. It writes what the server and the page say and takes pictures: LOOK at them.
//   life.mjs --binary <k16-server> [--out build/life] [--only crows,gas …]
import { mkdirSync, openSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open } from './native.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, out: { type: 'string', default: join(ROOT, 'build/life') }, only: { type: 'string' }, sector: { type: 'string', default: 'home' } } });
mkdirSync(o.out, { recursive: true });
const PORT = 9180, log = openSync(join(o.out, 'server.log'), 'w');
const server = Bun.spawn([o.binary], { stdout: log, stderr: log, env: { ...process.env, K16_ADDR: `127.0.0.1:${PORT}`, K16_ORIGINS: 'http://127.0.0.1:5173,app://io.github.edgarmeinart.kalkune', K16_LOG: 'off', K16_DATA_DIR: '', K16_HORDE: '0', K16_COMMANDER_MODEL: 'off', ANTHROPIC_API_KEY: '' } });
const list = JSON.parse(readFileSync(join(ROOT, 'game/life/places.json'))).list;
const game = await open({ window: true, expected: /./, env: { KALKUNE_SERVER: `ws://127.0.0.1:${PORT}/ws` }, args: ['join=Anna'] });
const ask = (code) => game.k16(code);
const shot = async (name) => { await ask(`get_viewport().get_texture().get_image().save_png(${JSON.stringify(join(o.out, `${name}.png`))})`); console.log(name, JSON.stringify(await state())); };
const state = async () => { const s = (await game.debug({})).stats.life; return { on: s.on, shown: s.shown, states: s.states, litter: s.litter, screens: s.screens }; };
const find = (k, n = 0) => list.filter((r) => r.k === k && r.s === o.sector)[n];
const near = async (test, ms = 60000) => { for (const end = Date.now() + ms; Date.now() < end; await Bun.sleep(300)) if (await test().catch(() => false)) return true; return false; };
/** He stands `far` m from the thing at the angle `side` of it and looks at the point `up` over it. */
async function stand(r, far, side, up = 0.5, height) {
  const a = r.yaw + side, x = r.p[0] + Math.sin(a) * far, z = r.p[2] + Math.cos(a) * far;
  const y = height ?? Number(await ask(`module("territory").ground(${x}, ${z})`));
  const eye = y + 1.63, pitch = Math.atan2(r.p[1] + up - eye, far);
  await game.debug({ place: [x, y + 0.05, z, a, pitch] });
  return [x, y, z];
}
const sky = (hour, weather = 'clear') => ask(`module("environment").set_env({"hour": ${hour}, "rate": 0.0, "weather": "${weather}"}, true, false)`);
const SCENES = {
  async crows() {
    for (const n of [0, 1, 2]) {
      const r = find('crows', n);
      await stand(r, 27, 0.7, 0.3);
      await near(async () => (await state()).shown.crows > n);
      await Bun.sleep(2500);
      await shot(`crows-${n}-sit`);
    }
    const r = find('crows', 0), a = await stand(r, 24, 0.7, 0.5);
    await Bun.sleep(1500);
    console.log('before he walks:', JSON.stringify((await state()).states));
    for (let k = 0; k < 16; k++) { await ask(`player.place(Vector3(${a[0] + (r.p[0] - a[0]) * k * 0.05}, ${a[1] + 0.05}, ${a[2] + (r.p[2] - a[2]) * k * 0.05}), player.yaw)`); await Bun.sleep(250); if ((await state()).states[r.i] === 1) { console.log('they fly up at', (24 * (1 - k * 0.05)).toFixed(1), 'm'); break; } }
    await ask('player.set("pitch", 0.45)');
    for (const t of [1, 2, 3]) { await Bun.sleep(600); await shot(`crows-up-${t}`); }
  },
  async animals() {
    for (const k of ['cat', 'dog']) {
      const r = find(k); if (!r) continue;
      await stand(r, 45, Math.PI, 0.2);
      await near(async () => (await state()).shown[k] > 0 && !(await state()).states[r.i], 120000);
      await ask(`module("life").shown[${r.i}].set_process(true)`);
      await stand(r, 3.2, Math.PI - 0.6, 0.2);
      await Bun.sleep(120); await shot(`${k}-sits`);
      for (const t of [1, 2, 3]) { await Bun.sleep(350); await shot(`${k}-runs-${t}`); }
    }
  },
  async gas() {
    const r = find('gas'); await stand(r, 2.2, 0.5, 0.6); await near(async () => (await state()).shown.gas > 0); await Bun.sleep(1500); await shot('gas');
    await stand(r, 11, 0.3, 0.55); await Bun.sleep(1200); await game.debug({ shoot: 1 }); await Bun.sleep(900); await shot('gas-burns');
    await near(async () => (await state()).states[r.i] === 2, 8000); await Bun.sleep(60); await shot('gas-bursts'); await Bun.sleep(5000); await shot('gas-after');
  },
  async radio() {
    const r = find('radio'); await stand(r, 1.1, 0.3, 0.1); await near(async () => (await state()).shown.radio > 0); await Bun.sleep(1200); await shot('radio');
    await game.debug({ send: { t: 'luse', i: r.i } }); await Bun.sleep(700); await shot('radio-on');
  },
  async yard() {
    for (const [k, far, up] of [['well', 3, 1], ['swing', 4, 1.1], ['laundry', 4.6, 1.2]]) {
      const r = find(k); if (!r) { console.log('no', k); continue; }
      await stand(r, far, 0.5, up); await near(async () => (await state()).shown[k] > 0); await Bun.sleep(1500); await shot(k);
      if (k !== 'laundry') { await stand(r, k === 'well' ? 1.5 : 1.9, 0.5, up); await Bun.sleep(300); await game.debug({ send: { t: 'luse', i: r.i } }); await Bun.sleep(1100); await shot(`${k}-used`); } else { await Bun.sleep(500); await shot('laundry-2'); }
    }
  },
  async notes() {
    for (const n of [0, 2]) { const r = find('note', n); await stand(r, 0.8, 0.5, 0, r.p[1] - 0.75); await near(async () => (await state()).shown.note > 0); await Bun.sleep(1500); await shot(`note-${n}`); await ask(`module("life").page.show_note(module("life").places[${r.i}])`); await Bun.sleep(400); await shot(`note-${n}-read`); }
  },
  async smoke() { await sky(17.2); const r = find('smoke'); if (!r) return; await stand(r, 30, 0.4, 1); await near(async () => (await state()).shown.smoke > 0); await Bun.sleep(9000); await shot('smoke'); },
  /** The pictures of the old photographs (game/life/art): then `magick x.png -resize 900x600^ -gravity center -extent 900x600 -colorspace Gray …`. */
  async photos() {
    for (const [name, x, z, yaw, pitch, up] of [['yard', 32, -44, 3.3, 0.16, 0], ['manor', -160, -232, 0.82, 0.06, 0.5], ['brick', 5, -430, -0.7, 0.08, 1], ['mill', 772, -760, -0.75, 0.0, 1], ['lake', 1740, 62, -1.1, -0.06, 1]]) {
      await sky(13, 'cloudy');
      await game.debug({ place: [x, 60, z, yaw, pitch] }); await Bun.sleep(1500);
      await near(async () => (await ask('module("territory").settled()')) === 'true', 90000); await Bun.sleep(6000);
      const y = Number(await ask(`module("territory").ground(${x}, ${z})`)); await game.debug({ place: [x, y + up, z, yaw, pitch] }); await Bun.sleep(900); await shot(`photo-${name}`);
    }
  },
  async night() { await sky(20.4); const r = find('swing') ?? find('well'); await stand(r, 14, 2, 3); await Bun.sleep(5000); for (const t of [1, 2, 3]) { await shot(`night-${t}`); await Bun.sleep(700); } },
};
try {
  await near(() => ask('1').then(() => true), 600000);
  if (!await near(async () => (await ask('module("net").mode')) === 'play' && (await state()).on, 120000)) throw new Error(`not in the game: ${await ask('module("net").mode')} ${game.log.slice(-30).map((l) => l[1]).join('\n')}`);
  await ask('module("hud")._layer.set_visible(false)').catch(() => 0);
  await ask('module("weapons").hands.set("shown", false)').catch(() => 0);
  await sky(13.5, 'cloudy');
  console.log('start', JSON.stringify(await state()));
  for (const [name, run] of Object.entries(SCENES)) if (!o.only || o.only.split(',').includes(name)) await run().catch((e) => { console.log(name, 'FAILED', e.message); process.exitCode = 1; });
} finally {
  const bad = game.faults.filter((f) => !/^\s*(at|GDScript)/.test(f));
  console.log(`${bad.length} faults`); for (const f of [...new Set(bad)].slice(0, 12)) console.log(f.slice(0, 300));
  await game.close(); server.kill();
}
