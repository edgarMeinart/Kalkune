#!/usr/bin/env bun
// The quiet mode (#311) in the web build, with real keys against a private server of kalkune-16-server: a low player sees the eye fill, throws a
// bottle, the resident goes there, and he kills it in silence. LOOK at the pictures.
//   quiet_play.mjs --server <dir of kalkune-16-server> [--binary <k16-server>] --profile <dir> [--tiles <dir of the streamed files>] [--root build/web] [--out build/quiet]
//   quiet_play.mjs --native --server <dir> [--binary <k16-server>]      without a browser and without pictures: the game as the app, headless
// The tool puts the player at his places and turns his view; the keys are real.
import { execSync, spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, openSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open as openNative } from './native.mjs';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, binary: { type: 'string' }, profile: { type: 'string' }, native: { type: 'boolean' }, tiles: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/quiet') }, hour: { type: 'string', default: '13' } } });
const PORT = 5231, GAME = 8831, [WANDER, , , LISTEN, LOOK, HUNT, SEARCH] = [0, 1, 2, 3, 4, 5, 6];
rmSync(o.out, { recursive: true, force: true });
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-quiet-')), log = openSync(join(o.out, 'server.log'), 'w'), t0 = performance.now();
const say = (...a) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s `, ...a);
let bad = 0, pictures = 0;
const check = (ok, what) => { say(ok ? 'ok   ' : 'WRONG', what); if (!ok) bad++; };
const srv = spawn(resolve(o.binary ?? join(o.server, 'target/release/k16-server')), [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT},http://127.0.0.1:5173`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_DATA_DIR: data }, stdio: ['ignore', log, log] });
await Bun.sleep(700);
const web = o.native ? { stop() {} } : serve(o.root, { port: PORT, tiles: o.tiles });
const page = o.native ? await openNative({ env: { KALKUNE_SERVER: `ws://127.0.0.1:${GAME}/ws` }, expected: /audio: .*no file/ }) : await open(`http://127.0.0.1:${PORT}/?debug&server=ws://127.0.0.1:${GAME}/ws${o.tiles ? `&tiles=http://127.0.0.1:${PORT}/town` : ''}`, { profile: o.profile, size: [1600, 900], network: true });
const sent = [];
page.onSend = (text) => { sent.push(text); if (sent.length > 12) sent.shift(); };      // the last words before a fault
const ask = (code) => (o.native ? page.k16(code) : page.eval(`k16(${JSON.stringify(code)})`));
const state = async () => { const s = o.native ? await page.debug() : await page.eval(`(kalkune.debug('{}'), kalkune.answer)`); return typeof s === 'string' ? JSON.parse(s) : s; };
if (o.native) {      // the keys of the engine, as a keyboard gives them
  const event = 'world.get_meta("key")';
  page.key = async (code, down) => {
    await ask('world.set_meta("key", Engine.get_singleton("ClassDB").instantiate("InputEventKey"))');
    await ask(`[${event}.set("physical_keycode", ${code === 'Tab' ? 4194306 : code.charCodeAt(3)}), ${event}.set("pressed", ${down}), Engine.get_singleton("Input").parse_input_event(${event})]`);
  };
}
const quiet = async () => (await state()).stats.quiet;
/** A picture takes up to 3 s on a computer with other work: the time of the page nearly stands still for it. */
const snap = async (name) => { if (o.native) return ''; await ask('Engine.set("time_scale", 0.02)'); const file = await page.shot(join(o.out, `${String(++pictures).padStart(2, '0')}-${name}.png`)); await ask('Engine.set("time_scale", 1.0)'); return file; };
const press = async (code, ms = 80) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); await Bun.sleep(120); };
const turn = (from, to, up = 1.0) => { const [dx, dy, dz] = [to[0] - from[0], to[1] + up - from[1] - 0.95, to[2] - from[2]]; return ask(`[player.set("yaw", ${Math.atan2(-dx, -dz)}), player.set("pitch", ${Math.atan2(dy, Math.hypot(dx, dz))})]`); };
async function stand(x, z, y0) {
  if ((await ask(`module("territory").ready_at(${x}, ${z})`)) !== 'true') await ask(`player.place(Vector3(${x}, 45, ${z}), player.yaw)`);      // its tile loads round him
  await page.until(async () => (await ask(`module("territory").ready_at(${x}, ${z})`)) === 'true', 60000);
  const y = Number(await ask(`module("territory").ground(${x}, ${z})`));
  await ask(`player.place(Vector3(${x}, ${Number.isFinite(y) ? y + 0.05 : y0}, ${z}), player.yaw)`);
  await page.until(async () => (await state()).crouched, 9000);      // the key of the crouch is down all the time
  return y;
}
const one = async (id) => (await quiet()).near.find((r) => r[0] === id);
const bottle = async () => (await ask('module("weapons").nade_icon(module("weapons")._nade)')) === 'bottle';
const clear = async (a, b) => (await ask(`world.ray(Vector3(${a}), Vector3(${b}), 1).is_empty()`)) === 'true';

try {
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 400000);
  await ask('module("net").play("Anna", 0, {})');
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 90000);
  await ask('module("weapons").set("always_active", true)');
  await ask('module("menu").resume()').catch(() => {});
  await press('KeyK');      // no cards of the guide over the picture
  await ask(`module("environment").choose({"hour": ${o.hour}, "weather": "clear"})`);
  say('he is in the game; quiet rules:', await ask('module("quiet").rule'), 'bottles', await ask('module("weapons").bottles'));

  await page.key('KeyC', true);
  await page.until(async () => Number(await ask('module("zombies").horde._rigs.size()')) >= 18, 120000).catch(() => say('not all bodies are here'));

  // a resident that walks alone in the held sector, on open ground (the ways of the server)
  const list = JSON.parse(await Bun.file(join(ROOT, 'data/sectors.json')).text()).sectors, point = list.find((s) => s.id === 'darza').sp.p;
  const ways = JSON.parse(await Bun.file(join(o.server, 'data/horde.json')).text()).ways, many = new Map();
  for (const w of ways) many.set(w[6], (many.get(w[6]) ?? 0) + 1);
  const sector = (x, z) => list.reduce((m, q) => (Math.hypot(q.seed[0] - x, q.seed[1] - z) < Math.hypot(m.seed[0] - x, m.seed[1] - z) ? q : m)).id;
  const lone = ways.filter((w) => many.get(w[6]) === 1 && Math.hypot(w[3] - w[0], w[4] - w[1]) > 100 && sector(w[0] / 10, w[1] / 10) === 'darza' && Math.hypot(w[0] / 10 - point[0], w[1] / 10 - point[2]) > 90);
  let z = null, front = null;
  for (const w of lone) {
    const [x, k] = [w[0] / 10, w[1] / 10], a = Math.atan2(k - point[2], x - point[0]);
    await stand(x + 42 * Math.cos(a), k + 42 * Math.sin(a), 0);
    await ask(`player.set("yaw", ${Math.atan2(-Math.cos(a), -Math.sin(a))})`);      // he looks away: nobody appears before his eyes
    await Bun.sleep(5000);
    const s = (await state()).stats.quiet;
    const r = s.near.find((q) => q[1] === WANDER && !q[7] && [0, 1, 4, 5].includes(q[6]) && Math.hypot(q[4][0] - x, q[4][2] - k) < 32);
    say(`way ${w[6]}: on ${s.on}, ${JSON.stringify(s.near.map((q) => q.slice(0, 4)))}`);
    if (!r || !s.on) continue;
    const f = [-Math.sin(r[5]), -Math.cos(r[5])], at = (d) => [r[4][0] + f[0] * d, r[4][1] + 0.9, r[4][2] + f[1] * d], eye = [r[4][0], r[4][1] + 1.3, r[4][2]];
    if (!(await clear(eye, at(13))) || !(await clear(eye, at(-9)))) { say('something is in the way'); continue; }
    z = r; front = f;
    break;
  }
  check(!!z, `a resident that walks: ${JSON.stringify(z)}`);
  const id = z[0];

  // 1. the eye: he comes before it on his knees
  const [x, y, k] = (await one(id))[4];
  await stand(x + front[0] * 15, k + front[1] * 15, y);
  let eye = 0, s = null;
  await page.key('KeyW', true);
  for (let i = 0, end = Date.now() + 20000; Date.now() < end && eye < 0.35; i++) { const r = await one(id); if (!r) break; if (i % 4 === 0) await turn((await state()).at, r[4]); s = await quiet(); eye = s.eye; }
  await page.key('KeyW', false);
  await snap('eye-half');
  check(s.on && eye >= 0.3 && eye < 1, `low and not hunted, the eye is at ${eye} for resident ${s.of}`);
  // … and behind its back before it is sure
  let r = await one(id);
  await stand(r[4][0] + Math.sin(r[5]) * 15, r[4][2] + Math.cos(r[5]) * 15, y);
  await Bun.sleep(1800);
  s = await quiet();
  r = await one(id);
  check(s.eye < 0.1 && r[1] !== HUNT, `the eye is shut again (${s.eye}), it does not hunt (act ${r[1]})`);
  await turn((await state()).at, r[4]);
  await Bun.sleep(300);
  await snap('behind-heads');

  // 2. the bottle: H until it is in the hand, G and the ring, then it flies
  for (let i = 0; i < 5 && !(await bottle()); i++) await press('KeyH');
  check(await bottle(), 'the bottle is in the cycle of the grenades');
  let act = -1;
  for (let n = 0; n < 2 && act < LISTEN; n++) {
    const aim = async () => { r = await one(id); await turn((await state()).at, [r[4][0] + Math.cos(r[5]) * 2.5, r[4][1], r[4][2] - Math.sin(r[5]) * 2.5], 4.5); };      // beside it
    r = await one(id);
    await stand(r[4][0] + Math.sin(r[5]) * 10.5, r[4][2] + Math.cos(r[5]) * 10.5, r[4][1]);
    await aim();
    await page.key('KeyG', true);
    await Bun.sleep(1000);
    if (n === 0) { say('the ring:', await ask('module("weapons").bottle_end()')); await snap('bottle-ring'); }
    await aim();
    await Bun.sleep(80);
    await page.key('KeyG', false);
    for (let i = 0; i < 40 && act < LISTEN; i++) { await Bun.sleep(100); r = await one(id); act = r ? r[1] : -1; }
  }
  await snap('it-listens');
  check([LISTEN, LOOK].includes(act), `it heard the bottle: act ${act}; bottles left ${await ask('module("weapons").bottles')}`);
  await stand(r[4][0] + Math.sin(r[5]) * 19, r[4][2] + Math.cos(r[5]) * 19, r[4][1]);      // he goes back: there it turns round
  for (let i = 0; i < 200 && act !== SEARCH; i++) { await Bun.sleep(150); r = await one(id); if (!r) break; act = r[1]; }
  check(act === SEARCH, `it goes there and looks round: act ${act}`);

  // 3. behind it, the use key
  for (let n = 0; n < 6; n++) {
    await ask('Engine.set("time_scale", 0.05)');      // it goes on while the tool finds its back
    r = await one(id);
    if (!r || r[1] === HUNT) break;
    await stand(r[4][0] + Math.sin(r[5]) * 1.4, r[4][2] + Math.cos(r[5]) * 1.4, r[4][1]);
    await turn((await state()).at, r[4], 1.1);
    await Bun.sleep(300);
    if (n === 0) await snap('shovel-hint');
    await ask('Engine.set("time_scale", 1.0)');
    await page.key('KeyF', true);
    await Bun.sleep(380);
    await snap('shovel-up');
    await Bun.sleep(260);
    await snap('shovel-cut');
    await page.key('KeyF', false);
    await Bun.sleep(500);
    if (!(await one(id))) break;
    say('again:', JSON.stringify(await one(id)));
  }
  await snap('dead');
  s = await quiet();
  check(!(await one(id)), `resident ${id} is dead`);
  check(s.on && !s.near.some((q) => q[1] === HUNT), `nobody hunts: ${JSON.stringify(s.near.map((q) => q.slice(0, 4)))}`);

  // 4. the tag
  await ask('player.set("pitch", -0.12)');
  await Bun.sleep(200);
  await press('Tab');
  await Bun.sleep(500);
  check((await ask('module("quiet").tags.size()')) === '1', 'the tag is there for all');
  await snap('tag');
} catch (e) { bad++; console.error(e); await snap('fault').catch(() => {}); } finally {
  for (const [i, [, t]] of page.log.entries()) if (/^(SCRIPT )?ERROR/.test(t)) { console.log(page.log.slice(i, i + 4).map((l) => l[1]).join('\n')); break; }
  if (bad) console.log('the last words of the page:\n' + sent.join('\n') + '\n' + execSync(`grep -rhE 'LEAVE|LEFT|BAD|CLOSE|ENTER' ${data}/logs 2>/dev/null | tail -5; true`));
  page.close(); web.stop(true); srv.kill(); rmSync(data, { recursive: true, force: true });
}
say(bad ? `${bad} WRONG` : 'all right', 'faults', page.faults.length);
process.exit(bad ? 1 : 0);
