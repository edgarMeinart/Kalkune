#!/usr/bin/env bun
// Records what a player hears at the same places in this game and in the old one, and measures it: nobody has to trust an ear.
//   hear.mjs --profile <dir of agent_queue.py> --out <dir> [--old <web/dist of the old game>] [--was <another web build>] [--now <web build>] [--only yard]
//   hear.mjs --out <dir> --app      the app (the game without a page): no browser; Godot records its own output (game/tests/hear_app.gd)
// One game takes about 6 minutes; a run adds its games to heard.json in <dir>. --binary: another browser; --port: of the page.
// With the app, the last lines compare its echo with that of the page: a page of heard.json (now, else old), and `math`: the click through
// the impulse response of web/src/audio.js, computed here. The limits of issue #276: 20 % of the seconds for 60 dB, no lines.
// A click is served in place of two sounds: its answer is the sound of the place. The sounds of the ambience are silent then.
// For each place: the seconds for 60 dB by octaves, the level of the echo against the direct sound, the lines in the tail (echo.mjs), the
// levels of real sounds. It also asks both games at the same points whether they are indoors.
// --ambience: with all sounds, 20 s of each place without an event: the levels by octaves.
import { mkdirSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { parseArgs } from 'node:util';
import { PLACES as RESPONSES, REVERB, impulse } from '../web/src/audio.js';
import { bandDecay, level, lines, octave } from './echo.mjs';
import { open, serve } from './page.mjs';
import { NEW, OLD } from './places.mjs';
import { TAP } from './tap.mjs';
import { readWav, wav } from './wav.mjs';

const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string' }, old: { type: 'string' }, was: { type: 'string' }, now: { type: 'string' }, only: { type: 'string', multiple: true, default: [] }, app: { type: 'boolean' }, points: { type: 'string', default: '3000' }, binary: { type: 'string' }, port: { type: 'string', default: '0' }, ambience: { type: 'boolean' } } });
const SILENT = /^(wind|shore|stream|traffic|car_pass|bird_|owl|dog_far|flat_|rain_loop|under_loop|z_horde)/, CLICKS = /^(body_fall|rocket_glance)/;
const CLICK = 0.25, SECONDS = 3.4, BANDS = [250, 500, 1000, 2000, 4000];
// the feet, yaw; `car` = in the seat of the driver; `dives` = the game takes the ears as under water; `late` = s after the first sound: the last single reflection is over
const PLACES = {
  yard: { at: [24, -0.93, -9], yaw: Math.PI, late: 0.45 }, street: { at: [-1993.5, -20, -1019], yaw: 0.785, late: 0.45 }, park: { at: [44, -0.67, 36], yaw: 3.9, late: 0.45 },
  hall: { at: [8, 2.88, 4.2], yaw: 0, late: 0.05 }, flat: { at: [0.7, 0.03, 5], yaw: 3.6, late: 0.05 }, basement: { at: [8, -2.5, 4.2], yaw: 0, late: 0.05 },
  car: { at: [24, -0.93, -9], yaw: 0, late: 0.45, car: true }, water: { at: [24, -0.93, -9], yaw: Math.PI, late: 0.45, dives: true },
};
const AMBIENCE = {
  'yard noon': [12, [24, -0.93, -9], Math.PI, 0], 'yard night': [23, [24, -0.93, -9], Math.PI, 0], 'park noon': [12, [44, -0.67, 36], 3.9, 0], 'hall evening': [20, [8, 2.88, 4.2], 0, 0],
  'pond noon': [12, [29.5, -1.37, -17], 0, 0], 'street noon': [12, [-1993.5, -20, -1019], 0.785, 0],
};
// [name, sound, [right, up, back] m from the ears or null = an own sound]
const EVENTS = [['click own', 'body_fall', null], ['click 5 m', 'rocket_glance', [0, 0, -5]], ['click 30 m', 'rocket_glance', [0, 3, -30]], ['click 100 m', 'rocket_glance', [0, 30, -95]],
  ['shot', 'ak', null], ['shot 40 m', 'ak_mid', [28, 4, -28]], ['step', 'step_concrete', null], ['door', 'door_open', [2, 0, -3]], ['voice', 'call_shout_m', [-6, 0, -8]], ['car', 'car_idle', [3, -1, -5]]];


const click = wav(44100, [Float32Array.from({ length: 4410 }, (_, i) => i === 10 ? CLICK : 0)]), silence = wav(44100, [new Float32Array(44100)]);
const other = (name) => SILENT.test(name) ? silence : CLICKS.test(name) ? click : null;

/** The page with other sounds: files of the old game, a pack more in the new one. Each take is the first one. */
async function withClicks(root) {
  if (o.ambience) return serve(root, { port: +o.port });
  const inner = serve(root), at = `http://127.0.0.1:${inner.port}`, get = async (p) => fetch(at + p), packs = await get('/models/sfx/packs.json');
  const list = packs.ok ? await packs.json() : null, first = (name) => name.replace(/_\d+\.ogg$/, '_1.ogg');
  if (list) {
    const own = list.packs.length;
    list.packs.push('click.bin', 'silence.bin');
    const files = {};
    for (const [name, where] of Object.entries(list.files)) files[name] = other(name) === click ? [own, 0, click.length] : other(name) ? [own + 1, 0, silence.length] : list.files[first(name)] ?? where;
    list.files = files;
  }
  const server = Bun.serve({
    port: +o.port, hostname: '127.0.0.1', idleTimeout: 120,
    fetch(req) {
      const path = decodeURIComponent(new URL(req.url).pathname), name = path.split('/').pop();
      if (list && name === 'packs.json') return Response.json(list);
      if (name === 'click.bin') return new Response(click);
      if (name === 'silence.bin') return new Response(silence);
      if (path.includes('/sfx/') && name.endsWith('.ogg')) return other(name) ? new Response(other(name)) : get(path.replace(name, first(name))).then((r) => r.ok ? r : get(path));
      return get(path);
    },
  });
  return { port: server.port, stop() { server.stop(true); inner.stop(true); } };
}

const gd = (p, code) => p.eval(`k16(${JSON.stringify(code)})`);
const port = {
  ...NEW,
  async late(p) { await gd(p, 'module("audio").load_siege()'); await p.until(async () => await gd(p, 'module("audio").state().waiting') === '0'); },
  async go(p, w) {
    await NEW.go(p, [12, w.at, w.yaw, 0]);
    if (w.car) await gd(p, 'module("vehicles").seats.sit(0, 0)');
    if (w.dives) { await Bun.sleep(1000); await gd(p, 'module("audio").set("_inside_at", 1e9)'); await gd(p, 'module("audio").submerge(true)'); }
  },
  async leave(p) { await gd(p, 'module("vehicles").seats.leave()'); },
  ears: async (p) => JSON.parse((await gd(p, 'module("audio").ears()')).replace('(', '[').replace(')', ']')),
  place: async (p) => await gd(p, 'module("audio").place') + (await gd(p, 'module("audio").submerged') === 'true' ? ' water' : ''),
  play: (p, title, at) => gd(p, title === 'car_idle' ? `module("audio").loop("${title}", Vector3(${at}))` : `module("audio").play("${title}", ${at ? `Vector3(${at})` : 'null'})`),
  // a build before kalkune.audio had the voices in the game
  hush: (p) => p.eval(`if (kalkune.audio) kalkune.audio.hush(); else for (let i = +k16('module("audio")._voices.size()') - 1; i >= 0; i--) if (k16('module("audio")._voices[' + i + '].title') === 'car_idle') k16('module("audio")._voices[' + i + '].stop()'); 0`),
  indoors: (p, points) => p.eval(`${JSON.stringify(points)}.map((q) => k16('module("audio").indoors(Vector3(' + q + '))') === 'true')`),
};
const before = {
  ...OLD,
  async late(p) { await p.eval('k16.audio.loadSiege().then(() => 0)'); await p.until(() => p.eval(`k16.audio.has('call_shout_m') && k16.audio.has('car_idle')`)); },
  async go(p, w) {
    await OLD.go(p, [12, w.at, w.yaw, 0]);
    if (w.car) await p.eval('k16.vehicles.sit(0, 0); 0');
    if (w.dives) { await Bun.sleep(1000); await p.eval('k16.audio.submerge(true); k16.audio.submerge = () => {}; 0'); }
  },
  async leave(p) { await p.eval('k16.vehicles.leave(); 0'); },
  ears: (p) => p.eval('k16.state().eye'),
  place: (p) => p.eval('k16.audio.state().place + (k16.audio.state().submerged ? " water" : "")'),
  play: (p, title, at) => p.eval(`{ const at = ${at ? `new k16.THREE.Vector3(${at})` : 'null'}; ${title === 'car_idle' ? `window.LOOP = k16.audio.loop('${title}', at)` : `k16.audio.play('${title}', at)`}; 0 }`),
  hush: (p) => p.eval('LOOP.stop(); 0'),
  indoors: (p, points) => p.eval(`${JSON.stringify(points)}.map(([x, y, z]) => k16.audio.indoors(new k16.THREE.Vector3(x, y, z)))`),
};

/** What one record says. */
function measure(rate, [l, r], late, isClick) {
  const peak = l.reduce((m, v, i) => Math.max(m, Math.abs(v), Math.abs(r[i])), 0), from = l.findIndex((v, i) => Math.max(Math.abs(v), Math.abs(r[i])) > peak / 30);
  if (peak < 1e-5) return { silent: true };
  const cut = (a, b) => [l.subarray(from + a * rate, from + b * rate), r.subarray(from + a * rate, from + b * rate)], power = (parts) => parts.reduce((s, x) => s + 10 ** (level(x) / 10) * x.length, 0);
  const out = { peak: 20 * Math.log10(peak), level: 10 * Math.log10(power(cut(0, 2.8)) / rate / 2) };
  if (!isClick) return out;
  const tail = cut(late, 3)[0];
  return { ...out, wet: 10 * Math.log10(power(cut(0.004, 3)) / power(cut(0, 0.004))), rt60: BANDS.map((hz) => bandDecay(tail, rate, hz)), lines: lines(tail.subarray(0, 0.45 * rate), rate) };
}

mkdirSync(o.out, { recursive: true });
const random = (() => { let s = 7; return () => (s = (s * 16807) % 2147483647) / 2147483647; })();
const near = (x, z, y0, y1, n) => Array.from({ length: n }, () => [x + 200 * (random() - 0.5), y0 + (y1 - y0) * random(), z + 200 * (random() - 0.5)].map((v) => +v.toFixed(2)));
const points = { site: near(40, 0, -3, 17, +o.points), street: near(-1993, -1019, -21, -10, +o.points) }, file = Bun.file(join(o.out, 'heard.json')), { all, answers } = await file.exists() ? await file.json() : { all: {}, answers: {} };
for (const [name, game, root] of [...(o.old ? [['old', before, o.old]] : []), ...(o.was ? [['was', port, o.was]] : []), ...(o.now ? [['now', port, o.now]] : [])]) {
  const server = await withClicks(root), page = await open('about:blank', { profile: o.profile, ...(o.binary && { binary: o.binary }) });
  try {
    await page.send('Page.addScriptToEvaluateOnNewDocument', { source: TAP });
    await page.send('Page.navigate', { url: game.url(server.port) });
    await page.until(() => game.ready(page), 400000);
    await page.key('KeyT', true);
    await page.key('KeyT', false);
    await game.late(page);
    /** Both sides of what the page played since TAP.start(): the loudest of its outputs. */
    const heard = async () => (await page.eval('TAP.stop()')).map(([rate, text]) => {
      const b = Buffer.from(text, 'base64'), f = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
      return [rate, [0, 1].map((k) => Float32Array.from({ length: f.length / 2 }, (_, i) => f[2 * i + k]))];
    }).sort((a, b) => level(b[1][0]) - level(a[1][0]))[0];
    if (o.ambience) for (const [where, how] of Object.entries(AMBIENCE)) {
      await (game === port ? NEW : OLD).go(page, how);
      await Bun.sleep(where === 'yard noon' ? 40000 : 15000);      // the voices glide, the wind changes slowly
      await page.eval('TAP.start()');
      await Bun.sleep(20000);
      const [rate, sides] = await heard();
      (all[where] ??= {})[name] = { ambience: [level(sides[0]), level(sides[1]), ...[125, ...BANDS].map((hz) => level(octave(sides[0], rate, hz)))] };
      await Bun.write(join(o.out, `${where.replaceAll(' ', '-')}-${name}.wav`), wav(rate, sides));
    }
    else for (const [where, w] of Object.entries(PLACES)) {
      if (o.only.length && !o.only.includes(where)) continue;
      await game.go(page, w);
      await Bun.sleep(w.at[0] < -500 ? 12000 : 3000);
      const ears = await game.ears(page), place = await game.place(page), c = Math.cos(w.yaw), s = Math.sin(w.yaw), row = (all[where] ??= {})[name] = { place, ears };
      if (where === 'yard' || where === 'street') (answers[where === 'yard' ? 'site' : 'street'] ??= {})[name] = await game.indoors(page, points[where === 'yard' ? 'site' : 'street']);
      for (const [event, title, off] of EVENTS) {
        const at = off && [ears[0] + c * off[0] + s * off[2], ears[1] + off[1], ears[2] - s * off[0] + c * off[2]];
        await page.eval('TAP.start()');
        await Bun.sleep(60);
        await game.play(page, title, at);
        await Bun.sleep(event === 'car' ? 1500 : SECONDS * 1000);
        if (event === 'car') { await game.hush(page); await Bun.sleep(SECONDS * 1000 - 1500); }
        const [rate, sides] = await heard();
        row[event] = measure(rate, sides, w.late, event.startsWith('click'));
        await Bun.write(join(o.out, `${where}-${event.replaceAll(' ', '-')}-${name}.wav`), wav(rate, sides));
      }
      if (w.car) await game.leave(page);
      console.log(name, where, place, ears.map((v) => +v.toFixed(2)).join(' '));
    }
    for (const [kind, text] of page.log) if (['error', 'exception'].includes(kind) && !/ASTC|_get_gl_image/.test(text)) console.log(name, kind, text.slice(0, 300));
  } finally { page.close(); server.stop(); await Bun.sleep(1500); }
}
if (o.app) {
  // the places of issue #276; a car and the water need modules that the stage of hear_app.gd does not have
  const places = Object.fromEntries(Object.entries(PLACES).filter(([where, w]) => !w.car && !w.dives && (!o.only.length || o.only.includes(where)))), job = join(o.out, 'job.json');
  await Bun.write(job, JSON.stringify({ out: resolve(o.out), places, events: EVENTS, seconds: SECONDS, click: CLICK, silent: SILENT.source, clicks: CLICKS.source }));
  const run = Bun.spawn(['godot', '--headless', '--path', join(import.meta.dir, '../game'), '--script', 'res://tests/hear_app.gd', '--', resolve(job)], { stdout: 'inherit', stderr: 'inherit' });
  if (await run.exited) throw new Error('the app did not record');
  for (const [where, row] of Object.entries(await Bun.file(join(o.out, 'places.json')).json())) {
    (all[where] ??= {}).app = row;
    for (const [event] of EVENTS) row[event] = measure(...readWav(await Bun.file(join(o.out, `${where}-${event.replaceAll(' ', '-')}-app.wav`)).bytes()), PLACES[where].late, event.startsWith('click'));
    // the own click in the graph of the page: the click, and the part of it that the response of the place gives back
    const rate = readWav(await Bun.file(join(o.out, `${where}-click-own-app.wav`)).bytes())[0], place = row.place.split(' ')[0];
    const response = impulse({ sampleRate: rate, createBuffer: (n, size) => { const sides = Array.from({ length: n }, () => new Float32Array(size)); return { getChannelData: (i) => sides[i] }; } }, ...RESPONSES[place]);
    const heard = [0, 1].map((side) => Float32Array.from({ length: Math.round(SECONDS * rate) }, (_, i) => (i === 0 ? CLICK : 0) + CLICK * REVERB[place].own * (response.getChannelData(side)[i] ?? 0)));
    all[where].math = { place, 'click own': measure(rate, heard, PLACES[where].late, true) };
  }
}
await Bun.write(file, JSON.stringify({ all, answers }));
const f = (v) => v === undefined || v === null || Number.isNaN(v) ? '-' : v.toFixed(v < 10 && v > -10 ? 2 : 1);
for (const [where, games] of Object.entries(all)) {
  for (const [name, row] of Object.entries(games)) if (row.ambience) console.log(where.padEnd(13), name.padEnd(4), 'left, right, octaves from 125 Hz:', row.ambience.map(f).join(' '));
  for (const [event] of EVENTS) for (const [name, row] of Object.entries(games)) {
    const m = row[event];
    if (!m) continue;
    console.log(where.padEnd(9), event.padEnd(11), name, m.silent ? 'silent' : `level ${f(m.level)} peak ${f(m.peak)}${m.rt60 ? `  wet ${f(m.wet)}  rt60 ${m.rt60.map(f).join(' ')}  lines ${f(m.lines)}` : ''}`);
  }
}
// the echo of the app against the page
let far = false;
for (const [where, games] of Object.entries(all)) {
  const mine = games.app?.['click own'];
  if (!mine?.rt60) continue;
  for (const name of ['now', 'old', 'math']) {
    const theirs = games[name]?.['click own'];
    if (!theirs?.rt60) continue;
    const apart = mine.rt60.map((v, i) => 100 * Math.abs(v / theirs.rt60[i] - 1)), most = Math.max(...apart), ok = most <= 20 && mine.lines < 10;
    far ||= !ok;
    console.log(`echo ${where.padEnd(9)} app against ${name.padEnd(4)}: 60 dB by octaves ${apart.map((v) => v.toFixed(1)).join(' ')} % apart (limit 20), lines ${f(mine.lines)} and ${f(theirs.lines)} (limit 10), echo against the direct sound ${f(mine.wet)} and ${f(theirs.wet)} dB: ${ok ? 'ok' : 'NOT OK'}`);
  }
}
if (far) process.exitCode = 1;
for (const [area, by] of Object.entries(answers)) {
  if (!by.old) continue;
  for (const name of Object.keys(by).filter((n) => n !== 'old')) {
    const wrong = points[area].filter((_, i) => by[name][i] !== by.old[i]);
    console.log(`indoors, ${area}: ${name} differs from old at ${wrong.length} of ${points[area].length} points (${by.old.filter(Boolean).length} indoors)`, JSON.stringify(wrong.slice(0, 12)));
  }
}
