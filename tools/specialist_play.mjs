#!/usr/bin/env bun
// Run once per mode through agent_queue.py run chrome. Build the matching
// server with cargo build --locked --features specialists first.
// bun tools/specialist_play.mjs <server checkout> normal|unselected|preview|encounter [role [--fire]]|peer gas|jumper
import { strict as assert } from 'node:assert';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdirSync } from 'node:fs';
import { createServer } from 'node:net';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { open, serve } from './page.mjs';
import { sources } from '../web/src/specialists.js';

const [server, mode, role, fire] = process.argv.slice(2);
const profile = process.env.AQ_PROFILE;
const paired = mode === 'peer';
if (!server || !profile || !['normal', 'unselected', 'preview', 'encounter', 'peer'].includes(mode))
  throw Error('Run under agent_queue.py run chrome with server directory and normal|unselected|preview|encounter|peer');
if (paired && (!['gas', 'jumper'].includes(role) || fire)) throw Error('Expected peer gas or peer jumper');
if (!paired && role && (mode !== 'encounter' || !Object.hasOwn(sources, role))) throw Error('Expected encounter and a known role');
if (fire && (fire !== '--fire' || !['sharkhead', 'succubus'].includes(role)))
  throw Error('Use --fire with a sharkhead or succubus encounter');
const build = fileURLToPath(new URL('../build/', import.meta.url));
const enabled = paired || mode === 'preview' || mode === 'encounter';
const out = join(build, 'siege-check', paired ? join(mode, role) : role ? join(fire ? 'wounded' : 'field', role) : mode);
mkdirSync(out, { recursive: true });

const free = createServer().listen(0, '127.0.0.1');
await once(free, 'listening');
const addr = '127.0.0.1:' + free.address().port;
await new Promise(resolve => free.close(resolve));
const site = serve(join(build, mode === 'normal' ? 'web' : 'specialists'));
const origin = 'http://127.0.0.1:' + site.port;
const socket = 'ws://' + addr + '/ws';
const app = spawn(resolve(server, 'target/debug/k16-server'), [], {
  cwd: resolve(server), stdio: ['ignore', 'ignore', 'inherit'], env: {
    PATH: process.env.PATH, K16_ADDR: addr, K16_ORIGINS: origin, K16_ROOMS: '0',
    K16_SPECIALISTS: enabled ? '1' : '0', K16_SIEGE_FAST: '1',
  },
});
const started = performance.now();
const log = (...args) => console.log(mode, ((performance.now() - started) / 1000).toFixed(1), ...args);

// Pick a clear spot near the actual field arrival. The only input here
// is player placement on an isolated local page. The AI and the server
// must produce the attack, release, cloud and loss of health unaided.
async function encounter(ask, page, found, group) {
  const actor = group + '.all[' + found.get('gas') + ']';
  const clouds = group + '._specialists.clouds';
  const health = 'module("weapons").hp';
  const hp = Number(await ask(health));
  assert.ok(hp > 0);
  // A nearby walker can hit at the same time. Match the server's own
  // five-point damage event to its cloud instead of counting every HP lost.
  let release;
  const ticks = [];
  page.onText = (message, time) => {
    const event = JSON.parse(message);
    if (event.t === 'zfumes') release = time;
    if (event.t === 'hurt' && event.by === 0 && event.dmg === 5 && release !== undefined)
      ticks.push(time - release);
  };
  await approach(ask, found, group, 'gas', 2.98);
  log('approached the carrier at', await ask(actor + '.draw'), 'with', hp, 'hp');
  await page.until(async () => await ask(clouds + '.size()') === '1', 14000);
  assert.equal(Number(await ask(clouds + '[0].r')), 3.6);
  assert.ok(Number(await ask(clouds + '[0].left')) <= 5);
  await page.until(async () => Number(await ask(health)) < hp, 3200);
  log('cloud received, hp now', await ask(health));
  await Bun.sleep(510);
  await page.shot(join(out, 'fumes.png'));
  await page.until(async () => await ask(clouds + '.is_empty()') === 'true', 7000);
  delete page.onText;
  assert.ok(ticks.length && ticks[0] < 5, 'no five-point poison tick in the cloud');
  log('five-point ticks at', ticks.map(t => t.toFixed(2)), 's');
}

// Watch a particular actor in a real siege. Prefer the side farthest from
// the other attackers. A second boss in the lens can hide an entire leap.
// Physics rays pass through foliage. Sample the whole sight line up to
// the subject, including the camera but excluding the subject's own spot.
function treesInView(x, z, tx, tz) {
  const count = Math.max(1, Math.ceil(Math.hypot(tx - x, tz - z) / 4));
  return Array.from({ length: count }, (_, i) =>
    `module("plants").trees.near(${x + (tx - x) * i / count},${z + (tz - z) * i / count},4).size()`).join(' + ');
}

async function approach(ask, found, group, target, dist) {
  const num = found.get(target);
  const position = async id => (await ask(group + '.all[' + id + '].draw')).slice(1, -1).split(',').map(Number);
  const others = [];
  for (const id of JSON.parse(await ask(group + '.all.keys()'))) {
    if (id === num) continue;
    const [x, , z] = await position(id);
    others.push({ x, z, weight: id === found.get('pinhead') ? 1.95 : 1 });
  }
  const [x0, , z0] = await position(num);
  const angles = Array.from({ length: 24 }, (_, i) => {
    const yaw = Math.PI * 2 * i / 24, px = x0 + dist * Math.sin(yaw), pz = z0 + dist * Math.cos(yaw);
    return { yaw, clear: Math.min(...others.map(p => Math.hypot(p.x - px, p.z - pz) / p.weight)) };
  }).sort((a, b) => b.clear - a.clear);
  let place, fewest = Infinity;
  for (const { yaw, clear } of angles) {
    if (place && clear < 4) break;
    const [x, y, z] = await position(num);
    const px = x + dist * Math.sin(yaw), pz = z + dist * Math.cos(yaw);
    const ground = `world.ray(Vector3(${px},${y + 1},${pz}),Vector3(${px},${y - 1},${pz}),1)`;
    if (await ask(ground + '.is_empty()') !== 'false') continue;
    const py = Number(await ask(ground + '.position.y'));
    if (!Number.isFinite(py) || Math.abs(py - y) > .4) continue;
    const view = `world.ray(Vector3(${px},${py + 1},${pz}),Vector3(${x},${y + 1},${z}),1)`;
    if (await ask(view + '.is_empty()') !== 'true') continue;
    const spot = `player.place(Vector3(${px},${py + .02},${pz}),${yaw - .095})`;
    const leaves = Number(await ask(treesInView(px, pz, x, z)));
    if (leaves < fewest) {
      place = spot;
      fewest = leaves;
    }
    if (!leaves) break;
  }
  assert.ok(place, 'no clear path to ' + target);
  await ask(place);
  const pitch = { jumper: .14, frog: -.14, sharkhead: -.28, pinhead: -.03, gas: -.12 }[target] ?? -.07;
  await ask(`player.set("pitch",${pitch})`);
}

async function observe(ask, page, found, group) {
  const num = found.get(role), actor = group + '.all[' + num + ']';
  const dist = { sprinter: 24, jumper: 11, frog: 7.5, gas: 3, vomit: 12, pinhead: 14, witch: 15,
    incubus: 14, chainsawhead: 6, sharkhead: fire ? 16 : 5, succubus: fire ? 13 : 5 }[role];
  // Only keep action numbers and timings from the local test socket.
  const sent = [], events = [], frames = [], shots = new Set();
  page.onSend = (data, time) => {
    const { t, z, a } = JSON.parse(data);
    if (z === num && ['zatk', 'zhit', 'zspit'].includes(t)) sent.push({ t, a, time });
  };
  page.onText = (data, time) => {
    const { t, w, dmg, source, z, hp } = JSON.parse(data);
    if ((t === 'zhurt' || t === 'zmend') && z === num) events.push({ t, hp, source, time });
    if (['hurt', 'zfumes', 'zspawn', 'kill'].includes(t))
      events.push({ t, w, dmg, source, n: t === 'zspawn' ? z.length : undefined, time });
  };
  const once = async name => {
    if (shots.has(name)) return;
    shots.add(name);
    await page.shot(join(out, name + '.png'));
  };
  const what = { sprinter: 3, jumper: 7, frog: 7, vomit: 5, gas: 5, chainsawhead: 3, sharkhead: 3,
    succubus: 3, incubus: 6, witch: 6, pinhead: 8 }[role];
  const pattern = ['mode', 'velocity.length()', 'draw.y', 'hp', 'hop.get("t",-1.0)', 'attack.get("a",-1)',
    'attack.get("t",-1.0)', 'attack.get("hit",-1.0)', 'special', 'sees', 'draw.distance_to(player.position)'];
  const query = '[' + pattern.map(p => actor + '.' + p).join(',') + ']';
  const roster = () => ask(group + '.state.total').then(Number);
  const scheduled = await roster();
  await approach(ask, found, group, role, dist);
  log('approached', role, 'at', dist, 'm', num);
  const most = Number(await ask(actor + '.most'));
  const weapon = 'module("weapons")';
  // This browser has no pointer lock. Use the same trigger and projectile
  // as the player. The server must report real damage before we count it.
  if (fire) {
    await ask(weapon + '.set("always_active",true)');
    await ask(weapon + '.hold_aim(true)');
  }
  const start = performance.now();
  let last = -1, rounds = 0;
  let first = Infinity, motor = null, landed = false;
  while (performance.now() - start < 21000) {
    const time = (performance.now() - start) / 1000;
    const [mode, speed, height, hp, hop, attack, clock, hit, special, sees, distance] = JSON.parse(await ask(query));
    frames.push({ time, mode, speed, height, hp, hop, attack, clock, hit, special, sees, distance });
    if (role === 'chainsawhead' && !motor && await ask(group + '._specialists._saw != null') === 'true')
      motor = await ask(group + '._specialists._saw.title');
    const active = role === 'pinhead' ? mode === 9 : role === 'sprinter' ? speed > 6.1 : what === 7 ? hop > 0 : attack === what;
    if (fire) {
      const threshold = role === 'sharkhead' ? most / 2 : most - 1;
      const wounded = events.some(e => e.t === 'zhurt' && e.hp <= threshold);
      const ability = role === 'sharkhead' ? speed > 5.9 && hp <= threshold :
        events.some(e => e.t === 'zmend' && e.source === num);
      if (wounded && ability) first = Math.min(first, time);
      if (!wounded && hp > threshold && distance > 2 && time > .43 && time - last > .22 && rounds < 18) {
        const to = '(' + actor + '.body.joint("spine_03")-' + weapon + '.view.origin)';
        const [x, y, z] = (await ask(to)).slice(1, -1).split(',').map(Number);
        await ask(`player.set("yaw",${Math.atan2(-x, -z)})`);
        await ask(`player.set("pitch",${Math.atan2(y, Math.hypot(x, z))})`);
        await Bun.sleep(46);
        await ask(weapon + '.trigger(true)');
        await ask(weapon + '.trigger(false)');
        last = time;
        rounds++;
        await once('aim');
      }
    } else if (active) first = Math.min(first, time);
    // A PNG readback can take nearly as long as a whole hop. Keep the
    // camera free for the apex once the actor starts to leave the ground.
    if (!shots.size && hop < 0) await once('view');
    if (hop > .46 && hop < .8) await once('sky');
    if (hop < 0 && shots.has('sky') && !landed) {
      landed = true;
      await ask('player.set("pitch",' + (role === 'frog' ? -.44 : -.16) + ')');
    }
    if (attack >= 0) await once(clock < .72 * hit ? 'windup' : 'contact');
    if (attack >= 0 && clock >= hit * .94 && hit > 0) await once('impact');
    if (speed > 6.1) await once('fast');
    if (role === 'pinhead' && mode === 11) await once('recoil');
    if (fire && time >= first) await once('skill');
    if (time - first > (fire ? 1.3 : 3.1)) break;
    await Bun.sleep(16);
  }
  delete page.onText;
  delete page.onSend;
  const peak = Math.max(...frames.map(f => f.speed)), rise = Math.max(...frames.map(f => f.height)) - frames[0].height;
  const nearest = Math.min(...frames.map(f => f.distance));
  log('end', role, 'peak', peak.toFixed(2), 'm/s, rise', rise.toFixed(2), 'm, closest', nearest.toFixed(2), 'm', [...shots].join(' '));
  log('actions', sent.map(e => e.t + '/' + (e.a ?? '')).join(' '));
  log('received', events.filter(e => e.t !== 'zspawn' || e.n > 1).slice(0, 8).map(e => e.t + '/' + (e.dmg ?? e.hp ?? e.n ?? '')).join(' '));
  const total = await roster();
  log('wave', scheduled, 'to', total);
  await Bun.write(join(out, 'field.json'), JSON.stringify({ role, dist, rounds, scheduled, total, shots: [...shots], events, sent, frames, motor }, null, 1));
  assert.ok(Number.isFinite(first), 'no action by ' + role);
  if (fire) {
    await ask(weapon + '.hold_aim(false)');
    await ask(weapon + '.set("always_active",false)');
    assert.ok(rounds > 0, 'expected a shot from this player');
    return;
  }
  // A warm start can catch the giant in full charge after its roar.
  // We still need the shoulder hit, stagger and server damage below.
  const charging = role === 'pinhead' && frames[0].mode === 9;
  if (role !== 'sprinter' && !charging)
    assert.ok(sent.some(e => e.t === 'zatk' && e.a === what), 'missing attack');
  if (role === 'chainsawhead') assert.equal(motor, 'saw_idle_loop');
  if (role === 'pinhead') {
    assert.ok(sent.some(e => e.t === 'zhit' && e.a === 4), 'no charge contact');
    assert.ok(frames.some(f => f.mode === 11), 'no recoil');
    assert.ok(events.some(e => e.t === 'hurt' && e.dmg === 38), 'no shoulder damage');
  }
  if (role === 'vomit') assert.ok(sent.some(e => e.t === 'zspit'), 'no spit release');
  if (role === 'gas') assert.ok(events.some(e => e.t === 'zfumes'), 'no cloud received');
  // Another screamer may answer at about the same time.
  if (role === 'witch') assert.ok(total >= scheduled + 6, 'no reinforcements after the call');
}

// A spectator connects to an existing wave through the normal greeting.
// Only the two cameras are placed by the test. Both simulations use the
// local server's events and regular movement packets.
async function together(ask, viewer, found, group) {
  const see = code => viewer.eval('k16(' + JSON.stringify(code) + ')');
  const actor = group + '.all[' + found.get(role) + ']';
  const clouds = group + '._specialists.clouds';
  const local = Number(await ask('module("net").my_id'));
  const poison = role === 'gas';
  const releases = [], echoes = [], arrivals = new Map();
  function record(list) {
    return text => {
      const event = JSON.parse(text);
      if (event.t === 'zfumes') list.push(event);
      if (event.t === 'welcome')
        for (const z of event.zombies) if (z.specialist) arrivals.set(z.specialist, z.id);
    };
  }
  page.onText = record(releases);
  viewer.onText = record(echoes);
  if (poison) {
    await approach(ask, found, group, role, 3);
    await page.until(() => releases.length > 0, 18000);
    await Bun.sleep(350);
  }
  await see('module("net").spectate()');
  await viewer.until(async () => Number(await see('module("net").my_id')) > 0, 90000);
  assert.equal(await see('module("net").mode'), 'spec');
  assert.equal(await see('module("net").specialists'), 'true');
  const players = [...found].map(([, id]) => group + '.all[' + id + ']');
  assert.deepEqual(arrivals, found, 'late spectator must receive the complete roster in the greeting');
  const ready = players.map(z => z + '.body != null').join(' and ');
  await viewer.until(async () => {
    const ids = JSON.parse(await see(group + '.all.keys()'));
    for (const [title, id] of found) assert.ok(ids.includes(id), title + ' left before the camera was ready');
    return await see(ready) === 'true';
  }, 3500);
  const same = '[' + players.flatMap(z => [z + '.specialist', z + '.body.look.id']).join(',') + ']';
  const expected = [...found.keys()].flatMap(id => [id, id]);
  assert.deepEqual(JSON.parse(await see(same)), expected);
  assert.deepEqual(JSON.parse(await ask(same)), expected);
  log('late spectator matched', found.size, 'role and mesh pairs');

  if (!poison) await approach(ask, found, group, role, 11);
  const position = async key => (await ask(key)).slice(1, -1).split(',').map(Number);
  const [x, y, z] = await position(actor + '.draw');
  const [px, , pz] = await position('player.position');
  // The siege can start on either side of a house. Pick a clear side view
  // of the attack instead of putting the spectator inside the nearest flat.
  const side = Math.atan2(z - pz, px - x);
  const away = poison ? 5 : 8;
  const eyes = [0, Math.PI, .7, -.7, Math.PI + .7, Math.PI - .7, Math.PI / 2, -Math.PI / 2]
    .map(turn => side + turn).map(yaw => ({ yaw, x: (x + px) / 2 + away * Math.sin(yaw),
      z: (z + pz) / 2 + away * Math.cos(yaw) }));
  const lines = eyes.map(e => [[x, z], [px, pz]].map(([tx, tz]) =>
    `world.ray(Vector3(${tx},${y + 1},${tz}),Vector3(${e.x},${y + 2.4},${e.z}),1).is_empty()`).join(' and '));
  const clear = JSON.parse(await see('[' + lines.join(',') + ']'));
  const hedge = eyes.map(e => treesInView(e.x, e.z, x, z) + ' + ' + treesInView(e.x, e.z, px, pz));
  const leaves = JSON.parse(await see('[' + hedge.join(',') + ']'));
  const [eye] = eyes.map((e, i) => ({ ...e, leaves: leaves[i] }))
    .filter((_, i) => clear[i]).sort((a, b) => a.leaves - b.leaves);
  assert.ok(eye, 'no open view of the player and attacker');
  await see(`player.place(Vector3(${eye.x},${y + .8},${eye.z}),${eye.yaw})`);
  await see('player.set("pitch",' + (poison ? -.22 : -.04) + ')');
  if (poison) {
    assert.ok(Math.abs(releases[0].seconds - 5) < 1e-8);
    assert.ok(echoes.length, 'the spectator did not receive an active cloud');
    assert.deepEqual(echoes[0].p, releases[0].p);
    assert.equal(echoes[0].r, 3.6);
    assert.ok(echoes[0].seconds > 0 && echoes[0].seconds < 5);
    assert.ok(Number.isFinite(releases[0].until));
    assert.equal(echoes[0].until, releases[0].until, 'the same expiry on the server clock');
    const remaining = async read => Number(await read(clouds + '[0].left'));
    const times = await Promise.all([remaining(ask), remaining(see)]);
    assert.ok(Math.abs(times[0] - times[1]) < .4, 'the spectator must not restart the cloud');
    log('release', releases[0].seconds, 'late packet', echoes[0].seconds, 'two clocks', times);
    await Promise.all([page.shot(join(out, 'player.png')), viewer.shot(join(out, 'spectator.png'))]);
    // A spectator can take several frames to sync its clock on joining.
    // Time both removals in parallel from the same process, after that sync.
    const cleared = async read => {
      const end = performance.now() + 7000;
      while (performance.now() < end) {
        if (await read(clouds + '.is_empty()') === 'true') return performance.now();
        await Bun.sleep(25);
      }
      assert.fail('cloud still active after seven seconds');
    };
    const [playerEnd, viewerEnd] = await Promise.all([cleared(ask), cleared(see)]);
    const difference = Math.abs(playerEnd - viewerEnd);
    log('removal difference', difference.toFixed(1), 'ms');
    assert.ok(difference < 400, 'cloud removal out of sync');
  } else {
    const query = '[' + ['mode', 'draw.y', 'own', 'body.base.clip', 'body.base.time', 'body.base.length',
      'body.shot != null'].map(field => actor + '.' + field).join(',') + ']';
    const trace = async (side, read, browser) => {
      const frames = [];
      let captured = false, landed = false;
      const start = performance.now();
      while (performance.now() - start < 9000) {
        const [mode, height, owner, clip, clock, length, shot] = JSON.parse(await read(query));
        const phase = clock / length;
        frames.push({ mode, height, owner, clip, phase });
        if (mode === 8 && clip === 'Leap' && !captured && phase > .36 && phase < .88) {
          captured = true;
          await browser.shot(join(out, side + '.png'));
        }
        if (captured && mode !== 8 && shot && await read(actor + '.body.shot.clip') === 'LeapLand') {
          landed = true;
          break;
        }
        await Bun.sleep(12);
      }
      await Bun.write(join(out, side + '.json'), JSON.stringify(frames, null, 2));
      const flight = frames.filter(f => f.mode === 8 && f.clip === 'Leap');
      const rise = Math.max(...flight.map(f => f.height)) - y;
      log(side, flight.length, 'flight poses, rise', rise.toFixed(2), 'm, landing', landed);
      assert.ok(flight.length >= 3 && rise > 1.2 && captured && landed);
      assert.ok(flight.every(f => f.owner === local && f.phase >= 0 && f.phase <= 1));
      assert.ok(flight.every((f, i) => !i || f.phase >= flight[i - 1].phase));
    };
    await Promise.all([trace('player', ask, page), trace('spectator', see, viewer)]);
  }
  assert.ok(viewer.sockets().length && viewer.sockets().every(s => s === socket));
  assert.deepEqual(viewer.faults, []);
  assert.deepEqual(viewer.log.filter(([k]) => k === 'exception'), []);
}


let page, viewer;
try {
  const selector = mode === 'unselected' ? '' : '&specialists=1';
  page = await open(origin + '/?debug&join=Lookout&server=' + socket + selector,
    { profile: paired ? join(profile, 'player') : profile, size: [1440, 900], network: true });
  if (paired)
    viewer = await open(origin + '/?debug&server=' + socket + selector,
      { profile: join(profile, 'spectator'), size: [1440, 900], network: true });
  const ask = code => page.eval('k16(' + JSON.stringify(code) + ')');
  const group = 'module("zombies")', horde = group + '.horde';
  await page.until(() => page.log.some(([, t]) => t.includes('site: ready')), 240000);
  assert.equal(await ask('module("net").specialists'), String(enabled));
  assert.equal(await ask(horde + '.specialists'), String(enabled));
  await page.until(async () => Number(await ask('module("net").my_id')) > 0, 90000);
  const atJoin = Number(await ask(horde + '._rigs.size()'));
  if (enabled) {
    assert.equal(atJoin, 18, 'the first wave must have all the specialist rigs');
    assert.equal(await ask(horde + '.ready_to_draw'), 'true');
  } else assert.ok(atJoin >= 1 && atJoin <= 7);
  log('joined local server with', atJoin, 'rigs ready');
  await page.click();
  await ask('module("audio").load_siege()');
  await ask(horde + '.load_models()');
  await page.until(async () => Number(await ask(horde + '._rigs.size()')) === (enabled ? 18 : 7), 240000);
  await page.until(async () => await ask(horde + '.ready_to_draw') === 'true', 240000);
  await page.until(async () => await ask('module("audio")._waiting') === '0', 90000);
  const loaded = page.net().filter(r => r.url.includes('/models/specialists/'));
  const sounds = await Bun.file(join(build, '../game/zombies/specialist_mix.json')).json();
  for (const title of Object.keys(sounds)) {
    assert.equal(await ask('module("audio").has("' + title + '")'), String(enabled), title);
  }
  assert.equal(page.net().some(r => r.url.includes('/sfx/specialists.bin')), enabled);
  assert.equal(loaded.length > 0, enabled);
  assert.ok(page.sockets().length && page.sockets().every(s => s === socket));
  assert.equal(Number(await ask(horde + '._rigs.size()')), enabled ? 18 : 7);
  if (enabled) {
    for (const id of Object.keys(sources)) {
      const rig = horde + '._rigs["' + id + '"]';
      assert.equal(Number(await ask(rig + '.looks["' + id + '"].size()')), 3, id);
      assert.equal(Number(await ask(rig + '.bones.size()')), 53, id);
      const action = { frog: 'Leap', jumper: 'Leap', pinhead: 'Charge', vomit: 'Spit',
        gas: 'Spit', incubus: 'Scream', witch: 'Scream', sprinter: 'Run2' }[id] ?? 'Bite';
      assert.equal(await ask(rig + '.has("' + action + '")'), 'true', id + ' ' + action);
      assert.ok(loaded.some(r => r.url.includes('zombies_' + id + '.glb') && r.status === 200), id);
    }
  }
  log('models ready, requests for the expansion', loaded.length);
  if (paired) {
    await viewer.until(() => viewer.log.some(([, t]) => t.includes('site: ready')), 240000);
    await viewer.until(() => viewer.eval(`k16('module("zombies").horde.ready_to_draw') === 'true'`), 240000);
    assert.deepEqual(viewer.sockets(), []);
  }
  const ids = async () => JSON.parse(await ask(group + '.all.keys()'));
  const found = new Map(), active = new Set(await ids());
  await ask(group + '.siege(true)');
  await page.until(async () => {
    for (const key of await ids()) {
      if (active.has(key)) continue;
      const z = group + '.all[' + key + ']';
      const role = await ask(z + '.specialist');
      if (role) {
        assert.ok(enabled && Object.hasOwn(sources, role), role);
        if (await ask(z + '.body != null') !== 'true') continue;
        assert.equal(await ask(z + '.body.look.id'), role);
        assert.equal(await ask(z + '.body.look.source'), sources[role]);
        found.set(role, key);
        log('spawn', role, key);
      }
      active.add(key);
    }
    return enabled ? found.size === Object.keys(sources).length :
      (await ask(group + '.state.st')) === 'wave' && (await ids()).length >= 11;
  }, 125000);
  await page.shot(join(out, 'arrivals.png'));
  if (paired) {
    await together(ask, viewer, found, group);
  } else if (role) {
    await observe(ask, page, found, group);
  } else if (mode === 'encounter') {
    await encounter(ask, page, found, group);
  } else {
    await Bun.sleep(14000);
  }
  await page.shot(join(out, 'approach.png'));
  if (enabled) {
    const boss = found.get('pinhead');
    assert.equal(await ask(group + '._seen_bosses[' + boss + ']'), 'z.special.pinhead');
  }
  await ask(group + '.siege(false)');
  assert.deepEqual([...found.keys()].sort(), enabled ? Object.keys(sources).sort() : []);
  assert.ok(page.sockets().every(s => s === socket));
  assert.deepEqual(page.faults, []);
  assert.deepEqual(page.log.filter(([k]) => k === 'exception'), []);
  log('PASS', found.size, 'specialists, no game errors or external sockets');
} finally {
  if (viewer) {
    await Bun.write(join(out, 'spectator.log'), viewer.log.map(([k, v]) => k + ' ' + v).join('\n'));
    await viewer.quit();
  }
  if (page) {
    await Bun.write(join(out, 'page.log'), page.log.map(([k, v]) => k + ' ' + v).join('\n'));
    await page.quit();
  }
  site.stop(true);
  if (app.exitCode === null) {
    app.kill('SIGTERM');
    await once(app, 'exit');
  }
}
