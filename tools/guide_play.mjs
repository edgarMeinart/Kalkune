#!/usr/bin/env bun
// The guide for a new player (#225) with real keys against a private server of kalkune-16-server: the pictures of the first visit, cards that
// come at their moment and go by doing the thing, the key that switches them off, a reload. It takes pictures: LOOK at them.
//   guide_play.mjs --binary <k16-server> --profile <dir of agent_queue.py> [--lang lv] [--size 1280x720] [--out build/guide]
//   guide_play.mjs … --more        the other cards: turret, charge, dealer, BTR, firing port, strongpoint, flare, grenade
//   guide_play.mjs … --look        only pictures: the steps of the first evening, a card and the page "Guide" in 3 languages and 3 sizes
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, openSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, profile: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/guide') },
  lang: { type: 'string', default: 'en' }, size: { type: 'string', default: '1600x900' }, look: { type: 'boolean' }, more: { type: 'boolean' } } });
const PORT = 5198, GAME = 8798, WS = `ws://127.0.0.1:${GAME}/ws`, SIZE = o.size.split('x').map(Number);
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-guide-')), log = openSync(join(o.out, 'server.log'), 'w'), from = Date.now();
let srv, page, bad = 0, n = 0, learned = 0;
const say = (...a) => console.log(((Date.now() - from) / 1000).toFixed(0).padStart(4), ...a);
const fail = (words) => { bad++; say('FAULT', words); };
const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
const json = async (code) => JSON.parse(await ask(code));
const snap = (name) => page.shot(join(o.out, `${String(++n).padStart(2, '0')}-${name}.png`));
const press = async (code, ms = 80) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); await Bun.sleep(80); };
const STEPS = 'module("people").first_steps';
const line = () => ask(`${STEPS}.line`);
const known = (id) => page.eval(`JSON.parse(localStorage.getItem('k16.hints') || '{}')[${JSON.stringify(id)}] === true`);
async function stand(x, z, yaw = 0) {
  const ground = async () => Number(await ask(`module("territory").ground(${x}, ${z})`));
  if (!Number.isFinite(await ground())) {      // the land there loads round the player
    await ask(`player.place(Vector3(${x}, 30.0, ${z}), ${yaw})`);
    await page.until(async () => Number.isFinite(await ground()), 40000);
  }
  const y = await ground();
  await ask(`player.place(Vector3(${x}, ${y + 0.05}, ${z}), ${yaw})`);
  await ask('player.set("pitch", -0.35)');
  await Bun.sleep(600);
}
/** Goes to a place where a wall and a turret can stand. */
async function free() {
  for (const [x, z] of [[260, 330], [180, 60], [150, -60], [-60, 60], [120, 90], [-40, -60], [60, 60], [200, -120], [-90, 20]]) for (const yaw of [0, Math.PI / 2, Math.PI, -Math.PI / 2]) {
    await stand(x, z, yaw);
    if ((await ask(`${STEPS}.watch._free_land()`)) === 'true') { say('free land at', x, z); return; }
  }
  fail('no free land');
}
async function enter(name) {
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await ask(`module("net").play("${name}", 2, {})`);
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 90000);
  await ask('module("weapons").set("always_active", true)');      // no pointer lock without a window
  await ask('module("menu").resume()').catch(() => {});
}
/** Waits for card `id`, takes a picture, does the thing, and looks that the card goes and is stored. */
async function card(id, act, ms = 60000) {
  const began = Date.now();
  try { await page.until(async () => (await line()) === id, ms); } catch { fail(`no card ${id}: ${await line()}, quiet ${await ask(`${STEPS}._quiet`)}, wanted ${await ask(`${STEPS}.watch.wants("${id}", ${STEPS}._far())`)}, zombie at ${await ask(`${STEPS}._far()`)} m, health ${await ask('module("weapons").hp')}`); return; }
  await Bun.sleep(700);
  say(`card ${id} after ${((Date.now() - began) / 1000).toFixed(1)} s:`, await ask('module("hud")._guide.get_global_rect()'));
  await snap(id);
  await act();
  try { await page.until(async () => (await line()) !== id, 8000); } catch { fail(`${id} does not go`); return; }
  await Bun.sleep(200);
  if (await known(id)) { learned++; say(`  ${id} is learned`); } else fail(`${id} went, but it is not learned`);
}

async function up() {
  const env = { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_FRONT: '1', K16_TURRETS: 'mg', K16_DATA_DIR: data };
  srv = spawn(o.binary, [], { env, stdio: ['ignore', log, log] });
  await Bun.sleep(1200);
  return `http://127.0.0.1:${PORT}/?debug&server=${WS}`;
}

const EVENING = `${STEPS}.evening`;
/** Goes on when step `id` of the first evening shows, does it, and looks that it is done. */
async function step(id, act, ms = 60000) {
  try { await page.until(async () => (await line()) === id, ms); } catch { fail(`no step ${id}: ${await line()}`); return; }
  await Bun.sleep(500);
  await snap(`evening-${id}`);
  await act();
  try { await page.until(async () => (await ask(`${EVENING}.done("${id}")`)) === 'true', ms); say(`step ${id} is done`); } catch { fail(`step ${id} is not done`); }
}
/** The first evening (#262) with real keys; the test turns only the view. */
async function evening() {
  await step('position', async () => { await page.key('KeyW', true); await Bun.sleep(3000); await page.key('KeyW', false); });
  await step('crouch', () => press('KeyC', 1500));
  const button = (type, name) => page.send('Input.dispatchMouseEvent', { type, x: SIZE[0] / 2, y: SIZE[1] / 2, button: name, clickCount: 1 });
  const turn = async () => {
    const [x, y, z] = await json(`[${EVENING}.approach().x, ${EVENING}.approach().y, ${EVENING}.approach().z]`), e = await json('[player.camera.global_position.x, player.camera.global_position.y, player.camera.global_position.z]');
    await ask(`player.set("yaw", ${Math.atan2(-(x - e[0]), -(z - e[2]))})`);
    await ask(`player.set("pitch", ${Math.atan2(y - e[1], Math.hypot(x - e[0], z - e[2]))})`);
  };
  await step('sights', async () => { await turn(); await button('mousePressed', 'right'); await Bun.sleep(2500); await button('mouseReleased', 'right'); });
  await step('defend', async () => {
    for (let i = 0; i < 150 && (await ask(`${EVENING}.done("defend")`)) !== 'true' && (await line()) === 'defend'; i++) { await turn(); if ((await ask(`${EVENING}.target != null`)) === 'true') await page.click(); await Bun.sleep(250); }
  }, 90000);
  await step('load', () => press('KeyR'));
  await step('unfold', () => press('KeyM'), 90000);
  await step('pin', async () => {
    const at = await json(`[module("map").world_map.goal_px().x, module("map").world_map.goal_px().y]`), size = await json('[module("map").world_map.size.x, module("map").world_map.size.y]');
    await ask(`module("map").world_map.move(Vector2(${at[0] - size[0] / 2}, ${at[1] - size[1] / 2}))`);
    await Bun.sleep(300);
    await page.click();
  });
  await press('KeyM');
  await step('depart', async () => { const way = await json('[module("map").world_map.way.x, module("map").world_map.way.z]'), e = await json('[player.position.x, player.position.z]'); await ask(`player.set("yaw", ${Math.atan2(-(way[0] - e[0]), -(way[1] - e[1]))})`); await page.key('KeyW', true); await Bun.sleep(9000); await page.key('KeyW', false); });
  await snap('evening-goal');
}

async function play() {
  const url = await up();
  page = await open(url, { profile: o.profile, size: SIZE, before: `if (!sessionStorage.k16new) { sessionStorage.k16new = 1; localStorage.clear(); localStorage.setItem('k16.lang', '${o.lang}'); }` });
  await enter('Newcomer');
  await evening();
  await ask('module("net").send({"t": "env", "hour": 23.5})');
  await card('lamp', () => press('KeyN'));
  // free land south of the houses, far from the first zombies
  await free();
  await card('build', async () => {
    await press('KeyY'); await Bun.sleep(600); await snap('build-wheel');
    await press('Digit1'); await Bun.sleep(900); await snap('build-place');
    await page.click(); await Bun.sleep(900);
    await page.key('KeyW', true); await Bun.sleep(500); await page.key('KeyW', false); await Bun.sleep(400);
    await page.key('KeyF', true); await Bun.sleep(3500); await snap('build-fill'); await page.key('KeyF', false);
    await press('KeyY');
  });
  // the people of the strongpoint at Home
  await stand(14, -20, Math.PI);
  await card('squad', () => press('KeyU'));
  // a car
  const car = (await json('module("vehicles").map_marks()')).find((v) => v.kind === 'car');
  if (car) {
    const { x, z } = car;
    await stand(x + 1.9, z, Math.PI / 2);
    await card('car', async () => { await press('KeyF'); await Bun.sleep(500); await press('Digit1'); await Bun.sleep(1500); });
    await press('KeyF'); await Bun.sleep(900);
  } else fail('no car');
  await card('kit', async () => { await press('KeyI'); await Bun.sleep(900); await press('KeyI'); }, 170000);
  await card('map', async () => { await press('KeyM'); await Bun.sleep(900); await press('KeyM'); }, 170000);
  say(`learned by doing: ${learned}`);
  if (learned < 6) fail('fewer than 6 cards');
  // the switch
  await ask(`${STEPS}.known.erase("lamp")`);
  await ask('module("weapons").set("_torch", false)');
  await page.until(async () => (await line()) !== '', 60000).catch(() => fail('no card for the switch'));
  say('a card:', await line());
  await press('KeyK');
  await Bun.sleep(500);
  await snap('off');
  if ((await line()) !== '' || (await ask('module("menu").open_page')) !== '') fail('the key does not switch the cards off');
  page.log.length = 0;
  await page.send('Page.reload');
  await Bun.sleep(1500);
  await enter('Newcomer');
  const off = await page.eval("JSON.parse(localStorage.getItem('k16.opts')).hints");
  for (let i = 0; i < 30; i++) { if ((await line()) !== '') { fail(`after a reload: ${await line()}`); break; } await Bun.sleep(1000); }
  say('after a reload the option is', off, 'and no card came in 30 s');
  if (off !== false) fail('the option is not stored');
}

/** Who knows the first things already. Walls and squads are known too, so that they do not come between. */
async function more() {
  const url = await up(), had = { first: true, goal: true, walk: true, shoot: true, head: true, reload: true, lamp: true, map: true, kit: true, car: true, build: true, squad: true };
  page = await open(url, { profile: o.profile, size: SIZE, before: `localStorage.clear(); localStorage.setItem('k16.lang', '${o.lang}'); localStorage.setItem('k16.hints', ${JSON.stringify(JSON.stringify(had))});` });
  await enter('Builder');
  await free();
  say('turrets', await ask('module("turrets").on'), 'stock', await ask('module("turrets").stock'), 'the place:', await ask('module("people").first_steps.watch._free_land()'), 'money', await ask('module("weapons").money'));
  await card('turret', async () => { await press('KeyY'); await Bun.sleep(600); await press('Digit7'); await Bun.sleep(900); await page.click(); await Bun.sleep(1500); });
  await press('Digit5');
  await card('c4', async () => {
    await ask('player.set("pitch", -1.2)'); await Bun.sleep(400); await page.click(); await Bun.sleep(1500);
    say('charges', await ask('module("weapons").charges.radio()'));
    await press('KeyS', 1500); await press('KeyX'); say('after X', await ask('module("weapons").charges.radio()'), await ask('player.active'));
  });
  await press('Digit1');
  const shop = JSON.parse(await Bun.file(join(ROOT, 'game/people/shops.json')).text())[1];
  await stand(shop.x - 2.6 * Math.sin(shop.yaw), shop.z - 2.6 * Math.cos(shop.yaw), shop.yaw + Math.PI);
  await card('buy', async () => { await press('KeyF'); await Bun.sleep(900); await press('Escape'); });
  const btr = (await json('module("vehicles").map_marks()')).find((v) => v.kind === 'btr');
  if (btr) {
    await stand(btr.x + 3.2, btr.z, Math.PI / 2);
    await card('btr', async () => { await press('KeyF'); await Bun.sleep(500); await press('Digit4'); await Bun.sleep(1800); });
    await card('port', () => press('KeyQ'));
    await press('KeyQ'); await Bun.sleep(500); await press('KeyF'); await Bun.sleep(1200);
  } else fail('no BTR');
  // a strongpoint of the dead: nobody shuts a hole here, the card goes after its time
  const { sectors } = JSON.parse(await Bun.file(join(ROOT, 'data/sectors.json')).text());
  let land;
  for (const s of sectors) if ((await ask(`module("sectors").row("${s.id}").st`)) === 'held' && (await ask(`module("sectors").barred(module("sectors").row("${s.id}"))`)) === '') { land = s; break; }
  if (land) {
    await stand(land.sp.p[0] + 40, land.sp.p[2], Math.PI / 2);
    await page.until(async () => (await line()) === 'sector', 60000).then(async () => { say(`card sector at ${land.id}`); await Bun.sleep(700); await snap('sector'); }).catch(async () => fail(`no card sector at ${land.id}: here ${await ask('module("sectors").sector_at(player.position)')}, live ${await ask(`module("sectors").row("${land.id}").live`)}, ${await line()}`));
  } else say('no held sector that players can take');
  // the great siege by night; nothing else may come between
  for (const id of ['turret', 'c4', 'sector', 'back', 'btr']) await ask(`${STEPS}.did("${id}")`).catch(() => {});
  await stand(260, 330, 0);
  await ask('module("net").send({"t": "env", "hour": 23.5})');
  await ask('module("net").send({"t": "siege", "on": true})');
  await card('flare', async () => { await press('KeyL'); await Bun.sleep(2500); await press('KeyL', 600); }, 110000);
  await card('grenade', () => press('KeyG', 900), 60000);
}

async function look() {
  const url = await up();
  page = await open(url, { profile: o.profile, size: [1280, 720], before: "localStorage.clear(); localStorage.setItem('k16.lang', 'en'); localStorage.setItem('k16.opts', '{\"hints\": false}')" });
  await enter('Painter');
  await Bun.sleep(3000);
  await ask('module("menu")._guide._load()').catch(() => {});
  await Bun.sleep(2000);
  await ask('module("menu")._guide.render()').catch(() => {});
  const ids = await json('module("menu")._guide._buttons.keys()');
  const set = async (l, size) => { await page.resize(size); await ask(`module("menu")._start._choose_language("${l}")`); await Bun.sleep(700); };
  for (const [l, size] of [['en', [1280, 720]], ['lv', [1920, 1080]], ['ru', [1024, 768]]]) {
    await set(l, size);
    const name = `${l}-${size[0]}`;
    for (const id of ids.slice(6, 7)) {
      if (id === 'shoot') continue;
      await ask(`module("hud").guide("${id}")`);
      await Bun.sleep(600);
      await snap(`card-${name}-${id}`);
    }
    for (const [i, id] of ['position', 'crouch', 'sights', 'defend', 'load', 'unfold', 'pin', 'depart'].entries()) {
      if (id === 'pin') { await ask('module("map").show_map(true)'); await Bun.sleep(300); await ask('module("map").world_map.show_goal({"kind": "shop", "x": -36.0, "z": 15.0})'); await Bun.sleep(1500); }
      await ask(`module("hud").guide("${id}")`);
      await ask(`module("hud").guide_note(${i + 1}, module("menu").text("${i ? 'dist' : 'evening.role'}", {"n": 34}), false)`);
      await Bun.sleep(600);
      await snap(`evening-${name}-${id}`);
      if (id === 'pin') { await ask('module("map").world_map.show_goal({})'); await ask('module("map").show_map(false)'); await Bun.sleep(300); }
    }
    await ask('module("hud").guide("")');
    await ask('module("menu").pause("guide")');
    await Bun.sleep(700);
    await snap(`page-${name}`);
    await ask('module("menu").show_page("menu")');
    await Bun.sleep(400);
    await snap(`menu-${name}`);
    await ask('module("menu").resume()');
    await Bun.sleep(300);
  }
}

const server = serve(o.root, { port: PORT });
try {
  await (o.look ? look() : o.more ? more() : play());
} catch (e) { fail(e.stack); if (page) await snap('fault').catch(() => {}); } finally {
  if (page) { say('faults of the page:', page.faults.length); await page.quit(); }
  if (srv) { const gone = new Promise((ok) => srv.on('exit', ok)); srv.kill('SIGTERM'); await Promise.race([gone, Bun.sleep(5000)]); }
  server.stop(true);
  rmSync(data, { recursive: true, force: true });
}
say(bad ? `${bad} faults` : 'good');
process.exit(bad || page?.faults.length ? 1 : 0);
