#!/usr/bin/env bun
// Two players at the vehicles that stand about in the land, on a server of this computer only.
//   fleet_play.mjs --server <dir of kalkune-16-server> --binary <k16-server> [--window "<command that gives a display>"] [--at "-2108.92,642.72;-2159.85,638.94"] [--out <dir>]
// Anna goes to each place (a tractor in a field, an old car in a yard), gets in and drives; Boris stands there and watches. Both are games without a page
// (game/tests/fleet_play.gd). With --window Anna has a picture and <out>/drive_<kind>.png shows it.
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, openSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
const { values: o } = parseArgs({ options: { server: { type: 'string' }, binary: { type: 'string' }, window: { type: 'string' }, at: { type: 'string', default: '-2108.92,642.72;-2159.85,638.94' },
  port: { type: 'string', default: '9217' }, out: { type: 'string', default: join(ROOT, 'build/fleet_play') } } });
if (!o.server || !o.binary) { console.error('use: tools/fleet_play.mjs --server <dir of kalkune-16-server> --binary <k16-server>'); process.exit(2); }
mkdirSync(o.out, { recursive: true });
const t0 = performance.now(), log = (text) => console.log(`${((performance.now() - t0) / 1000).toFixed(1).padStart(6)} s  ${text}`);
let bad = 0, up = false;
const check = (ok, what) => { log(`${ok ? 'ok   ' : 'WRONG'} ${what}`); if (!ok) bad++; };
const all = [], homes = [], people = [];
const until = async (done, s) => { for (const end = performance.now() + s * 1000; performance.now() < end; await Bun.sleep(200)) if (done()) return true; return false; };

function player(name, more, window = '') {
  const home = mkdtempSync(join(tmpdir(), 'fleet-play-'));
  homes.push(home);
  const command = [...(window ? window.split(' ') : []), 'godot', '--path', join(ROOT, 'game'), ...(window ? ['--resolution', '1280x720'] : ['--headless']), '--script', 'res://tests/fleet_play.gd', '--', `join=${name}`, `at=${o.at}`, ...more];
  const p = spawn(command[0], command.slice(1), { stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, KALKUNE_SERVER: `ws://127.0.0.1:${o.port}/ws`, XDG_DATA_HOME: home } });
  all.push(p);
  const me = { name, lines: [], text: '', done: false };
  let rest = '';
  const take = (chunk) => {
    me.text += chunk;
    rest += chunk;
    for (let cut; (cut = rest.indexOf('\n')) >= 0; rest = rest.slice(cut + 1)) {
      const line = rest.slice(0, cut);
      if (!line.startsWith('play: ')) continue;
      const row = JSON.parse(line.slice(6));
      me.lines.push(row);
      if (!('s' in row)) log(`${name}: ${line.slice(6)}`);
    }
  };
  p.stdout.on('data', (d) => take(String(d)));
  p.stderr.on('data', (d) => take(String(d)));
  p.on('exit', () => { me.done = true; });
  people.push(me);
  me.of = (key) => me.lines.filter((l) => key in l);
  return me;
}

try {
  all.push(spawn(resolve(o.binary), [], { cwd: resolve(o.server), stdio: ['ignore', openSync(join(o.out, 'server.log'), 'w'), openSync(join(o.out, 'server.err'), 'w')], env: { ...process.env, K16_ADDR: `127.0.0.1:${o.port}`, K16_ORIGINS: 'http://127.0.0.1:5173,app://io.github.edgarmeinart.kalkune',
    K16_COMMANDER_MODEL: 'off', K16_AI_DIRECTOR_MODEL: 'off', K16_HORDE: '0', K16_LOG: 'debug', K16_DATA_DIR: join(o.out, 'data'), ANTHROPIC_API_KEY: '' } }));
  check(await until(() => { fetch(`http://127.0.0.1:${o.port}/healthz`).then((r) => { up = r.ok; }, () => {}); return up; }, 20), 'a server of this computer');
  const boris = player('Boris', ['look=1']);
  check(await until(() => boris.of('welcome').length || boris.done, 600), 'Boris is in the game');
  const anna = player('Anna', o.window ? [`shot=${join(o.out, 'drive')}`] : [], o.window);
  await until(() => anna.of('finished').length || anna.done, 900);
  await Bun.sleep(2000);
  const places = o.at.split(';').length;
  check(anna.of('stands').length === places && anna.of('stands').every((l) => !l.thing && l.up > 0.9 && Math.abs(l.over) < 0.3), 'each thing of the map is a vehicle on its wheels');
  for (const d of anna.of('drove')) {
    check(d.moved > 8 && !d.broken, `Anna drove vehicle ${d.drove} of kind ${d.kind}: ${d.moved} m, ${d.top} km/h at most`);
    const seen = boris.of('driver').filter((l) => l.c === d.drove);
    check(seen.some((l) => l.driver === anna.of('welcome')[0].welcome && l.kmh > 3) && Math.max(...seen.map((l) => l.moved)) > 8, `Boris saw her drive it: ${Math.max(...seen.map((l) => l.moved))} m`);
  }
  check(anna.of('drove').length === places, `${anna.of('drove').length} of ${places} vehicles`);
  for (const p of [anna, boris]) { const f = p.text.split('\n').filter((l) => /^\s*(SCRIPT ERROR|ERROR):/.test(l)); check(f.length === 0, `no error of a script${f.length ? `: ${f[0]}` : ''}`); }
} finally {
  for (const p of all) p.kill();
  for (const p of people) writeFileSync(join(o.out, `${p.name}.log`), p.text);
  for (const home of homes) rmSync(home, { recursive: true, force: true });
}
log(bad ? `${bad} WRONG` : 'all right');
process.exit(bad ? 1 : 0);
