#!/usr/bin/env bun
// Pictures of the web build from given points, for the comparison with photos and for the changelog. The street harness calls it.
//   views.mjs --profile <dir of agent_queue.py> [--tiles <dir>] [--live <address>] [--weather overcast] <plan.json> <directory>
// With both --live and --tiles the published page comes through a server of this computer that puts the files of <dir> (web/public of
// kalkune-16 with detail.json, detail/, water/) in the place of its own: new tiles need no build of the game and no upload.
// plan: [{ name, x, z, yaw, pitch, fov, up }]   `up`: m over the ground (1.63), hour and weather are the same for all: 13:00, overcast
// It writes <name>.webp and fails when a tile does not load, the console has an error or the driver refused a call.
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { refused } from './picture.mjs';

/** The published page `live`, with the tiles and their catalogs from `dir`. */
function mirror(live, dir) {
  const { host } = JSON.parse(readFileSync(join(ROOT, 'web/tiles.json'), 'utf8'));
  return Bun.serve({
    port: 0, hostname: '127.0.0.1', idleTimeout: 120,
    async fetch(req) {
      const { pathname } = new URL(req.url), town = pathname.startsWith('/town/');
      const name = /^\/town\/files\/((?:d|n|w)_[\d_]+)\.\w+\.glb$/.exec(pathname)?.[1], own = join(dir, name ? `${name[0] === 'w' ? 'water' : 'detail'}/${name}.glb` : pathname.replace(/^\/models\//, ''));
      if ((name || /^\/models\/(detail|water)\.json$/.test(pathname)) && existsSync(own)) return new Response(Bun.file(own));
      const from = town ? host + pathname.slice(5) : new URL(pathname.slice(1), live).href;
      const r = await fetch(from);
      return new Response(r.body, { status: r.status, headers: { 'content-type': r.headers.get('content-type') ?? 'application/octet-stream' } });
    },
  });
}

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), EYE = 1.63;
const { values: o, positionals: [plan, dir] } = parseArgs({ allowPositionals: true, options: { profile: { type: 'string', default: process.env.AQ_PROFILE }, tiles: { type: 'string' }, live: { type: 'string' }, weather: { type: 'string', default: 'overcast' } } });
const views = JSON.parse(readFileSync(plan, 'utf8')), server = o.live ? o.tiles && mirror(o.live, o.tiles) : serve(join(ROOT, 'build/web'), o), here = server ? `http://127.0.0.1:${server.port}/` : o.live;
mkdirSync(dir, { recursive: true });
// a server that does not exist: nobody joins the game of the players
const page = await open(`${here}?debug&server=ws://127.0.0.1:9${server && o.tiles ? `&tiles=${here}town` : ''}`, { profile: o.profile });
const bad = [];
try {
  await page.until(() => page.eval('!!window.kalkune?.town && !!window.k16'), 900000);      // a Mac of GitHub needs minutes for it
  const run = (code) => page.eval(`k16(${JSON.stringify(code)})`);
  await page.until(() => page.log.some(([, text]) => /site: ready/.test(text)), 900000);
  await run(`module("environment").set_env({"hour":13.0,"rate":0.0,"weather":"${o.weather}"}, true, false)`);
  // the hud is a node with a layer, the hands hang on the camera: the nodes of the modules alone hide neither; the weapons show the hands again in their next frame
  for (const code of ['module("hud").get("_layer").set("visible", false)', 'module("menu").set("visible", false)', 'module("weapons").set_process(false)', 'module("weapons").get("hands").set("visible", false)']) await run(code);
  for (const v of views) {
    const ask = { do: 'view', x: v.x, z: v.z, yaw: v.yaw, pitch: v.pitch ?? 0, up: v.up ?? EYE };
    try {
      await page.town(ask);
      // the first time the ground is not there: the camera stands at the height 0 until the tile is loaded
      await page.until(async () => { const s = await page.town(ask); return s.ready && s.ground !== null; }, 45000).catch(() => bad.push(`${v.name}: the tiles are not complete after 45 s`));
      await run(`player.camera.set("fov", ${v.fov ?? 70}.0)`.replace(/(\.\d+)\.0\)/, '$1)'));
      await Bun.sleep(1200);      // the lamps, the grass and the programs of new things
      await Bun.write(join(dir, `${v.name}.webp`), Buffer.from((await page.send('Page.captureScreenshot', { format: 'webp', quality: 80 })).data, 'base64'));
    } catch (e) { bad.push(`${v.name}: ${e.message.slice(0, 200)}`); }
  }
  bad.push(...refused(page).slice(0, 3).map(([, text]) => text.slice(0, 200)));
  bad.push(...new Set(page.log.filter(([kind, text]) => ['error', 'exception'].includes(kind) && !/127\.0\.0\.1:9\b/.test(text)).map(([, text]) => text.slice(0, 300))));
} finally {
  page.close();
  server?.stop(true);
}
console.log(`${views.length} views, ${bad.length} faults`);
for (const b of bad) console.log(`FAULT ${b}`);
process.exitCode = bad.length ? 1 : 0;
