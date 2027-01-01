#!/usr/bin/env bun
// The vehicles that stand about in the land, with two pages on a private server and real keys: LOOK at the pictures in --out.
//   fleet_views.mjs --server <dir of the server repository> --binary <k16-server> --profile <dir> [--at "x,z;x,z"] [--out build/fleet_views]
// At each place Anna gets in with the use key, drives 6 s with the key W, and gets out; Boris stands beside it and sees it. Pictures of each place: <n>-stands (Boris, before), <n>-drives (Boris),
// <n>-cabin and <n>-behind (Anna).
import { spawn } from 'node:child_process';
import { mkdirSync, openSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, binary: { type: 'string' }, profile: { type: 'string' }, root: { type: 'string', default: join(ROOT, 'build/web') }, out: { type: 'string', default: join(ROOT, 'build/fleet_views') },
  at: { type: 'string', default: '-2108.92,642.72;-2159.85,638.94;-1312,68.8;-941.1,1103' }, hour: { type: 'string', default: '13' } } });
const PORT = 5217, WS = 'ws://127.0.0.1:9227/ws', pages = [];
mkdirSync(o.out, { recursive: true });
let bad = 0;
const check = (ok, what) => { console.log(`${ok ? 'ok   ' : 'WRONG'} ${what}`); if (!ok) bad++; };

async function player(name, size) {
  const page = await open(`http://127.0.0.1:${PORT}/?debug&join=${name}&server=${WS}`, { profile: join(o.profile, name), size });
  pages.push(page);
  const ask = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  const p = { page, ask, name,
    press: async (code, ms = 70) => { await page.key(code, true); await Bun.sleep(ms); await page.key(code, false); },
    shot: (file) => page.shot(join(o.out, `${file}.png`)),
    list: async () => JSON.parse(await ask('module("vehicles").probe({})')),
    async stand(at, to) {
      const [dx, dy, dz] = [to[0] - at[0], to[1] - at[1] - 1.6, to[2] - at[2]];
      await ask(`player.place(Vector3(${at}), ${Math.atan2(-dx, -dz)})`);
      await ask(`player.set("pitch", ${Math.atan2(dy, Math.hypot(dx, dz))})`);
    },
    ground: async (x, z, y) => Number(await ask(`module("vehicles").ground_at(${x}, ${z}, ${y + 3})`)) };
  await page.until(() => page.log.some(([, t]) => /site: ready/.test(t)), 300000).catch(async (fault) => { await p.shot(`${name}-never-ready`); throw new Error(`${name}: ${fault.message}; ${JSON.stringify([...page.net?.values?.() ?? []].filter((r) => !r.end).slice(0, 9))}`); });
  console.log(`     ${name}: ready after ${(performance.now() / 1000).toFixed(0)} s`);
  await page.until(async () => (await ask('module("net").mode')) === 'play' && Number(await ask('module("net").my_id')) > 0, 120000);
  await page.click();
  return p;
}

const near = (list, x, z) => list.find((v) => Math.hypot(v.at[0] - x, v.at[2] - z) < 2);

async function visit(n, [x, z], a, b) {
  for (const p of [a, b]) { await p.ask('player.set("flies", true)'); await p.ask(`player.place(Vector3(${x + 6}, 30, ${z + 6}), 0.0)`); }
  let v;
  for (const p of [a, b]) await p.page.until(async () => (await p.ask(`module("territory").ready_at(${x}, ${z})`)) === 'true' && !!(v = near((await p.list()).list, x, z)), 120000).catch(() => {});
  if (!v) return check(false, `place ${n}: no vehicle`);
  const side = (right, back, up) => { const c = Math.cos(v.yaw), s = Math.sin(v.yaw); return [v.at[0] + right * c + back * s, v.at[1] + up, v.at[2] - right * s + back * c]; };
  const put = async (p, right, back, high) => { const at = side(right, back, 0); at[1] = await p.ground(at[0], at[2], v.at[1]) + 0.1; await p.ask('player.set("flies", false)'); await p.stand(at, side(0, 0, high)); };
  await put(a, -2.4, 0.2, 1.0);
  await put(b, 4.2, -4.4, 0.9);
  await Bun.sleep(4000);
  for (const p of [a, b]) await p.ask(`module("environment").set_env({"hour":${o.hour}.0,"rate":0.0,"weather":"clear"}, true, false)`);
  await Bun.sleep(2000);
  await b.shot(`${n}-stands`);
  await a.press('KeyF');
  await Bun.sleep(500);
  await a.press('Digit1');
  await Bun.sleep(2500);
  const { seat } = await a.list();
  check(seat.s === 0, `place ${n}: kind ${v.kind}, Anna sits at the wheel (${JSON.stringify(seat)})`);
  await a.shot(`${n}-cabin`);
  await a.page.key('KeyW', true);
  await Bun.sleep(2500);
  await b.shot(`${n}-drives`);
  await a.press('KeyV');
  await Bun.sleep(1800);
  await a.shot(`${n}-behind`);
  await Bun.sleep(1500);
  await a.page.key('KeyW', false);
  const own = (await a.list()).list.find((w) => w.c === v.c), seen = (await b.list()).list.find((w) => w.c === v.c);
  const way = (w) => w ? Math.hypot(w.at[0] - v.at[0], w.at[2] - v.at[2]) : 0;
  check(way(own) > 6 && way(seen) > 6 && seen.seats[0] > 0, `place ${n}: it went ${way(own).toFixed(1)} m, Boris sees ${way(seen).toFixed(1)} m and player ${seen?.seats[0]} in it, ${own?.kmh} km/h`);
  await Bun.sleep(2000);
  await a.press('KeyF');
  await Bun.sleep(1500);
}

const site = serve(o.root, { port: PORT });
const server = spawn(resolve(o.binary), [], { cwd: resolve(o.server), stdio: ['ignore', openSync(join(o.out, 'server.log'), 'w'), openSync(join(o.out, 'server.err'), 'w')], env: { ...process.env, K16_ADDR: '127.0.0.1:9227', K16_ORIGINS: `http://127.0.0.1:${PORT}`,
  K16_COMMANDER_MODEL: 'off', K16_AI_DIRECTOR_MODEL: 'off', K16_HORDE: '0', K16_DATA_DIR: '', ANTHROPIC_API_KEY: '' } });
try {
  await Bun.sleep(3000);
  const a = await player('Anna', [1280, 720]), b = await player('Boris', [1280, 720]);
  for (const [n, place] of o.at.split(';').entries()) await visit(n + 1, place.split(',').map(Number), a, b);
} finally {
  for (const p of pages) await p.close?.();
  server.kill();
  site.stop(true);
}
console.log(bad ? `${bad} WRONG` : 'all right');
process.exit(bad ? 1 : 0);
