#!/usr/bin/env bun
// The professions (#311) with real keys: a game without a page (Anna) on a private server of this computer takes each profession and uses its tool. A second player (Boris), only a link
// without a picture, hears all of it, and uses his own tools before Anna: her pictures show what the others see.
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
rmSync(join(o.out, 'data'), { recursive: true, force: true });
mkdirSync(join(o.out, 'data'), { recursive: true });
const CACHE = 'godot/app_userdata/Kalkune/shader_cache', known = join(homedir(), '.local/share', CACHE);
const srv = spawn(resolve(o.binary), [], { stdio: ['ignore', 'ignore', 'inherit'], env: { PATH: process.env.PATH, HOME: process.env.HOME, K16_ADDR: `127.0.0.1:${o.port}`, K16_FRONT: '1', K16_ORIGINS: 'http://127.0.0.1:5173,app://io.github.edgarmeinart.kalkune', K16_AI_DIRECTOR_MODEL: 'off', K16_COMMANDER_MODEL: 'off', K16_DATA_DIR: join(o.out, 'data') } });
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
    writeFileSync(join(o.out, `${name}.log`), me.text);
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

/** The second player. He stands where `at` says and keeps each event. */
function friend(name, { v, n }) {
  const p = { at: [0, 0, 0], yaw: 0, heard: {}, last: {} };
  p.ws = new WebSocket(`ws://127.0.0.1:${o.port}/ws`, { headers: { Origin: 'http://127.0.0.1:5173' } });
  p.send = (v) => p.ws.send(JSON.stringify(v));
  p.pose = () => {
    const b = new DataView(new ArrayBuffer(18));
    b.setUint8(0, 1);
    p.at.forEach((v, i) => b.setInt32(1 + 4 * i, Math.round(v * 100), true));
    b.setInt16(13, Math.round(p.yaw * 10000), true);
    b.setUint8(17, 1);
    p.ws.send(b.buffer);
  };
  p.ready = new Promise((done) => {
    p.ws.onopen = () => p.ws.send(JSON.stringify({ t: 'join', name, look: 3, v, n }));
    p.ws.onmessage = ({ data }) => {
      if (typeof data !== 'string') return;
      const ev = JSON.parse(data);
      (p.heard[ev.t] ??= []).push(ev);
      if (ev.t === 'welcome') p.id = ev.id;
      if (ev.t === 'spawn' && ev.id === p.id) { p.timer ??= setInterval(p.pose, 100); done(); }
    };
  });
  p.take = async (j, s, at) => {
    p.at = at;
    await Bun.sleep(700);
    p.send({ t: 'job', j, s });
    await Bun.sleep(300);
  };
  p.use = async (k, at, s, more = {}) => {
    p.send({ t: 'tool', k, p: at, yaw: p.yaw, ...more });
    await Bun.sleep(s * 1000 + 300);
  };
  return p;
}

let bad = 0;
try {
  const anna = player('Anna', ['look=6']);
  const said = async (key) => {
    for (let i = 0; i < 3600 && !anna.done; i++, await Bun.sleep(200)) {
      const l = anna.lines.find((x) => key in x);
      if (l) return l[key];
    }
    throw new Error(`Anna did not say ${key}`);
  };
  const boris = friend('Boris', await said('join'));
  await boris.ready;
  // before her: a signalman works, then his detonator goes off; a feldsher of the morgue lays bait
  const stage = await said('stage'), shop = await said('shop');
  for (const [j, s] of [['feldsher', 'morgue'], ['poacher', 'hide'], ['electrician', 'line'], ['walker', 'signalman']]) {
    await boris.take(j, s, shop);
    Object.assign(boris, { at: stage.at, yaw: stage.yaw });
    await said(`wears-${j}`);
  }
  await boris.use('detonator', stage.thing, 1);
  await said('sawPut');
  boris.send({ t: 'toolfire' });
  for (let i = 0; i < 3600 && !anna.done; i++) await Bun.sleep(500);
  const check = (ok, what) => { console.log(ok ? 'ok   ' : 'WRONG', what); bad += ok ? 0 : 1; };
  const a = (key) => anna.lines.find((l) => key in l), ofAnna = (t) => (boris.heard[t] ?? []).length;
  check(a('bangs')?.bangs === 1, 'the detonator of the signalman goes off by the key');
  check(a('rattles')?.rattles === 1, 'the tin of nuts rattles once more');
  check(a('belief')?.belief >= 1, 'the commander believes the detonator');
  check(a('electrician')?.electrician[0] && !a('electrician')?.electrician[1], 'the stair hall gets dark');
  check(a('held')?.held >= 1, 'a resident hangs in the snare');
  check(a('guests')?.guests >= 1, 'residents come to the bait');
  check(a('sawBang')?.sawBang >= 1, 'Anna sees the detonator of Boris');
  const counts = Object.fromEntries(['toolwork', 'toolend', 'jobput', 'jobgone', 'jobbang', 'zheld'].map((t) => [t, ofAnna(t)]));
  check(counts.toolwork >= 5 && counts.jobput >= 5 && counts.jobbang >= 2 && counts.zheld >= 1, `Boris hears all of it: ${JSON.stringify(counts)}`);
  for (const p of [anna]) {
    const faults = p.text.split('\n').filter((l) => /^\s*(SCRIPT ERROR|ERROR):/.test(l) && !/at exit/.test(l));
    check(!faults.length, `${p.name} has no fault ${[...new Set(faults)].slice(0, 5).join(' | ')}`);
  }
} finally {
  for (const p of all) p.kill('SIGKILL');
}
process.exit(bad ? 1 : 0);
