#!/usr/bin/env bun
// The turrets with real keys and clicks against a private server of kalkune-16-server (#138 to #142): buy, place, turn, a fight, fill, repair, the menu,
// a second page, a reload of the page, a new start of the server, pick up. It writes what each side says and takes pictures: LOOK at them.
//   turrets_play.mjs --binary <k16-server> --profile <dir of agent_queue.py> [--second <another dir>] [--sector manor] [--size 0.3 (0 to 1, with :boss)] [--boss brute] [--lang lv] [--small] [--out build/turrets-play]
//   turrets_play.mjs … --second <dir> --strangers      two pages: Anna's turret fires at Bruno, then he is her friend (#143)
//   turrets_play.mjs … --held --sector sidings      a turret on held land: the residents near it are its targets (#222)
//   turrets_play.mjs … --page <url>      the files of the published page, with the private server of this computer
//   turrets_play.mjs … --old        a server without turrets: no event of the turrets goes out, and no fault shows
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, openSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, profile: { type: 'string' }, second: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/turrets-play') },
  sector: { type: 'string', default: 'manor' }, size: { type: 'string', default: '0.3' }, fight: { type: 'string', default: '170' }, boss: { type: 'string' }, lang: { type: 'string', default: 'en' }, small: { type: 'boolean' }, old: { type: 'boolean' }, strangers: { type: 'boolean' }, held: { type: 'boolean' }, page: { type: 'string' } } });
const PORT = 5197, GAME = 8797, WS = `ws://127.0.0.1:${GAME}/ws`, WORD = 'berzs-4711', SIZE = o.small ? [1280, 720] : [1600, 900];
const HOME = `http://127.0.0.1:${PORT}/`;
const { sectors } = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')), sector = sectors.find((s) => s.id === o.sector);
const shops = JSON.parse(readFileSync(join(ROOT, 'game/people/shops.json'), 'utf8'));
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-turrets-')), log = openSync(join(o.out, 'server.log'), 'w');
let srv, bad = 0, page, two;
/** The build, or with --page the files of the published page as they are. Chrome lets no page of the internet speak to this computer, so they come from here. */
function site() {
  if (!o.page) return serve(o.root, { port: PORT });
  const kept = new Map();
  return Bun.serve({ port: PORT, hostname: '127.0.0.1', idleTimeout: 120, async fetch(req) {
    const path = new URL(req.url).pathname.slice(1);
    if (!kept.has(path)) kept.set(path, fetch(new URL(path, o.page)).then(async (r) => ({ status: r.status, type: r.headers.get('content-type'), body: await r.arrayBuffer() })));
    const r = await kept.get(path);
    return new Response(r.body, { status: r.status, headers: r.type ? { 'content-type': r.type } : {} });
  } });
}
const say = (...a) => console.log(...a);
const fail = (words) => { bad++; say('FAULT', words); };
async function up(more = {}) {
  srv = spawn(o.binary, [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_DATA_DIR: data, ...more }, stdio: ['ignore', log, log] });
  await Bun.sleep(1200);
}
const down = async () => { const gone = new Promise((ok) => srv.on('exit', ok)); srv.kill('SIGTERM'); await Promise.race([gone, Bun.sleep(6000)]); };
const asks = (p) => (code) => p.eval(`k16(${JSON.stringify(code)})`);
let ask;
const json = async (code, p = ask) => JSON.parse(await p(code));
let n = 0;
const snap = (name, p = page) => p.shot(join(o.out, `${String(++n).padStart(2, '0')}-${name}.png`));
const VK = { ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Enter: 13, Escape: 27 };       // these need the name and the number too
const press = async (code, ms = 80) => {
  const key = (down) => (VK[code] ? page.send('Input.dispatchKeyEvent', { type: down ? 'rawKeyDown' : 'keyUp', code, key: code, windowsVirtualKeyCode: VK[code] }) : page.key(code, down));
  await key(true); await Bun.sleep(ms); await key(false); await Bun.sleep(80);
};
const mouse = (type, x = SIZE[0] / 2, y = SIZE[1] / 2, more = {}) => page.send('Input.dispatchMouseEvent', { type, x, y, ...more });
const me = () => json('[player.position.x, player.position.y, player.position.z]');
async function look(x, y, z) {
  const a = await me();
  await ask(`player.set("yaw", ${Math.atan2(-(x - a[0]), -(z - a[2]))})`);
  await ask(`player.set("pitch", ${Math.atan2(y - a[1] - 1.62, Math.hypot(x - a[0], z - a[2]))})`);
  await Bun.sleep(300);
}
async function stand(x, z, to, high = 0.9) {
  const y = Number(await ask(`module("territory").ground(${x}, ${z})`));
  await ask(`player.place(Vector3(${x}, ${y + 0.05}, ${z}), 0.0)`);
  await Bun.sleep(700);
  if (to) await look(to[0], Number(await ask(`module("territory").ground(${to[0]}, ${to[1]})`)) + high, to[1]);
}
const list = async (p = ask) => (await json('module("turrets").stats()', p)).list;
const stats = (p = ask) => json('module("turrets").stats()', p);
const money = async () => Number(await ask('module("weapons").money'));
/** A click on the control `title` below `path`: at its place on the screen. */
async function click(path, title) {
  const node = `${path}.find_child("${title}", true, false)`;
  const at = JSON.parse((await ask(`[${node}.get_global_transform_with_canvas() * (${node}.size / 2.0), ${node}.get_viewport().get_visible_rect().size]`)).replaceAll('(', '[').replaceAll(')', ']'));
  const [x, y] = [at[0][0] / at[1][0] * SIZE[0], at[0][1] / at[1][1] * SIZE[1]];
  await mouse('mouseMoved', x, y);
  await page.click(x, y);
  await Bun.sleep(500);
}
/** The arrows bring the focus of the menu of the turret to the button `to`, as a player does who looks where it is. */
async function arrows(to) {
  const middle = async (node) => JSON.parse((await ask(`${node}.get_global_rect().get_center()`)).replace('(', '[').replace(')', ']'));
  const root = 'module("turrets").page._root', way = [];
  for (let i = 0; i < 12; i++) {
    const at = await ask('get_viewport().gui_get_focus_owner().name');
    if (at === to) return true;
    way.push(at);
    const [x, y] = await middle('get_viewport().gui_get_focus_owner()'), [a, b] = await middle(`${root}.find_child("${to}", true, false)`);
    await press(Math.abs(b - y) > 8 ? (b > y ? 'ArrowDown' : 'ArrowUp') : a > x ? 'ArrowRight' : 'ArrowLeft');
  }
  say('  the way:', way.join(' > '));
  return false;
}
async function enter(p, name, access) {
  const a = asks(p);
  await p.until(() => p.log.some(([, t]) => /site: ready/.test(t)), 240000);
  await a(`module("net").play("${name}", ${name === 'Anna' ? 0 : 1}, ${JSON.stringify(access)})`);
  await p.until(async () => (await a('module("net").mode')) === 'play' && Number(await a('module("net").my_id')) > 0, 90000);
  await a('module("weapons").set("always_active", true)');      // no pointer lock without a window
  await a('module("menu").resume()').catch(() => {});
  await Bun.sleep(name === 'Anna' ? 2500 : 500);
  return a;
}

async function run() {
  // the profile of the player with money: a first visit makes it, then the file gets the money
  await up({ K16_FRONT: '1' });
  const server = site();
  try {
    page = await open(`${HOME}?debug&server=${WS}`, { profile: o.profile, size: SIZE });
    ask = await enter(page, 'Anna', { pass: WORD });
    await Bun.sleep(2500);
    await down();
    const file = join(data, 'profiles.json');
    if (!existsSync(file)) throw new Error('the server wrote no profile');
    const all = JSON.parse(readFileSync(file, 'utf8')), one = Object.values(all.players)[0];
    say('the profile:', one?.name, 'purse', JSON.stringify(one?.purse));
    one.purse = { ...(one.purse ?? {}), money: 9000 };
    writeFileSync(file, JSON.stringify(all));
    await up({ K16_ASSAULT: `${o.sector}:${o.size}`, ...(o.boss && { K16_BOSSES: o.boss }) });
    await page.eval(`localStorage.setItem('k16.lang', '${o.lang}')`);
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    say('welcome: turrets', (await stats()).on, 'money', await money());

    // the dealer
    const shop = shops[1], c = [shop.x + 1.1 * Math.sin(shop.yaw) * -1, shop.z - 1.1 * Math.cos(shop.yaw)];
    await stand(shop.x - 2.6 * Math.sin(shop.yaw), shop.z - 2.6 * Math.cos(shop.yaw), c, 1.1);
    await page.until(async () => (await ask('module("hud").hint_text')).length > 3, 30000).catch(() => {});
    say('at the counter:', await ask('module("hud").hint_text'));
    await press('KeyF');
    await Bun.sleep(1500);
    await ask('module("people").shop_page._scroll.set("scroll_vertical", 5000)');
    await Bun.sleep(400);
    for (const id of ['tur_mg', 'tur_sg']) {
      await click('module("people").shop_page._root', `item_${id}`);
      if (id === 'tur_mg') await snap('dealer');
      await click('module("people").shop_page._root', 'buy');
      await Bun.sleep(700);
      say(`bought ${id}: money`, await money(), 'stock', JSON.stringify((await stats()).stock));
    }
    if ((await stats()).stock.length !== 2) fail('the dealer sold no two turrets');
    await snap('dealer-after');
    await press('Escape');
    await Bun.sleep(600);

    // the place: beside the strongpoint, toward the breach
    const { p: sp } = sector.sp, breach = sector.breach.map((b) => (Array.isArray(b) ? b : b.p)), placed = [];
    for (const [i, digit] of ['Digit7', 'Digit6'].entries()) {
      const b = breach[0], d = Math.hypot(b[0] - sp[0], b[2] - sp[2]), way = [(b[0] - sp[0]) / d, (b[2] - sp[2]) / d];
      let done = false;
      for (const [far, aside] of [[9, 0], [12, 3], [7, -4], [15, 0], [11, 7], [18, -5], [5, 6]]) {
        const at = [sp[0] + way[0] * far - way[1] * aside, sp[2] + way[1] * far + way[0] * aside];
        await stand(...at);
        await look(at[0] + way[0] * 2, (await me())[1], at[1] + way[1] * 2);
        await press('KeyY');
        await Bun.sleep(500);
        if (!i && far === 9) await snap('wheel');
        await press(digit);
        await Bun.sleep(900);
        const why = await ask('module("works").builder.why');
        say(`place ${i} at ${at.map((v) => v.toFixed(1))}:`, why || 'good');
        await snap(why ? `plan-bad-${why}` : 'plan');
        if (why) { await press('KeyY'); continue; }
        const yaw = Number(await ask('module("works").builder.pose.basis.get_euler().y'));
        await mouse('mouseWheel', undefined, undefined, { deltaX: 0, deltaY: -120 });
        await Bun.sleep(400);
        await mouse('mouseWheel', undefined, undefined, { deltaX: 0, deltaY: 120 });
        await Bun.sleep(400);
        say('the wheel turned it and back:', (Number(await ask('module("works").builder.pose.basis.get_euler().y')) - yaw).toFixed(3));
        const had = (await list()).length, from = Date.now();
        await page.click();
        await page.until(async () => (await list()).length > had, 5000).catch(() => {});
        const row = (await list()).at(-1);
        if (!row) { say('refused:', await ask('module("works").builder.why')); await press('KeyY'); continue; }
        await Bun.sleep(1300);
        await snap('building');
        await page.until(async () => (await list()).find((t) => t.id === row.id)?.st !== 'building', 9000);
        say(`stands after ${((Date.now() - from) / 1000).toFixed(1)} s:`, JSON.stringify((await list()).find((t) => t.id === row.id)));
        placed.push(row.id);
        await snap('stands');
        done = true;
        break;
      }
      if (!done) fail(`no place for turret ${i}`);
    }
    const [mg] = placed, it = async (id = mg, p = ask) => (await list(p)).find((t) => t.id === id);

    // another direction, by the menu
    const go = async (id) => { const t = await it(id), a = Math.PI + t.yaw; await stand(t.p[0] - Math.sin(a) * 1.5, t.p[2] - Math.cos(a) * 1.5, [t.p[0], t.p[2]], 0.95); };
    await go(mg);
    say('at the turret:', await ask('module("hud").hint_text'));
    await snap('hint');
    await press('KeyF', 90);
    await Bun.sleep(500);
    await snap('menu');
    if ((await ask('module("turrets").page.visible')) !== 'true') fail('a short press opens no menu');
    // the keyboard alone: the arrows go to the name, Enter, letters, Enter
    const walk = arrows;
    await ask('module("weapons").set("always_active", false)');      // the free mouse of the menu: the wheel and the clicks are not for the gun
    say('the keyboard comes to the name:', await walk('name'));
    await press('Enter');
    await Bun.sleep(300);
    for (const l of 'Berta') await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: l, text: l, code: `Key${l.toUpperCase()}` }).then(() => page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: l, code: `Key${l.toUpperCase()}` }));
    await press('Enter');
    await Bun.sleep(700);
    say('its name:', (await it()).name);
    if ((await it()).name !== 'Berta') fail('the name did not come back');
    const before = (await it()).yaw;
    say('the keyboard comes to "turn":', await walk('turn'));
    await ask('module("weapons").set("always_active", true)');
    await press('Enter');
    await Bun.sleep(900);
    await mouse('mouseWheel', undefined, undefined, { deltaX: 0, deltaY: -120 });
    await Bun.sleep(700);
    await snap('turn');
    await page.click();
    await Bun.sleep(1900);
    say('turned by', ((await it()).yaw - before).toFixed(3), 'rad');
    if (Math.abs((await it()).yaw - before) < 0.1) fail('it did not turn');

    if (o.fight === '0') {
      // a wreck from the file of the server stands again by the held key
      await down();
      const file2 = join(data, 'turrets.json'), kept = JSON.parse(readFileSync(file2, 'utf8'));
      Object.assign(kept.placed.find((t) => t.id === mg), { hp: 0, n: 0, dead: Math.floor(Date.now() / 1000) });
      writeFileSync(file2, JSON.stringify(kept));
      await up();
      page.log.length = 0;
      await page.send('Page.reload');
      await Bun.sleep(1500);
      ask = await enter(page, 'Anna', { pass: WORD });
      say('a wreck:', JSON.stringify((await it())?.st));
      await go(mg);
      say('hint:', await ask('module("hud").hint_text'), '| money', await money());
      await snap('wreck');
      await page.key('KeyF', true);
      await Bun.sleep(3000);
      await snap('rebuild');
      await Bun.sleep(3800);
      await page.key('KeyF', false);
      await Bun.sleep(1000);
      await snap('rebuilt');
      say('after the work:', JSON.stringify(await it()), 'money', await money());
      if ((await it())?.st === 'wreck') fail('it is a wreck still');
      return;
    }

    // the fight
    const began = Date.now(), seen = new Set(), from = await list();
    const t0 = await it();
    await stand(t0.p[0] + Math.sin(t0.yaw) * 4.5 + 1.5, t0.p[2] + Math.cos(t0.yaw) * 4.5, [t0.p[0] - Math.sin(t0.yaw) * 20, t0.p[2] - Math.cos(t0.yaw) * 20], 1);
    for (let i = 0; Date.now() - began < Number(o.fight) * 1000; i++) {
      await Bun.sleep(700);
      const s = await stats(), z = await json('module("zombies").stats()').catch(() => ({}));
      const aims = s.list.filter((t) => t.target).length;
      if (aims && !seen.has('aims')) { seen.add('aims'); await snap('fight-aims'); }
      if (s.fired > 6 && !seen.has('fire')) { seen.add('fire'); for (let k = 0; k < 4; k++) { await snap('fight-fire'); await Bun.sleep(180); } }
      for (const t of s.list) if (!seen.has(t.st + t.k)) { seen.add(t.st + t.k); if (t.st !== 'scan') { say('state', t.k, t.st); await snap(`fight-${t.st}`); } }
      if (i % 12 === 0) say(((Date.now() - began) / 1000).toFixed(0).padStart(4), 's zombies', z.zombies ?? '?', 'fired', s.fired, JSON.stringify(s.list.map((t) => [t.k, t.st, t.n, t.hp, t.kills, t.target])), 'hp', await ask('module("weapons").hp'));
      if (i === 60) await snap('fight-later');
      if (s.list.some((t) => t.hp < 200 * (1 + (t.k === 0)) && t.st !== 'wreck') && !seen.has('hurt')) { seen.add('hurt'); await snap('fight-hurt'); }
    }
    const after = await stats();
    say('after the fight:', JSON.stringify(after.list), 'fired', after.fired);
    if (!after.list.some((t, i) => t.kills > 0 || t.n < from[i]?.n)) fail('no turret fired');

    // the second page
    if (o.second) {
      two = await open(`${HOME}?debug&server=${WS}`, { profile: o.second, size: SIZE });
      const ask2 = await enter(two, 'Bruno', {});
      const t = await it();
      await ask2(`player.place(Vector3(${t.p[0] + 2}, ${t.p[1] + 0.1}, ${t.p[2] + 2.5}), 0.6)`);
      await Bun.sleep(6000);
      const [a, b] = [await list(), await list(ask2)];
      const row = (t) => [t.id, t.k, t.own, t.name, t.p.map((v) => v.toFixed(2)).join(), t.yaw, t.st, t.hp, t.n, t.box, t.mode, t.kills].join(' ');
      say('page 1:', a.map(row).join(' | '));
      say('page 2:', b.map(row).join(' | '));
      if (a.map(row).join() !== b.map(row).join()) fail('the pages differ');
      await snap('second-page', two);
      const heads = [(await list()).map((t) => t.turn), (await list(ask2)).map((t) => t.turn)];
      say('the heads of both pages:', JSON.stringify(heads));
      two.close(); two = null;
    }

    // fill and repair by the held key
    for (const id of placed) {
      const t = await it(id);
      if (!t || t.st === 'wreck') { say('turret', id, 'is a wreck or gone'); }
      if (!t) continue;
      if ((await ask('module("weapons").alive')) !== 'true') await page.until(async () => (await ask('module("weapons").alive')) === 'true', 20000);
      await go(id);
      const had = await money();
      say('hint:', await ask('module("hud").hint_text'), '| money', had);
      await page.key('KeyF', true);
      await Bun.sleep(1500);
      await snap('hands');
      await Bun.sleep(t.st === 'wreck' ? 5300 : 2100);
      await page.key('KeyF', false);
      await Bun.sleep(900);
      const now = await it(id);
      say(`filled: ${t.st} ${t.n} rounds, ${t.hp} health -> ${now?.st} ${now?.n}, ${now?.hp}; money ${had} -> ${await money()}`);
      if (now && now.n === t.n && now.hp === t.hp && (t.n < 150 && t.k === 1)) fail('the held key did nothing');
    }
    await press('KeyM');
    await Bun.sleep(1500);
    await snap('map');
    await press('KeyM');

    // a reload of the page, then a new start of the server
    const kept = (await list()).map((t) => [t.id, t.k, t.own, t.name, t.n, t.box, t.hp, t.mode]);
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    say('after a reload:', JSON.stringify((await list()).map((t) => [t.id, t.k, t.own, t.name, t.n, t.box, t.hp, t.mode])), 'me', (await list()).map((t) => t.me).join());
    if (JSON.stringify(kept.map((r) => r.slice(0, 4))) !== JSON.stringify((await list()).map((t) => [t.id, t.k, t.own, t.name]))) fail('the reload lost something');
    await down();
    await Bun.sleep(1500);
    say('without the server:', (await stats()).on, (await list()).length, 'turrets');
    await up();
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    say('after a new start of the server:', JSON.stringify((await list()).map((t) => [t.id, t.k, t.own, t.name, t.n, t.box, t.hp, t.mode])));

    // pick up, by the menu
    const last = (await list()).find((t) => t.st !== 'wreck' && t.me);
    if (last) {
      await go(last.id);
      await Bun.sleep(5500);
      await press('KeyF', 90);
      await Bun.sleep(400);
      await click('module("turrets").page._root', 'take');
      await Bun.sleep(700);
      await snap('pick-up');
      await Bun.sleep(2500);
      const s = await stats();
      say('picked up:', s.list.length, 'in the world, stock', JSON.stringify(s.stock));
      if (s.list.some((t) => t.id === last.id)) fail('it is still there');
    } else say('no turret left to pick up');
  } finally { page?.close(); two?.close(); server.stop(true); }
}

/** A profile with money: a first visit makes it, then the file of the server gets the money. */
async function rich() {
  await up();
  page = await open(`${HOME}?debug&server=${WS}`, { profile: o.profile, size: SIZE });
  ask = await enter(page, 'Anna', { pass: WORD });
  await Bun.sleep(2500);
  await down();
  const file = join(data, 'profiles.json'), all = JSON.parse(readFileSync(file, 'utf8')), one = Object.values(all.players)[0];
  one.purse = { ...(one.purse ?? {}), money: 9000 };
  writeFileSync(file, JSON.stringify(all));
  await up();
  await page.eval(`localStorage.setItem('k16.lang', '${o.lang}')`);
  page.log.length = 0;
  await page.send('Page.reload');
  await Bun.sleep(1500);
  ask = await enter(page, 'Anna', { pass: WORD });
}

/** Buys item `id` at the second dealer. */
async function buy(id) {
  const shop = shops[1];
  await stand(shop.x - 2.6 * Math.sin(shop.yaw), shop.z - 2.6 * Math.cos(shop.yaw), [shop.x, shop.z], 1.1);
  await page.until(async () => (await ask('module("hud").hint_text')).length > 3, 30000).catch(() => {});
  await press('KeyF');
  await Bun.sleep(1500);
  await ask('module("people").shop_page._scroll.set("scroll_vertical", 5000)');
  await Bun.sleep(400);
  await click('module("people").shop_page._root', `item_${id}`);
  await click('module("people").shop_page._root', 'buy');
  await press('Escape');
  await Bun.sleep(600);
}

async function held() {
  const server = site();
  try {
    await rich();
    await buy('tur_mg');
    const { p: sp } = sector.sp;
    say(o.sector, 'is', await ask(`module("sectors").row("${o.sector}").st`), '| stock', JSON.stringify((await stats()).stock));
    let row, watch;
    // beside those who sleep or walk there: 17 m from one of them, and the arc looks at it
    const near = async () => (await json('module("zombies").stats()')).residents.filter((q) => Math.hypot(q[2][0] - sp[0], q[2][2] - sp[2]) < 170);
    await stand(sp[0] + 60, sp[2]);
    await page.until(async () => (await near()).length > 3, 40000);
    const everybody = await near(), quiet = everybody.map((q) => q[2]);
    // beside those who sleep, as far as possible from those who are awake: these hunt him and hide what the turret does
    const awake = everybody.filter((q) => q[1] !== 1).map((q) => q[2]), alone = ([q, w]) => Math.min(999, ...awake.map((e) => Math.hypot(e[0] - q[0] - 20 * Math.sin(w), e[2] - q[2] - 20 * Math.cos(w))));
    const spots = everybody.filter((q) => q[1] === 1).flatMap((q) => [0.5, 1.5, 2.6, 3.7, 4.7, 5.7].map((w) => [q[2], w])).sort((a, b) => alone(b) - alone(a)).slice(0, 14);
    say('residents near the strongpoint:', quiet.length);
    for (const [q, a] of spots) {
      const far = 18 + 2, x = q[0] + far * Math.sin(a), z = q[2] + far * Math.cos(a);
      if (quiet.some((e) => Math.hypot(e[0] - x, e[2] - z) < 9)) continue;
      await ask(`player.place(Vector3(${x}, ${q[1] + 30}, ${z}), 0.0)`);
      await page.until(async () => (await ask(`module("territory").ready_at(${x}, ${z})`)) === 'true', 40000);
      await stand(x, z, [q[0], q[2]], 0);
      await ask('player.set("pitch", -0.55)');
      await press('KeyY');
      await Bun.sleep(400);
      await press('Digit7');
      await Bun.sleep(1200);
      const why = await ask('module("works").builder.why');
      say(`${Math.hypot(x - sp[0], z - sp[2]).toFixed(0)} m from the strongpoint:`, why || 'good', '|', await ask('module("works").builder._says.text'));
      if (why) { await press('KeyY'); continue; }
      await snap('held-outline');
      // the page looks each 20 ms whom the turret aims at, and what that one does in this moment
      watch = page.eval(`(async () => { const out = [], from = performance.now(); let was = 0; while (performance.now() - from < 60000) { const id = +(/"target": *([0-9]+)/.exec(k16('module("turrets").stats()'))?.[1] ?? 0); if (id && id !== was) { const z = 'module("zombies").all.get(' + id + ')'; out.push([Math.round(performance.now() - from), id, k16('[' + z + '.act, ' + z + '.mode, ' + z + '.idles(), ' + z + '.own]')]); } was = id; await new Promise((ok) => setTimeout(ok, 20)); } return JSON.stringify(out); })()`);
      await page.click();
      await page.until(async () => (await list())[0]?.st === 'scan', 9000).catch(() => {});
      row = (await list())[0];
      if (row?.st === 'scan') break;
      say('it does not stand:', JSON.stringify(row ?? null), await ask('module("works").builder.why'));
      if ((await ask('module("works").builder.mode')) !== '0') await press('KeyY');
      if ((await ask('module("weapons").alive')) !== 'true') await page.until(async () => (await ask('module("weapons").alive')) === 'true', 20000);
      row = null;
    }
    if (!row) return fail('no turret stands on held land');
    say('it stands', JSON.stringify(row));
    const T = `module("turrets").all[${row.id}]`, E = 'module("turrets").eyes';
    say('  held', await ask(`module("turrets").held(${T}.place)`), 'range', await ask(`${E}.range_of(${T}, ${T}.place)`), 'calm', await ask(`${E}.rules.target.get("calm")`));
    await snap('held-stands');
    // he goes 50 m back: the dead must come for the turret and not for him
    await stand(row.p[0] + Math.sin(row.yaw) * 50, row.p[2] + Math.cos(row.yaw) * 50, [row.p[0], row.p[2]], 1);
    for (let i = 0; i < Number(o.fight === '170' ? 90 : o.fight); i++) {
      await Bun.sleep(1000);
      const t = (await list()).find((q) => q.id === row.id);
      if (!t) break;
      if (i % 10 === 0) say(`${i} s`, JSON.stringify([t.st, t.n, t.hp, t.kills, t.target]), 'player', await ask('module("weapons").hp'), 'zombies', await ask('module("zombies").all.size()'));
      if (i === 25) await snap('held-fight');
      row = t;
    }
    const aimed = JSON.parse(await watch).map(([ms, id, z]) => [ms, id, ...JSON.parse(z)]);
    for (const [ms, id, act, mode, idles, own] of aimed.slice(0, 12)) say(`  ${(ms / 1000).toFixed(1)} s: it aims at ${id}: act ${act}, mode ${mode}, quiet ${idles}, moved by page ${own}`);
    const quietOnes = aimed.filter((q) => q[4]);
    say('targets', aimed.length, '| quiet at that moment', quietOnes.length, '| of them asleep', quietOnes.filter((q) => q[2] === 1).length, 'lying', quietOnes.filter((q) => q[3] === 6).length, '| kills', row.kills);
    if (!quietOnes.length) fail('it aimed at nobody who was quiet');
    if (!row.kills) fail('it killed nobody');
    await snap('held-end');
    // the owner takes it back from there
    await stand(row.p[0] + Math.sin(row.yaw) * 1.5, row.p[2] + Math.cos(row.yaw) * 1.5, [row.p[0], row.p[2]], 0.95);
    if ((await list())[0] && (await list())[0].st !== 'wreck') {
      await Bun.sleep(5500);
      await press('KeyF', 90);
      await Bun.sleep(400);
      say('at the turret: menu', await ask('module("turrets").page.visible'), 'health', await ask('module("weapons").hp'), 'hint', await ask('module("hud").hint_text'));
      await click('module("turrets").page._root', 'take');
      for (let i = 0; i < 4; i++) { await Bun.sleep(800); if (i === 2) say('  words of the menu:', (await ask('module("turrets").page._note.text')) || '-', '| hands', await ask('module("turrets").work')); }
      await snap('held-taken');
      say('picked up: in the world', (await list()).length, 'stock', JSON.stringify((await stats()).stock));
    } else say('at the end:', JSON.stringify(await list()));
  } finally { page?.close(); server.stop(true); }
}

/** Two pages with real keys: the turret of Anna fires at Bruno (#143). */
async function strangers() {
  const X = -88, Z = -32, server = site();
  try {
    await rich();
    const shop = shops[1];
    await buy('tur_mg');
    say('stock', JSON.stringify((await stats()).stock));
    // the outline near the dealer says what a turret cannot do there
    await stand(shop.x - 31 * Math.sin(shop.yaw), shop.z - 31 * Math.cos(shop.yaw), [shop.x - 34 * Math.sin(shop.yaw), shop.z - 34 * Math.cos(shop.yaw)], 0);
    await press('KeyY');
    await Bun.sleep(400);
    await press('Digit7');
    await Bun.sleep(1200);
    say('the outline 34 m from the dealer:', await ask('module("works").builder._says.text'));
    await snap('outline-zone');
    await press('KeyY');
    await Bun.sleep(400);
    await stand(X, Z + 2, [X, Z], 0);
    await press('KeyY');
    await Bun.sleep(400);
    await press('Digit7');
    await Bun.sleep(1200);
    say('the outline on the meadow:', (await ask('module("works").builder._says.text')) || 'no words');
    await page.click();
    await page.until(async () => (await list())[0]?.st === 'scan', 15000);
    const t = (await list())[0];
    say('it stands', JSON.stringify(t));
    // the mode, with the keyboard alone
    await ask('module("weapons").set("always_active", true)');
    const go = async () => { await stand(t.p[0] + Math.sin(t.yaw) * 1.5, t.p[2] + Math.cos(t.yaw) * 1.5, [t.p[0], t.p[2]], 0.95); };
    const menu = async () => { await go(); await press('KeyF', 90); await Bun.sleep(500); await ask('module("weapons").set("always_active", false)'); };
    await menu();
    say('the keyboard comes to the mode:', await arrows('mode_both'));
    await press('Enter');
    await Bun.sleep(700);
    say('its mode:', (await list())[0].mode);
    if ((await list())[0].mode !== 'both') fail('the mode did not change');
    await snap('menu-both');
    await press('Escape');

    // Bruno
    two = await open(`${HOME}?debug&server=${WS}`, { profile: o.second, size: SIZE });
    const b = await enter(two, 'Bruno', { pass: WORD }), life = async () => Number(await b('module("turrets").warns._clock - module("turrets").warns._born'));
    const spot = async (far, side = 0) => {
      const s = Math.sin(t.yaw), c = Math.cos(t.yaw), x = t.p[0] - s * far + c * side, z = t.p[2] - c * far - s * side;
      const y = Number(await b(`module("territory").ground(${x}, ${z})`));
      await b(`player.place(Vector3(${x}, ${y + 0.05}, ${z}), ${t.yaw + Math.PI + 0.7})`);
    };
    const aims = async () => JSON.parse(await b('module("turrets").stats()')).list[0].aims, hp = async () => Number(await b('module("weapons").hp'));
    await ask('module("weapons").set("always_active", true)');
    await stand(t.p[0] + 7, t.p[2] + 3, [t.p[0], t.p[2] - 6], 1.1);
    await spot(22);
    const peace = [];
    for (let s = await life(); s < 9.4; s = await life()) { peace.push((await aims()).length); await Bun.sleep(200); }
    say(`${peace.length} looks in his first 10 s in the arc: warnings`, Math.max(0, ...peace), 'health', await hp());
    if (Math.max(0, ...peace)) fail('no peace after he came');
    await spot(-12);
    await Bun.sleep(4000);
    // a watch in the page itself: 20 ms
    const watch = () => two.eval(`(async () => { const from = performance.now(), out = {}; while (performance.now() - from < 14000) { const now = performance.now(); if (out.warn === undefined && !/^\\[\\]$/.test(k16('module("turrets").all.values()[0].aims.keys()'))) { out.warn = now; out.words = k16('module("hud").aims.words'); } if (out.warn && out.fire === undefined && +k16('module("turrets").fire.fired') > 0) out.fire = now; if (out.warn && +k16('module("weapons").hp') < 100) { out.hurt = now; break; } await new Promise((ok) => setTimeout(ok, 20)); } return JSON.stringify(out); })()`);
    const shots = (async () => { await two.until(async () => (await aims()).length > 0, 14000); await Bun.sleep(350); await snap('stranger-warned', two); await snap('owner-sees-line'); await Bun.sleep(700); await snap('stranger-fire', two); await snap('owner-fire'); })().catch((e) => say('pictures:', e.message));
    const sight = watch();
    await Bun.sleep(300);
    await spot(22);
    const seen = JSON.parse(await sight);
    say('the warning in words:', seen.words, `| first burst ${((seen.fire - seen.warn) / 1000).toFixed(2)} s after it, first wound ${((seen.hurt - seen.warn) / 1000).toFixed(2)} s`);
    if (!(seen.hurt - seen.warn > 1200)) fail('the warning was too short, or nothing hit him');
    await shots;
    // out of the arc: it stops
    await spot(-12);
    await Bun.sleep(1200);
    const left = await hp();
    await Bun.sleep(1500);
    say('behind the turret: warnings', (await aims()).length, 'health', left, '->', await hp());
    if ((await aims()).length || (await hp()) < left) fail('it fires out of its arc');
    // back, until he is dead
    await spot(16);
    await two.until(async () => (await b('module("weapons").alive')) !== 'true', 20000).catch(() => {});
    await Bun.sleep(400);
    await snap('stranger-dead', two);
    say('he is', (await b('module("weapons").alive')) === 'true' ? 'alive' : 'dead', '| the feed has', await b('module("hud")._dead_from.get("parts")'));
    await two.until(async () => (await b('module("weapons").alive')) === 'true', 30000);
    // he is a friend now: Anna writes his name
    await ask('module("weapons").set("always_active", true)');
    await menu();
    say('the keyboard comes to the friends:', await arrows('friends'));
    await press('Enter');
    await Bun.sleep(400);
    for (const l of 'Bruno') await page.send('Input.dispatchKeyEvent', { type: 'keyDown', key: l, text: l, code: `Key${l.toUpperCase()}` }).then(() => page.send('Input.dispatchKeyEvent', { type: 'keyUp', key: l, code: `Key${l.toUpperCase()}` }));
    await snap('friends-typed');
    await press('Enter');
    await Bun.sleep(900);
    say('friends:', await ask('module("turrets").friends'));
    if (!/Bruno/.test(await ask('module("turrets").friends'))) fail('he is no friend');
    await snap('friends');
    await press('Escape');
    await press('Escape');
    await Bun.sleep(10500);
    await spot(18);
    const quiet = [];
    for (let i = 0; i < 12; i++) { quiet.push((await aims()).length); await Bun.sleep(400); }
    say('as a friend in the arc: warnings', Math.max(...quiet), 'health', await hp());
    if (Math.max(...quiet) || (await hp()) < 100) fail('it fires at a friend');
    // the owner leaves: only zombies
    await page.send('Page.navigate', { url: 'about:blank' });
    const left0 = Date.now();
    let mode;
    do { await Bun.sleep(200); mode = JSON.parse(await b('module("turrets").stats()')).list[0].mode; } while (mode !== 'zombies' && Date.now() - left0 < 40000);
    say(`the owner is away: after ${((Date.now() - left0) / 1000).toFixed(1)} s its mode is`, mode);
    if (mode !== 'zombies') fail('the mode stays without its owner');
    for (const [, text] of two.log.filter(([, q]) => /^(SCRIPT )?ERROR|shader:/i.test(q)).slice(0, 5)) { bad++; say('Bruno:', text.slice(0, 300)); }
  } finally { page?.close(); two?.close(); server.stop(true); }
}

/** A server without turrets. */
async function old() {
  await up({ K16_ASSAULT: `${o.sector}:0.1` });
  const server = site();
  try {
    page = await open(`${HOME}?debug&server=${WS}`, { profile: o.profile, size: SIZE });
    await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 240000);
    ask = await enter(page, 'Anna', {});
    const { p: sp } = sector.sp;
    await stand(sp[0], sp[2] + 3);
    await press('KeyY');
    await Bun.sleep(600);
    await snap('old-wheel');
    say('sectors of the wheel:', await ask('module("works").builder.wheel.count()'));
    await press('KeyY');
    await Bun.sleep(45000);
    const s = await stats();
    say('turrets on:', s.on, '| the link is', await ask('module("net").mode'), 'after 45 s | zombies', (await ask('module("zombies").all.size()')));
    if (s.on || (await ask('module("net").mode')) !== 'play') fail('a server without turrets');
  } finally { page?.close(); server.stop(true); }
}
try {
  await (o.old ? old() : o.strangers ? strangers() : o.held ? held() : run());
} finally {
  srv?.kill();
  page?.close();
  two?.close();
  rmSync(data, { recursive: true, force: true });
  const faults = (page?.log ?? []).filter(([, t]) => /^(SCRIPT )?ERROR|shader:/i.test(t));
  for (const [, text] of faults.slice(0, 8)) { bad++; say(text.slice(0, 400)); }
  writeFileSync(join(o.out, 'log.txt'), (page?.log ?? []).map(([k, t]) => `${k} ${t}`).join('\n'));
}
say(bad ? `FAILED: ${bad}` : 'all of it worked');
process.exit(bad ? 1 : 0);
