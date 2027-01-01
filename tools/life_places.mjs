#!/usr/bin/env bun
// Finds the places of the small life of the map (game/life/places.json) round each strongpoint, in a run without a page:
//   life_places.mjs [--only <sector> …] [--missing] [--tiles <dir>]      game/tests/life_survey.gd looks, this tool numbers the rows
// --missing goes on after a run that stopped. A place that is in the file keeps its number; --only makes the rows of these sectors anew. NOTES says which text lies where.
// Then copy the file to data/life.json of kalkune-16-server.
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { open } from './native.mjs';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), FILE = join(ROOT, 'game/life/places.json');
/** sector -> [the text life.<name>, its sort, its picture]. Those of `home` lie in house 16. */
const NOTES = {
  home: [['n_mother', 'letter'], ['n_diary', 'book'], ['n_yard', 'photo', 'yard'], ['n_neighbour', 'letter'], ['n_school', 'book'], ['n_keys', 'letter']],
  jubilejas: [['n_dance', 'letter']], brick: [['n_brick', 'photo', 'brick']], manor: [['n_manor', 'photo', 'manor']], tower: [['n_tower', 'book']], lake_road: [['n_cow', 'letter']], strad: [['n_dog', 'letter']],
  darza: [['n_garden', 'book']], sidings: [['n_train', 'letter']], transporta: [['n_garage', 'letter']], birk: [['n_bus', 'letter']], mill: [['n_mill', 'photo', 'mill']], sands: [['n_sands', 'letter']],
  michur: [['n_dacha', 'book']], lake: [['n_lake', 'photo', 'lake']], galdnieki: [['n_joiner', 'letter']], stables: [['n_horse', 'letter']], papushina: [['n_apiary', 'book']], zemnieku: [['n_wedding', 'letter']],
};
const { values: o } = parseArgs({ options: { only: { type: 'string', multiple: true }, tiles: { type: 'string' }, missing: { type: 'boolean' } } });
const sectors = JSON.parse(readFileSync(join(ROOT, 'data/sectors.json'))).sectors;
const old = existsSync(FILE) ? JSON.parse(readFileSync(FILE)).list : [];
if (o.missing) o.only = sectors.map((s) => s.id).filter((id) => !old.some((r) => r.s === id));
const list = old.filter((r) => o.only && !o.only.includes(r.s));
const save = () => writeFileSync(FILE, `{"list": [\n${list.sort((a, b) => a.i - b.i).map((r) => ` ${JSON.stringify(r)}`).join(',\n')}\n]}\n`);
const page = await open({ tiles: o.tiles, expected: /./ });
const settle = async (test = 'module("territory").settled()') => {
  let calm = 0;
  for (const end = Date.now() + 120000; calm < 5 && Date.now() < end; await Bun.sleep(400)) calm = (await page.k16(test)) === 'true' ? calm + 1 : 0;
  return calm > 0;
};
// (an expression of the engine has no `load`)
const survey = async (call) => {
  const text = await page.k16(`str_to_var('Resource("res://tests/life_survey.gd")').new(player.world).${call}`);
  try { return JSON.parse(text); } catch { throw new Error(`${call}: ${text}\n${page.faults.slice(-6).join('\n')}`); }
};
try {
  await page.until(() => page.k16('module("gear").land != null').then((a) => a === 'true', () => false), 600000);
  for (const line of page.faults.filter((f) => /SCRIPT|life/.test(f))) console.log(line);
  for (const [n, s] of sectors.entries()) {
    if (o.only && !o.only.includes(s.id)) continue;
    const [x, y, z] = s.sp.p;
    await page.k16(`player.place(Vector3(${x}, ${y + 1}, ${z}), 0)`);
    const good = await settle(), rows = await survey(`at(${x}, ${z}, ${n + 11}, ${s.id === 'home'})`), notes = [];
    for (const [k, [text, sort, photo]] of (NOTES[s.id] ?? []).entries()) {
      for (let t = 0; t < 6; t++) {
        const room = await survey(`room(${x}, ${z}, ${100 * n + 10 * k + t}, ${s.id === 'home'})`);
        if (!room.length) break;
        await page.k16(`player.place(Vector3(${room[0]}, ${room[1] + 0.3}, ${room[2]}), 0)`);
        await settle(`module("territory").ready_at(${room[0]}, ${room[2]}, ${room[1] + 1})`);
        await Bun.sleep(600);
        const p = await survey(`table(${room.join(', ')}, ${n + k})`);
        if (p.length && !notes.some((r) => Math.hypot(r.p[0] - p[0], r.p[2] - p[2]) < 4)) { notes.push({ k: 'note', p, yaw: 0.4 * k - 0.7, text, sort, ...(photo && { photo }) }); break; }
      }
      if (notes.at(-1)?.text !== text) {
        const bench = rows.find((r) => r.k === 'radio') ?? rows.find((r) => ['gas', 'well', 'swing'].includes(r.k)), yaw = bench?.yaw;
        if (!bench) { console.log(`${s.id}: NO PLACE for ${text}`); continue; }
        console.log(`${s.id}: no table for ${text}, it lies beside the ${bench.k}`);
        notes.push({ k: 'note', p: [+(bench.p[0] + 0.3 * Math.cos(yaw)).toFixed(2), bench.p[1], +(bench.p[2] - 0.3 * Math.sin(yaw)).toFixed(2)], yaw, text, sort, ...(photo && { photo }) });
      }
    }
    const count = {};
    // 40 numbers for each strongpoint: a new look at one of them leaves the others alone
    [...rows, ...notes].forEach((r, i) => { list.push({ i: 40 * (n + 1) + i, s: s.id, ...r }); count[r.k] = (count[r.k] ?? 0) + 1; });
    save();
    console.log(s.id, good ? '' : 'NOT SETTLED', JSON.stringify(count));
  }
  console.log(`${list.length} places`);
} catch (e) { await Bun.sleep(500); console.log('the last lines of the game:', page.log.slice(-25).map((l) => l[1]).join('\n')); throw e; } finally { await page.close(); }
