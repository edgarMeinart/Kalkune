#!/usr/bin/env bun
// The nest with the machine gun, with real keys against a private server of kalkune-16-server: Anna builds it from the wheel, takes the gun, fires at an assault and leaves
// it. With --second Bruno looks on in a page of his own: he sees the turn and the fire, and takes the gun after her. It takes pictures: LOOK at them.
// With --squad nobody of the players takes the gun first: a rifleman of the squad must come to it, fire, and give it to Anna.
//   nest_play.mjs --binary <k16-server> --profile <dir> [--second <another dir>] [--sector manor] [--size 0.3] [--hour 12] [--out build/nest-play] [--root build/web]
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, openSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const text = (v) => ({ type: 'string', default: v });
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, profile: { type: 'string' }, second: { type: 'string' }, root: text(join(ROOT, 'build/web')), out: text(join(ROOT, 'build/nest-play')), sector: text('manor'), size: text('0.3'), fight: text('60'), hour: text('12'), squad: { type: 'boolean', default: false } } });
const PORT = 5297, GAME = 8897, WS = `ws://127.0.0.1:${GAME}/ws`, WORD = 'berzs-4711', SIZE = [1600, 900], HOME = `http://127.0.0.1:${PORT}/`;
const sector = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'), 'utf8')).sectors.find((s) => s.id === o.sector);
mkdirSync(o.out, { recursive: true });
const data = mkdtempSync(join(tmpdir(), 'k16-nest-')), log = openSync(join(o.out, 'server.log'), 'w');
let srv, bad = 0, page, two, n = 0;
const say = (...a) => console.log(...a);
const fail = (words) => { bad++; say('FAULT', words); };
async function up(more = {}) {
  srv = spawn(o.binary, [], { env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${GAME}`, K16_ORIGINS: `http://127.0.0.1:${PORT}`, K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_DATA_DIR: data, ...more }, stdio: ['ignore', log, log] });
  await Bun.sleep(1200);
}
const down = async () => { const gone = new Promise((ok) => srv.on('exit', ok)); srv.kill('SIGTERM'); await Promise.race([gone, Bun.sleep(6000)]); };
const asks = (p) => (code) => p.eval(`k16(${JSON.stringify(code)})`);
const snap = (name, p = page) => p.shot(join(o.out, `${String(++n).padStart(2, '0')}-${name}.png`));
const press = async (code, p = page) => { await p.key(code, true); await Bun.sleep(80); await p.key(code, false); await Bun.sleep(80); };
const mouse = (p, type, more = {}) => p.send('Input.dispatchMouseEvent', { type, x: SIZE[0] / 2, y: SIZE[1] / 2, ...more });
const GUN = 'module("works").nests', POST = `${GUN}.posts.values()[0]`;
const gun = async (a) => JSON.parse(await a(`[${GUN}.own, ${POST}.by, ${POST}.n, ${POST}.gun.turn, ${POST}.gun.pitch, ${GUN}._heat(${POST}), ${POST}.changing()]`));

/** [number, x, y, z] of each zombie that the page has. The console of the page knows no functions, so the places come one by one. */
async function dead_ones(a) {
  const ids = JSON.parse(await a('module("zombies").all.keys()')).slice(0, 24), one = (id) => `module("zombies").all[${id}].draw`;
  return ids.length ? JSON.parse(await a(`[${ids.map((id) => `[${id}, ${one(id)}.x, ${one(id)}.y, ${one(id)}.z]`).join(', ')}]`).catch(() => '[]')) : [];
}

async function enter(p, name, access) {
  const a = asks(p);
  await p.until(() => p.log.some(([, t]) => /site: ready/.test(t)), 1000000);
  await a(`module("net").play("${name}", ${name === 'Anna' ? 0 : 1}, ${JSON.stringify(access)})`);
  await p.until(async () => (await a('module("net").mode')) === 'play' && Number(await a('module("net").my_id')) > 0, 90000);
  await a('module("weapons").set("always_active", true)');      // no pointer lock without a window
  await a('module("menu").resume()').catch(() => {});
  await Bun.sleep(3000);
  return a;
}

/** The gun in the hands of a squad: its rifleman comes, fires, and gives it to Anna. */
async function squad_mans(ask) {
  const piece = `module("works").pieces[${POST}.id]`, works = 'module("works")';
  const stand = async (x, z, turn, pitch) => { await ask(`player.place(${piece}.pose() * Vector3(${x}, 0.1, ${z}), ${piece}.yaw + ${turn})`); await ask(`player.set("pitch", ${pitch})`); };
  // the far mesh beside the sacks, from the same place
  await stand(3.4, -4.2, 2.45, -0.18);
  await Bun.sleep(1500);
  await snap('near-sacks');
  await ask(`${works}.set("_wait", 1e9)`);
  await ask(`${piece}.set("level", 2)`);
  await ask(`${works}._draw_later(${piece})`);
  await Bun.sleep(700);
  await snap('near-far-mesh');
  await ask(`${works}.set("_wait", 0.0)`);
  await stand(-2.6, 3.4, -0.55, -0.16);
  const by = async () => (await gun(ask))[1];
  const began = Date.now();
  let who = 0;
  while (Date.now() - began < 200000 && !(who >= 60000)) { await Bun.sleep(250); who = await by(); }
  if (!(who >= 60000)) { await snap('no-gunner'); return fail('nobody of the squad took the gun'); }
  say('the gunner:', who, await ask(`module("folk").all[${who}].name`), 'after', ((Date.now() - began) / 1000).toFixed(0), 's');
  const first = await gun(ask);
  for (let i = 0; i < 4; i++) { await Bun.sleep(i ? 1800 : 700); await snap('squad-gunner'); }
  const now = await gun(ask);
  say('his gun:', JSON.stringify(first), '->', JSON.stringify(now));
  if (now[2] === first[2] && !now[6]) fail('he fired no round');
  await stand(-0.5, 0.75, 0, -0.2);
  await Bun.sleep(700);
  say('hint:', await ask('module("hud").hint_text'));
  await press('KeyF');
  await page.until(async () => (await gun(ask))[0] > 0, 5000).catch(() => {});
  say('Anna asks:', JSON.stringify(await gun(ask)));
  await Bun.sleep(700);
  await snap('given');
  if (!(await gun(ask))[0]) fail('he did not give it');
}

async function run() {
  await up({ K16_FRONT: '1' });
  const server = serve(o.root, { port: PORT });
  try {
    // a first visit makes the profile, then the file gets the money
    page = await open(`${HOME}?debug&server=${WS}`, { profile: o.profile, size: SIZE });
    let ask = await enter(page, 'Anna', { pass: WORD });
    await down();
    const file = join(data, 'profiles.json'), all = JSON.parse(readFileSync(file, 'utf8')), one = Object.values(all.players)[0];
    one.purse = { ...(one.purse ?? {}), money: 9000 };
    writeFileSync(file, JSON.stringify(all));
    await up(+o.fight ? { K16_ASSAULT: `${o.sector}:${o.size}` } : {});      // --fight 0: no zombies, for the look from outside
    page.log.length = 0;
    await page.send('Page.reload');
    await Bun.sleep(1500);
    ask = await enter(page, 'Anna', { pass: WORD });
    const sky = (a) => a(`module("environment").set_env({"hour":${o.hour},"rate":0.0,"weather":"clear"}, true, false)`);
    await sky(ask);

    // the place: beside the strongpoint, toward the breach
    const { p: sp } = sector.sp, b = sector.breach.map((x) => (Array.isArray(x) ? x : x.p))[0], d = Math.hypot(b[0] - sp[0], b[2] - sp[2]), way = [(b[0] - sp[0]) / d, (b[2] - sp[2]) / d];
    const yaw = Math.atan2(-way[0], -way[1]);
    let stands = false;
    for (const [far, aside] of [[7, 0], [9, 4], [9, -4], [12, 0], [5, 6], [5, -6], [14, 5], [14, -5], [17, 0]]) {
      const at = [sp[0] + way[0] * far - way[1] * aside, sp[2] + way[1] * far + way[0] * aside], y = Number(await ask(`module("territory").ground(${at})`));
      await ask(`player.place(Vector3(${at[0]}, ${y + 0.05}, ${at[1]}), ${yaw})`);
      await ask('player.set("pitch", -0.5)');
      await Bun.sleep(900);
      await press('KeyY');
      await Bun.sleep(500);
      if (!n) { await snap('wheel'); }
      await press('Digit5');
      await Bun.sleep(900);
      const why = await ask('module("works").builder.why');
      say(`a place at ${at.map((v) => v.toFixed(1))}:`, why || 'good');
      if (why) { await press('KeyY'); continue; }
      await snap('plan');
      const had = Number(await ask('module("weapons").money'));
      await page.click();
      await Bun.sleep(1200);
      if ((await ask('module("works").pieces.values()[-1].kind')) !== '4') { say('refused:', await ask('module("works").builder.why')); await press('KeyY'); continue; }
      say('money', had, '->', await ask('module("weapons").money'));
      await press('KeyY');
      await Bun.sleep(600);
      const piece = 'module("works").pieces.values()[-1]';
      await ask(`player.place(${piece}.pose() * Vector3(0, 0.1, 1.2), ${piece}.yaw)`);      // he walks up to the open side
      await ask('player.set("pitch", -0.3)');
      await Bun.sleep(1200);
      say('the site:', await ask('module("hud").hint_text'));
      await page.key('KeyF', true);
      await Bun.sleep(8000);
      await snap('building');
      await page.until(async () => Number(await ask(`${GUN}.posts.size()`)) > 0, 20000).catch(() => {});
      await page.key('KeyF', false);
      stands = Number(await ask(`${GUN}.posts.size()`)) > 0;
      break;
    }
    if (!stands) throw new Error('no nest stands');
    await page.until(async () => (await ask(`${POST}.gun.built`)) === 'true', 30000);
    await Bun.sleep(1200);
    await snap('stands');

    if (o.squad) return await squad_mans(ask);

    // Anna takes the gun
    const seat = `module("works").pieces[${POST}.id].pose() * Vector3(0, 0.05, 0.3)`;
    await ask(`player.place(${seat}, ${yaw})`);
    await ask('player.set("yaw", module("works").pieces[' + POST + '.id].yaw)');
    await ask('player.set("pitch", -0.25)');
    await Bun.sleep(900);
    say('hint:', await ask('module("hud").hint_text'));
    await snap('hint');
    await press('KeyF');
    await page.until(async () => (await gun(ask))[0] > 0, 5000).catch(() => {});
    if (!(await gun(ask))[0]) throw new Error('she has no gun');
    await Bun.sleep(900);
    await snap('manned');
    await mouse(page, 'mousePressed', { button: 'right', buttons: 2, clickCount: 1 });
    await Bun.sleep(700);
    await snap('sights');
    await mouse(page, 'mousePressed', { button: 'left', buttons: 3, clickCount: 1 });
    await Bun.sleep(450);
    await snap('sights-fire');
    await mouse(page, 'mouseReleased', { button: 'left', buttons: 2 });
    await Bun.sleep(300);
    for (let i = 0; i < 3; i++) { await mouse(page, 'mousePressed', { button: 'left', buttons: 3, clickCount: 1 }); await Bun.sleep(140 + 30 * i); await snap('burst'); await mouse(page, 'mouseReleased', { button: 'left', buttons: 2 }); await Bun.sleep(120); }
    await mouse(page, 'mouseReleased', { button: 'right', buttons: 0 });
    await press('KeyR');
    await Bun.sleep(1900);
    await snap('belt-lid');
    await Bun.sleep(2900);
    await snap('belt-bolt');
    await Bun.sleep(1800);
    say('a new belt:', JSON.stringify(await gun(ask)));

    // the fight: she aims at the nearest zombie in the arc, as a player does
    const began = Date.now();
    let fired = 0, seen = 0, left = [];
    const dead = new Set();
    while (Date.now() - began < +o.fight * 1000) {
      const rows = await dead_ones(ask);
      const ids = new Set(rows.map((r) => r[0]));
      for (const id of left) if (!ids.has(id)) dead.add(id);
      left = [...ids];
      const me = JSON.parse(await ask('[player.camera.global_position.x, player.camera.global_position.y, player.camera.global_position.z, player.yaw, player.pitch, module("works").pieces[' + POST + '.id].yaw]'));
      const aims = rows.map(([id, x, y, z]) => ({ id, yaw: Math.atan2(-(x - me[0]), -(z - me[2])), pitch: Math.atan2(y + 1 - me[1], Math.hypot(x - me[0], z - me[2])), d: Math.hypot(x - me[0], z - me[2]) })).map((a) => ({ ...a, off: Math.atan2(Math.sin(a.yaw - me[5]), Math.cos(a.yaw - me[5])) })).filter((a) => Math.abs(a.off) < 1 && a.d > 4 && a.d < 120 && a.pitch > -0.17).sort((a, c) => a.d - c.d);
      const s = await gun(ask).catch(() => null);
      if (!s?.[0]) { say('she lost the gun', JSON.stringify(s), 'alive', await ask('module("weapons").alive')); break; }
      if (!aims.length) { await Bun.sleep(300); continue; }
      seen++;
      const t = aims[0];
      await ask(`${GUN}.look(${Math.atan2(Math.sin(t.yaw - me[3]), Math.cos(t.yaw - me[3]))}, ${t.pitch - me[4]})`);
      await Bun.sleep(350);
      await mouse(page, 'mousePressed', { button: 'left', buttons: 1, clickCount: 1 });
      await Bun.sleep(500);
      if ([1, 4, 9].includes(seen)) await snap(`fight-${t.d.toFixed(0)}m`);
      await mouse(page, 'mouseReleased', { button: 'left', buttons: 0 });
      fired++;
      if (seen % 8 === 0) say(((Date.now() - began) / 1000).toFixed(0), 's', JSON.stringify(s), 'zombies', rows.length, 'hp', await ask('module("weapons").hp'));
    }
    const score = await ask('module("net").get("score")').catch(() => '');
    say('bursts', fired, 'zombies that went', dead.size, 'score', score);
    if (!fired && +o.fight) fail('no burst');

    if (o.second) {
      two = await open(`${HOME}?debug&server=${WS}`, { profile: o.second, size: SIZE });
      const look = await enter(two, 'Bruno', {});
      await sky(look);
      await look(`player.place(module("works").pieces[${POST}.id].pose() * Vector3(-2.3, 0.1, 1.9), module("works").pieces[${POST}.id].yaw - 0.85)`);
      await look('player.set("pitch", -0.12)');
      await Bun.sleep(4000);
      if (!(await gun(ask))[0]) { await ask(`player.place(${seat}, ${yaw})`); await ask('player.set("pitch", -0.25)'); await Bun.sleep(900); await press('KeyF'); await Bun.sleep(1500); }
      for (const turn of [0.7, -1.3]) {
        await ask(`${GUN}.look(${turn}, 0.0)`);
        await Bun.sleep(3500);
        const [a, c] = [await gun(ask), await gun(look)];
        say('the turn of both pages:', a[3].toFixed(3), c[3].toFixed(3), 'gunner', a[1], c[1]);
        if (Math.abs(a[3] - c[3]) > 0.06 || a[1] !== c[1]) fail('the pages differ');
        await snap('onlooker', two);
      }
      const before = (await gun(look))[2];
      await mouse(page, 'mousePressed', { button: 'left', buttons: 1, clickCount: 1 });
      await Bun.sleep(600);
      await snap('onlooker-fire', two);
      await mouse(page, 'mouseReleased', { button: 'left', buttons: 0 });
      await Bun.sleep(500);
      const after = (await gun(look))[2];
      say('the belt in the other page:', before, '->', after, 'and here', (await gun(ask))[2]);
      if (after >= before) fail('the other page saw no fire');
      await press('KeyF');
      await Bun.sleep(900);
      await snap('left');
      if ((await gun(look))[1] !== 0) fail('she still has it there');
      await look(`player.place(module("works").pieces[${POST}.id].pose() * Vector3(0, 0.05, 0.3), ${yaw})`);
      await look('player.set("pitch", -0.25)');
      await Bun.sleep(900);
      await press('KeyF', two);
      await Bun.sleep(1500);
      say('Bruno has it:', JSON.stringify(await gun(look)), 'Anna sees', JSON.stringify(await gun(ask)));
      if (!(await gun(look))[0]) fail('Bruno has no gun');
    } else {
      await press('KeyF');
      await Bun.sleep(900);
      await snap('left');
      say('she left it:', JSON.stringify(await gun(ask)), 'on foot', await ask('player.on_foot()'));
      if ((await ask('player.on_foot()')) !== 'true') fail('she is not on her feet');
    }
  } finally {
    const faults = [page, two].filter(Boolean).flatMap((p) => p.log.filter(([k, t]) => /SCRIPT ERROR|USER ERROR|at: .*nest/.test(t)).map(([, t]) => t));
    for (const t of new Set(faults)) { fail(t); }
    two?.close(); page?.close();
    server.stop?.(true);
    await down();
    const logs = join(data, 'logs'), lines = existsSync(logs) ? readdirSync(logs).filter((f) => f.endsWith('.txt')).flatMap((f) => readFileSync(join(logs, f), 'utf8').split('\n')) : [];
    for (const l of lines.filter((l) => /nsv/.test(l))) say(l);
    if (+o.fight && !lines.some((l) => /KILL/.test(l) && /nsv/.test(l))) fail('the gun killed nothing');
    rmSync(data, { recursive: true, force: true });
  }
}
await run().catch((e) => { fail(e.stack ?? e); writeFileSync(join(o.out, 'page.log'), (page?.log ?? []).map((l) => l.join(' ')).join('\n')); });
say(bad ? `${bad} faults` : 'good');
process.exit(bad ? 1 : 0);
