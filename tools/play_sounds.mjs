#!/usr/bin/env bun
// Plays each sound of data/sfx in the real page and measures what comes out of its graph: nobody has to trust an ear.
//   play_sounds.mjs --profile <dir> --out <dir> [--web <web build>] [--binary <browser>] [--only <regular expression of titles>] [--alone = only each title, without the scenes]
// Then a walk, shots in a room, a yard and a field, a blast, rain on a roof and an evening: `played` of module audio tells what the game itself chose.
// Ends with 1 when a sound is silent, a sample is at the limit, or the page tells a fault.
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { parseArgs } from 'node:util';
import { open, serve } from './page.mjs';
import { NEW } from './places.mjs';
import { TAP } from './tap.mjs';
import { wav } from './wav.mjs';

const { values: o } = parseArgs({ options: { profile: { type: 'string' }, out: { type: 'string' }, web: { type: 'string', default: 'build/web' }, binary: { type: 'string' }, alone: { type: 'boolean' }, only: { type: 'string', default: '' } } });
const made = Object.keys(await Bun.file(join(import.meta.dir, 'world_sounds/sources.json')).json()).map((n) => n.replace(/(_\d+)?\.ogg$/, ''));
const mix = await Bun.file(join(import.meta.dir, '../game/audio/mix.json')).json(), titles = [...new Set(made)].filter((t) => mix.mix[t] && new RegExp(o.only).test(t));
mkdirSync(o.out, { recursive: true });
const server = serve(o.web), page = await open('about:blank', { profile: o.profile, ...(o.binary && { binary: o.binary }) });
const peak = (x) => x.reduce((m, v) => Math.max(m, Math.abs(v)), 0), db = (v) => 20 * Math.log10(Math.max(v, 1e-9));
const gd = (code) => page.eval(`k16(${JSON.stringify(code)})`), faults = [];
const heard = async () => (await page.eval('TAP.stop()')).map(([rate, text]) => {
  const b = Buffer.from(text, 'base64'), f = new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length));
  return [rate, [0, 1].map((k) => Float32Array.from({ length: f.length / 2 }, (_, i) => f[2 * i + k]))];
}).sort((a, b) => peak(b[1][0]) - peak(a[1][0]))[0];      // the first page has a context of its own
/** The loudest 0.4 s, without a weighting. */
const loud = (x, rate) => { const n = Math.round(0.4 * rate); let s = 0, most = 0; for (let i = 0; i < x.length; i++) { s += x[i] ** 2; if (i >= n) s -= x[i - n] ** 2; most = Math.max(most, s); } return 10 * Math.log10(most / n + 1e-18); };
async function record(name, act, seconds) {
  await page.eval('TAP.start()');
  await Bun.sleep(60);
  await act();
  await Bun.sleep(seconds * 1000);
  const [rate, sides] = await heard(), top = Math.max(...sides.map(peak));
  await Bun.write(join(o.out, `${name}.wav`), wav(rate, sides));
  return { loud: Math.max(...sides.map((x) => loud(x, rate))), peak: db(top) };
}
try {
  await page.send('Page.addScriptToEvaluateOnNewDocument', { source: TAP });
  await page.send('Page.navigate', { url: NEW.url(server.port) });
  await page.until(() => NEW.ready(page), 600000);
  await page.key('KeyT', true);
  await page.key('KeyT', false);
  await gd('module("audio").load_siege()');
  await page.until(async () => await gd('module("audio").state().waiting') === '0', 120000);
  const loaded = +await gd('module("audio").state().loaded');
  console.log(`${loaded} of ${Object.keys(mix.mix).length} sounds are loaded`);
  if (loaded !== Object.keys(mix.mix).length) faults.push('a sound did not load');
  const memory = async (when) => console.log(`${when}: the page`, await gd('module("audio").state().page'));      // `files`, `decoded` = bytes
  await memory('after the load');
  // the scenes first: then the game chooses by itself
  const scenes = {
    'yard': [[24, -0.93, -9], Math.PI], 'room': [[0.7, 0.03, 5], 3.6], 'field': [[200, 2, 260], 0],
  };
  for (const [name, [at, yaw]] of o.alone ? [] : Object.entries(scenes)) {
    await NEW.go(page, [14, at, yaw, 0]);
    await Bun.sleep(2500);
    for (const [gun, w] of [['ak74m', 1], ['akm', 17], ['mosin', 19], ['toz34', 20], ['ppsh', 22], ['nsv', 103]]) {
      const r = await record(`${name}-${gun}`, async () => { for (let i = 0; i < (w === 22 ? 6 : 1); i++) { await gd(`module("audio").shot(${w})`); await Bun.sleep(65); } }, 2.2);
      console.log(`shot ${name.padEnd(6)} ${gun.padEnd(6)} loud ${r.loud.toFixed(1)} peak ${r.peak.toFixed(1)}`);
    }
    console.log(name, 'answers with', await gd('module("audio").answer_of(module("audio").ears())'));
  }
  await NEW.go(page, [14, [24, -0.93, -9], Math.PI, 0]);
  if (!o.alone) await play();
  async function play() {
    for (const kind of ['rocket', 'grenade', 'gl', 'gas']) {
      const r = await record(`blast-${kind}`, () => gd(`module("audio").blast("${kind}", module("audio").ears() + Vector3(0, -1.5, -18))`), 5);
      console.log(`blast ${kind.padEnd(8)} loud ${r.loud.toFixed(1)} peak ${r.peak.toFixed(1)}`);
      await gd('module("audio").set("deaf", 0.0)');
    }
    // a walk over the yard and into the park, by the keys
    for (const [at, yaw] of [[[24, -0.93, -9], Math.PI], [[44, -0.67, 36], 3.9]]) {
      await NEW.go(page, [8, at, yaw, 0]);
      await page.key('KeyW', true);
      await Bun.sleep(4000);
      await page.key('KeyW', false);
    }
    await gd('module("environment").set_env({"hour":23.0,"rate":0.0,"weather":"rain"}, true, false)');
    await gd('player.place(Vector3(8, -2.5, 4.2), 0.0)');
    await Bun.sleep(20000);
    await gd('player.place(Vector3(0.7, 11.3, 5), 3.6)');
    await Bun.sleep(20000);
    await gd('player.place(Vector3(24, -0.93, -9), 3.14)');
    await Bun.sleep(12000);
    await gd('module("audio").ambience._train(module("audio").ears())');
    await Bun.sleep(1500);
    console.log('chosen by the game:', await gd('module("audio").played'));
  }
  // each title alone: the place is silent
  await gd('module("environment").set_env({"hour":14.0,"rate":0.0,"weather":"clear"}, true, false)');
  await gd('module("audio").ambience.set_process(false)');
  await gd('module("audio").set_process(false)');
  await page.eval('kalkune.audio.rain(0); kalkune.audio.hush(); 0');
  await Bun.sleep(4000);
  const floor = (await record('silence', () => {}, 1.5)).loud, rows = [];
  console.log(`the silent place: ${floor.toFixed(1)}`);
  for (const title of titles) {
    const at = mix.mix[title][1] ? 'module("audio").ears() + Vector3(0, 0, -1)' : 'null', loops = title.endsWith('_loop') || /^(tractor|vaz|uaz|gaz)_(idle|low|high|horn)$/.test(title);
    const r = await record(title, async () => {
      if (loops) await gd(`module("audio").set_meta("v", module("audio").voice("${title}", ${at}, {"loop": true}))`); else await gd(`module("audio").play("${title}", ${at})`);
    }, loops ? 1.3 : 1.1);
    if (loops) await gd('module("audio").get_meta("v").stop(0.05)');
    rows.push([title, r]);
    if (r.loud < Math.max(-70, floor + 6)) faults.push(`${title} is silent: ${r.loud.toFixed(1)}`);
    if (r.peak > -0.05) faults.push(`${title} reaches the limit: ${r.peak.toFixed(2)}`);
  }
  await memory('after all titles');
  for (const [title, r] of rows) console.log(`${title.padEnd(24)} loud ${r.loud.toFixed(1).padStart(6)} peak ${r.peak.toFixed(1).padStart(6)}`);
  for (const [kind, text] of page.log) if (['error', 'exception'].includes(kind) && !/ASTC|_get_gl_image|127\.0\.0\.1:9|WebSocket|programs\.bin/.test(text)) faults.push(`${kind}: ${text.slice(0, 200)}`);
} finally { page.close(); server.stop(); }
console.log(faults.length ? `FAULTS\n${[...new Set(faults)].join('\n')}` : `all ${titles.length} sounds are heard, no fault`);
process.exit(faults.length ? 1 : 0);
