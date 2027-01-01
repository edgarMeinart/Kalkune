#!/usr/bin/env bun
// The professions (#311) with real keys: two games without a page on a private server of this computer. Anna takes each profession and uses its tool, Boris sees it.
//   jobs_play.mjs --binary <k16-server> [--out /var/tmp/jobs-play] [--port 8951]
// It writes what each side says and the pictures of both: LOOK at them. Exit 1 when something of the list at the end is missing.
import { spawn } from 'node:child_process';
import { cpSync, existsSync, mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';
import { parseArgs } from 'node:util';

const ROOT = resolve(import.meta.dir, '..');
const { values: o } = parseArgs({ options: { binary: { type: 'string' }, out: { type: 'string', default: '/var/tmp/jobs-play' }, port: { type: 'string', default: '8951' } } });
if (!o.binary) { console.error('usage: jobs_play.mjs --binary <k16-server>'); process.exit(2); }
mkdirSync(o.out, { recursive: true });
const all = [];
const CACHE = 'godot/app_userdata/Kalkune/shader_cache', known = join(homedir(), '.local/share', CACHE);
const srv = spawn(resolve(o.binary), [], { stdio: ['ignore', 'ignore', 'inherit'], env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${o.port}`, K16_FRONT: '1', K16_ORIGINS: 'http://127.0.0.1:5173,app://io.github.edgarmeinart.kalkune', K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_LOG: 'off' } });
all.push(srv);
for (let i = 0; i < 100 && !(await fetch(`http://127.0.0.1:${o.port}/healthz`).then((r) => r.ok, () => false)); i++) await Bun.sleep(200);

function player(name, options) {
  // a new home each time, but with the programs of earlier starts: without them the first picture takes minutes
  const home = join(o.out, `home-${name}`), cache = join(home, CACHE);
  rmSync(join(home, 'godot/app_userdata/Kalkune/prefs.json'), { force: true });
  if (!existsSync(cache) && existsSync(known)) cpSync(known, cache, { recursive: true });
  const p = spawn('godot', ['--path', join(ROOT, 'game'), '--resolution', '1280x720', '--position', '5000,5000', '--disable-vsync', '--audio-driver', 'Dummy', '--script', 'res://tests/jobs_play.gd', '--', `join=${name}`, `out=${o.out}`, ...options],
    { stdio: ['ignore', 'pipe', 'pipe'], env: { ...process.env, KALKUNE_SERVER: `ws://127.0.0.1:${o.port}/ws`, XDG_DATA_HOME: home } });
  all.push(p);
  const me = { name, lines: [], text: '', done: false };
  let rest = '';
  const take = (d) => {
    me.text += d; rest += d;
    for (let cut; (cut = rest.indexOf('\n')) >= 0; rest = rest.slice(cut + 1)) {
      if (!rest.startsWith('play: ')) continue;
      const line = rest.slice(6, cut);
      console.log(name, line);
      me.lines.push(JSON.parse(line));
    }
  };
  p.stdout.on('data', (d) => take(String(d)));
  p.stderr.on('data', (d) => take(String(d)));
  p.on('exit', () => { me.done = true; writeFileSync(join(o.out, `${name}.log`), me.text); });
  return me;
}

let bad = 0;
try {
  const boris = player('Boris', ['look=3']);
  for (let i = 0; i < 2400 && !boris.lines.length; i++) await Bun.sleep(500);
  const anna = player('Anna', ['act=1', 'look=6']);
  for (let i = 0; i < 3600 && !anna.done; i++) await Bun.sleep(500);
  for (let i = 0; i < 60 && !boris.done; i++) await Bun.sleep(500);
  const check = (ok, what) => { console.log(ok ? 'ok   ' : 'WRONG', what); bad += ok ? 0 : 1; };
  const a = (key) => anna.lines.find((l) => key in l), saw = boris.lines.find((l) => l.saw)?.saw ?? {};
  check(a('bangs')?.bangs === 1, 'the detonator of the signalman goes off by the key');
  check(a('electrician')?.electrician[0] && !a('electrician')?.electrician[1], 'the stair hall gets dark');
  check(a('held')?.held >= 1, 'a resident hangs in the snare');
  check(a('guests')?.guests >= 1, 'residents come to the bait');
  check(saw.toolwork >= 4 && saw.jobput >= 4 && saw.jobbang >= 1 && saw.zheld >= 1, `Boris saw all of it: ${JSON.stringify(Object.fromEntries(Object.entries(saw).filter(([k]) => /job|tool|zheld/.test(k))))}`);
  for (const p of [anna, boris]) {
    const faults = p.text.split('\n').filter((l) => /^\s*(SCRIPT ERROR|ERROR):/.test(l));
    check(!faults.length, `${p.name} has no fault ${[...new Set(faults)].slice(0, 5).join(' | ')}`);
  }
} finally {
  for (const p of all) p.kill('SIGKILL');
}
process.exit(bad ? 1 : 0);
