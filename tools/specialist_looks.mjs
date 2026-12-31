#!/usr/bin/env bun
// Capture the pose comparisons, lighting, LOD transitions and five limb
// masks through the actual Godot crowd renderer. No server is involved.
// agent_queue.py run chrome ... -- bun tools/specialist_looks.mjs [role ...]
// Use --combat [--ordinary] for rays and events. Use --crowd [--wave] [--combined-first] with an exclusive lease.
import { strict as assert } from 'node:assert';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { open, serve } from './page.mjs';
import { sources } from '../web/src/specialists.js';

// The ordinary family, outfit and moment used for comparison. An attack
// without a fractional time is photographed on the published hit frame.
const actions = {
  sprinter: [1, 'thin_jaw', 'Run2', .27],
  jumper: [5, 'thin_ribs', 'Leap', .48, 1.85],
  frog: [5, 'thin_lurker', 'Leap', .53, .89],
  vomit: [2, 'fat_shirt', 'Spit'],
  gas: [2, 'fat_bare', 'Spit'],
  sharkhead: [1, 'thin_jaw', 'Bite'],
  chainsawhead: [0, 'avg_worker', 'Bite'],
  pinhead: [7, 'brute', 'Slam'],
  succubus: [1, 'fem_sport', 'Bite'],
  incubus: [0, 'avg_jacket', 'Scream'],
  witch: [6, 'fem_scream', 'Scream'],
};
const field = process.argv[2] === '--combat', measure = process.argv[2] === '--crowd';
const fragments = process.argv[2] === '--parts';
const includeOrdinary = field && process.argv[3] === '--ordinary';
const wave = measure && process.argv.includes('--wave');
const combinedFirst = measure && process.argv.includes('--combined-first');
const selected = process.argv.slice(includeOrdinary ? 4 : field || measure || fragments ? 3 : 2)
  .filter(id => !measure || !['--wave', '--combined-first'].includes(id));
assert.deepEqual(Object.keys(actions).sort(), Object.keys(sources).sort());
for (const name of selected) assert.ok(Object.hasOwn(actions, name), name);

const profile = process.env.AQ_PROFILE;
if (!profile) throw Error('Run through the chrome lease of agent_queue.py');
const root = fileURLToPath(new URL('../build/web/', import.meta.url));
const out = join(root, '..', 'siege-check', 'looks');
mkdirSync(out, { recursive: true });
const meta = await Bun.file(join(root, 'models/zombies_meta.json')).json(), special = (l) => Object.hasOwn(sources, l.id);
const base = { looks: meta.looks.filter((l) => !special(l)) }, pack = { looks: meta.looks.filter(special), clips: meta.clips };
const web = serve(root);
const page = await open('http://127.0.0.1:' + web.port + '/?debug&server=ws://127.0.0.1:9',
  { profile, size: measure ? [1280, 720] : [1600, 1000], expected: /WARNING: net: |no server at/, network: true });
const gd = code => page.eval('k16(' + JSON.stringify(code) + ')');
const group = 'module("zombies")', horde = group + '.horde', body = horde + '.bodies[0]';
const floor = async (x, z) => Number(await gd(`world.ray(Vector3(${x},40,${z}),Vector3(${x},-60,${z}),1).position.y`));
const x = -23.75, z = 18.25;
let y, count = 0;
const families = ['walker', 'runner', 'fat', 'crawler', 'maimed', 'lurker', 'screamer', 'brute', 'siren', 'glutton'];
function ordinary(look) {
  const family = look.kinds[0];
  const v = base.looks.filter(l => l.kinds.includes(family)).findIndex(l => l.id === look.id);
  return [families.indexOf(family), v];
}
async function light(hour, lamp = false) {
  await gd(`module("environment").set_env({"hour":${hour}.0,"rate":0.0,"weather":"clear"},true,false)`);
  await gd(`module("weapons").set("_torch",${lamp})`);
  await Bun.sleep(670);
  assert.equal(await gd('module("weapons").torch_on()'), String(lamp));
}
async function shot(name) {
  await Bun.sleep(240);
  await page.shot(join(out, name + '.png'));
  count++;
}
async function spawn(k, id, v = 0) {
  await gd(group + '.clear()');
  await gd(`${horde}.create(${k},${v},"${Object.hasOwn(sources, id) ? id : ''}")`);
  assert.equal(await gd(body + '.look.id'), id);
  await gd(body + '.pose("Idle1",0.0)');
}
async function view(d, height, yaw = -2.35, turn = 0, up = 0) {
  const ex = x + d * Math.sin(yaw), ez = z + d * Math.cos(yaw);
  const ey = await floor(ex, ez);
  const shift = yaw < 0 && d < 5 ? .32 : 0; // keep hands and profile clear of the gun
  await gd(`player.place(Vector3(${ex},${ey},${ez}),${yaw - shift})`);
  await gd(`player.set("pitch",${Math.atan2(y + height + up - ey - 1.6, d)})`);
  await Bun.sleep(335);
  await gd(`${horde}.move(${body},0.12,Vector3(${x},${y + up},${z}),${yaw + Math.PI + turn})`);
  assert.equal(await gd(body + '.visible'), 'true');
}
async function capture(id) {
  const [k, outfit, action, phase, rise = 0] = actions[id];
  const baseLook = base.looks.find(l => l.id === outfit);
  // Jumpers and runners differ on the wire, though their outfits share a skeleton.
  const [sourceKind, v] = ordinary(baseLook);
  const look = pack.looks.find(l => l.id === id);
  const aim = k === 7 ? 1.57 : 1.11;
  await gd(group + '.clear()');
  await gd('module("fx").clear()');
  await light(12);
  await spawn(sourceKind, outfit, v);
  await view(1.5, aim);
  await shot(id + '-before');
  await spawn(k, id);
  await view(1.5, aim);
  await shot(id + '-after');
  const h = (id === 'frog' ? .41 : .53) * look.h;
  await view(3.1, h, -2.35, -.54);
  await shot(id + '-three-quarter');
  await view(3.1, h, -2.35, 2.67);
  await shot(id + '-rear');
  for (const [label, t, torch] of [['day', 12, false], ['night', 23, false], ['torch', 23, true]]) {
    if (t !== 12) await light(t, torch);
    for (const d of [1.5, 3, 9, 15, 24, 60]) {
      await view(d, d === 1.5 ? aim : h, d === 60 ? -2.35 : .18);
      const level = d < 9 ? 0 : d < 24 ? 1 : 2;
      // The level depends on distance from the camera to the centre of
      // the body, including head bob and zoom. At each horizontal boundary
      // compare both meshes from the same camera.
      if (d === 9 || d === 24) await gd(`${body}.set("level",${level})`);
      assert.equal(Number(await gd(body + '.level')), level, id + ' at ' + d + ' m');
      await shot(`${id}-${label}-${d}`);
      if (t === 12 && (d === 9 || d === 24)) {
        await gd(`${body}.set("level",${level - 1})`);
        await shot(`${id}-near-${d}`);
      }
    }
  }
  await light(12);
  const clip = pack.clips[id][action];
  const time = phase ? phase * clip.dur : clip.hit;
  assert.ok(time > 0 && await gd(`${body}.has("${action}")`) === 'true');
  await gd(`${body}.pose("${action}",${time})`);
  const distance = k === 7 ? 4.1 : rise ? 4.6 : 3.4;
  await view(distance, h, -2.35, .89, rise);
  await shot(id + '-skill');
  assert.equal(await gd(body + '.shot.clip'), action);
  if (['frog', 'sharkhead'].includes(id)) {
    const bite = pack.clips[id].Bite;
    for (const [label, t] of [['open', bite.hit - .127], ['snap', bite.hit], ['recover', bite.hit + .223]]) {
      await gd(`${body}.pose("Bite",${t})`);
      await view(1.63, id === 'frog' ? .88 : 1.18, .18, -1.33);
      await shot(id + '-bite-' + label);
    }
  }
  await gd(body + '.pose("Idle1",0.0)');
  await view(2.6 * look.h / 1.8, h, -2.35);
  await gd('player.set("yaw",-2.76)');
  for (const bit of [1, 2, 4, 8, 16]) {
    await gd(body + '.set("lost",0)');
    await gd(`${horde}.set_lost(${body},${bit},true,Vector3(1,0,0))`);
    assert.equal(Number(await gd(body + '.lost')), bit);
    await shot(id + '-cut-' + bit);
  }
  console.log(id, action, time.toFixed(3), 's, passed five cuts and all three detail levels');
}
// Feed server messages to the normal handlers, without a remote simulation.
// Keep the body still between the ray query, impact and acknowledgement.
const victim = group + '.all[501]', first = victim + '.body';
async function packet(event) {
  // Godot reads JSON numbers as float. This is how _on_event selects a zombie.
  const dict = JSON.stringify(event).replace(/"z":(\d+)/, '"z":$1.0');
  await gd('module("net").event.emit(' + dict + ')');
}

async function place(k, v, id, key = 501, dx = 0) {
  const role = Object.hasOwn(sources, id) ? id : '';
  const row = { id: key, k, v, own: 7, how: 0, hp: 100, max: 160, p: [x + dx, y, z], yaw: Math.PI - 2.35, specialist: role };
  await gd(group + '.add(' + JSON.stringify(row) + ')');
  const actor = group + '.all[' + key + ']';
  await gd(group + '._body(' + actor + ')');
  assert.equal(await gd(actor + '.body.look.id'), id);
  const clip = k === 3 ? 'CrawlIdle' : 'Idle1';
  await gd(actor + '.body.pose("' + clip + '",0.0)');
  await gd(horde + '.move(' + actor + '.body,0.12,' + actor + '.draw,' + actor + '.yaw)');
}

// Marks inside faces measured on the exported mesh, relative to the head joint.
// They are independent of the dimensions of the hit capsules.
const faces = {
  sprinter: [.021, .04, .097], jumper: [-.02, .036, .098], frog: [0, .026, .198],
  vomit: [0, .033, .096], gas: [0, .026, .158], sharkhead: [-.016, .009, .228],
  chainsawhead: [.021, .038, .103], pinhead: [-.006, .016, .073],
  succubus: [.016, .025, .078], incubus: [0, .022, .078], witch: [.006, .026, .085],
};

// Test all ordinary and specialist looks. A fixed camera and placement keep
// the earlier comparison intact. Fire into a rig capsule, not a named socket.
async function hitParts(k, v, id) {
  const parts = ['head', 'lowerarm_l', 'lowerarm_r', 'calf_l', 'calf_r'];
  const indices = [2, 5, 6, 9, 10];
  for (const [i, part] of parts.entries()) {
    await gd(group + '.clear()');
    await place(k, v, id);
    const capsule = first + '.parts[' + indices[i] + ']';
    assert.equal(await gd(capsule + '.part'), part);
    const ends = first + '.capsule(' + capsule + ')';
    let ray, dir;
    // A hand can cover a knee in the front view. Try the other sides,
    // keeping the point inside this part and the ray origin outside the body.
    const offsets = ['-2,0,-2', '2,0,2', '-2,0,2', '2,0,-2', '0,3,0', '0,-3,0'].map(x => 'Vector3(' + x + ')');
    const face = part === 'head' && faces[id];
    if (face) {
      // From directly in front at player height, including the pinhead and both carriers.
      const at = first + '.transform()*' + first + '._local("head",' + first + '.mix(),Vector3(' + face + '))';
      for (const d of [1.5, 3.5, 9, 15]) {
        const eye = 'Vector3(' + [x + Math.sin(-2.35) * d, y + 1.6, z + Math.cos(-2.35) * d] + ')';
        ray = group + '.hit(' + eye + ',' + at + ')';
        dir = eye + '.direction_to(' + at + ')';
        assert.equal(await gd(ray + '.get("part","")'), 'head', id + ' at ' + d + ' m');
      }
    }
    aim: for (const length of face ? [] : [.93, .64, .35]) {
      const centre = ends + '[0].lerp(' + ends + '[1],' + length + ')';
      for (const vector of offsets) {
        ray = group + '.hit(' + centre + '+' + vector + ',' + centre + ')';
        dir = '-' + vector + '.normalized()';
        if (await gd(ray + '.get("part","")') === part) break aim;
      }
    }
    assert.equal(await gd(ray + '.get("part","")'), part, id + ' ' + part);
    const hit = await gd(group + '.shot(' + ray + ',' + dir + ',"ak74m")');
    assert.deepEqual(JSON.parse(hit), [501, i + 1]);
    assert.equal(await gd(first + '.wound_count()'), '1');
    const lost = 1 << i;
    await packet({ t: 'zhurt', z: 501, by: 0, hp: 55, part: i + 1, lost });
    assert.equal(Number(await gd(victim + '.lost')), lost);
    assert.equal(Number(await gd(first + '.lost')), lost);
    assert.equal(await gd(horde + '.gibs.size()'), '1');
    const title = await gd(horde + '.gibs[0].title');
    assert.equal(title, Object.hasOwn(sources, id) ? 'gib_' + id + '_' + part :
      ['gib_head', 'gib_arm', 'gib_arm', 'gib_leg', 'gib_leg'][i]);
    assert.equal(await gd(ray + '.get("part","")') === part, false, id + ' missing ' + part);
  }
  console.log(id, 'five gun hits, wound, wire number, detached part and repeat ray passed');
}

async function combat() {
  await light(12);
  await gd(group + '.set_process(false)');
  await gd(horde + '.begin(0.01)');
  if (includeOrdinary) for (const look of base.looks) await hitParts(...ordinary(look), look.id);
  for (const [id, [k]] of Object.entries(actions)) await hitParts(k, 0, id);
  await gd(group + '.clear()');
  await gd('module("fx").clear()');
  await gd(group + '.set_process(true)');
  await place(actions.gas[0], 0, 'gas');
  await view(4.5, 1.04);
  await packet({ t: 'zatk', z: 501, a: 5 });
  assert.equal(await gd(first + '.shot.clip'), 'Spit');
  await packet({ t: 'zfumes', p: [x, y, z], r: 3.6, seconds: 5 });
  const clouds = group + '._specialists.clouds';
  assert.equal(await gd(clouds + '.size()'), '1');
  await Bun.sleep(980);
  await shot('cloud');
  await light(23);
  await shot('cloud-night');
  await light(12);
  assert.equal(await gd(group + '.acid.drops.size()'), '0');
  await page.until(async () => await gd(clouds + '.is_empty()') === 'true', 7000);
  await gd(group + '.clear()');
  await place(actions.incubus[0], 0, 'incubus');
  await place(actions.succubus[0], 0, 'succubus', 502, 2.15);
  await view(4.6, 1.1);
  for (const [hour, file] of [[12, 'rally'], [23, 'rally-night']]) {
    if (hour !== 12) await light(hour);
    await packet({ t: 'zatk', z: 501, a: 6 });
    assert.equal(await gd(first + '.shot.clip'), 'Scream');
    await Bun.sleep(390);
    const hp = hour === 12 ? 122 : 144;
    await packet({ t: 'zmend', z: 502, source: 501, hp });
    assert.equal(Number(await gd(group + '.all[502].hp')), hp);
    await shot(file);
    await Bun.sleep(1250);
  }
  await gd(group + '.clear()');
  console.log('PASS', ((includeOrdinary ? base.looks.length : 0) + pack.looks.length) * 5, 'hits, fumes, rally and health');
}

// A frozen pose with a repeatable throw. Advance the same simulation the
// game uses between the cut, the airborne frame and the view on the ground.
async function sever(id) {
  const [family] = actions[id];
  await gd(group + '.clear()');
  await gd('module("fx").clear()');
  await gd(group + '.set_process(true)');
  await spawn(family, id);
  const height = id === 'pinhead' ? 1.94 : id === 'frog' ? .92 : 1.35;
  await view(id === 'pinhead' ? 3.15 : 2.26, height, -2.35, -.81);
  if (id === 'chainsawhead') await gd('player.set("yaw",-2.49)');
  await gd(group + '.set_process(false)');
  await gd(horde + '.begin(0.01)');
  await gd(horde + '.set_lost(' + body + ',1,true,Vector3(0,1,0))');
  assert.equal(await gd(body + '.lost'), '1');
  assert.equal(await gd(horde + '.gibs.size()'), '1');
  const gib = horde + '.gibs[0]';
  assert.equal(await gd(gib + '.title'), 'gib_' + id + '_head');
  await gd(gib + '.set("velocity",Vector3(2.0,1.3,-1.7))');
  await gd(gib + '.set("turn",Vector3(-1,1.4,1.3))');
  for (let i = 0; i < 5; i++) await gd(horde + '.begin(0.04)');
  await gd(horde + '.finish()');
  await shot(id + '-flight');
  for (let i = 0; i < 120; i++) {
    await gd(horde + '.begin(0.08)');
    if (i % 8 === 7 && await gd(gib + '.still') === 'true') break;
  }
  assert.equal(await gd(gib + '.still'), 'true', id + ' reached the ground');
  await gd(horde + '.finish()');
  const [gx, gy, gz] = (await gd(gib + '.at.origin')).slice(1, -1).split(',').map(Number);
  const ground = await floor(gx, gz + 1.33);
  await gd(`player.place(Vector3(${gx},${ground},${gz + 1.33}),-0.18)`);
  await gd(`player.set("pitch",${Math.atan2(gy - ground - 1.6, 1.33)})`);
  await Bun.sleep(310);
  await shot(id + '-landed');
  console.log(id, 'fragment settled');
  await gd(group + '.set_process(true)');
}

// Fixed rows in the open part of the yard. Compare the same camera and
// population in a single tab, once with the ordinary roster and once with
// every appearance. World clips, skinning, shadows and labels remain on.
async function crowd(mixed) {
  const members = base.looks.map(l => [...ordinary(l), '']);
  if (mixed) for (const [id, [k]] of Object.entries(actions)) members.push([k, 0, id]);
  const name = mixed ? 'combined' : 'ordinary';
  const ordinaryCount = base.looks.length;
  const roles = members.length - ordinaryCount;
  let specialists = 0;
  await gd(group + '.clear()');
  await light(12);
  await gd(`player.place(Vector3(${x},${y},${z}),${Math.PI})`);
  await gd('player.set("pitch",-0.05)');
  for (let i = 0; i < 128; i++) {
    // A real wave sends each specialist once. Give them the closest
    // positions. The stress run repeats the entire roster through the rows.
    const index = wave ? (i < roles ? ordinaryCount + i : i % ordinaryCount) : i % members.length;
    const [k, v, specialist] = members[index];
    if (specialist) specialists++;
    const d = 4 + Math.floor(i / 8) * 2.2;
    const px = x + (i % 8 - 3.5) * Math.min(1.7, d * .19);
    const p = [px, await floor(px, z + d), z + d];
    const row = { id: i + 1, k, v, p, yaw: 0, hp: 100, max: 100, own: 17, how: 0, specialist };
    await gd(group + '.add(' + JSON.stringify(row) + ')');
    const who = group + '.all[' + (i + 1) + ']';
    await gd(`${who}.set("walk",${who}.kind.walk[${i} % ${who}.kind.walk.size()])`);
  }
  await page.until(async () => await gd(horde + '.bodies.size()') === '128');
  await Bun.sleep(18000);
  const levels = [0, 0, 0], seen = new Set();
  for (let i = 0; i < 128; i++) {
    const actor = horde + '.bodies[' + i + ']';
    assert.equal(await gd(actor + '.visible'), 'true', 'body ' + i);
    levels[Number(await gd(actor + '.level'))]++;
    seen.add(await gd(actor + '.look.id'));
  }
  assert.equal(seen.size, members.length);
  if (wave) assert.equal(specialists, roles);
  assert.equal(await gd(group + '._specialists.members.size()'), String(specialists));
  // The carrier and spewer straddle the crosshair in a full wave.
  // They share one label and do not leave it behind after a reset.
  const label = group + '._role_label';
  if (!mixed) {
    // Godot Expression evaluates both operands of 'or', even with a null left side.
    const empty = await gd(label + ' == null');
    if (!combinedFirst) assert.equal(empty, 'true');
    else if (empty !== 'true') assert.equal(await gd(label + '.visible'), 'false');
  }
  if (mixed && wave) {
    assert.equal(await gd(label + '.visible'), 'true');
    assert.ok((await gd(label + '.text')).length > 0);
    for (let i = 1; i <= roles; i++) assert.equal(await gd(group + '.all[' + i + '].tag == null'), 'true');
  }
  console.log(name, 'levels', levels, 'distinct looks', seen.size, 'specialists', specialists);
  await shot('crowd-' + name);
  // The HUD can stay at 1280 × 720 while the game lowers the 3D resolution.
  // Read the actual world viewport outside each timed interval.
  const fullSize = async () => {
    const size = await gd('module("environment").view.size');
    if (size !== '(1280, 720)') throw Error('Crowd rendered at ' + size);
  };
  await fullSize();
  for (let run = 0; run < 7; run++) {
    const times = await page.frames(500);
    await Bun.write(join(out, `${name}-${run}.json`), JSON.stringify(times));
    console.log(name, run, 'median', times[250].toFixed(2), 'p95', times[475].toFixed(2),
      'draws', await gd('RenderingServer.get_rendering_info(2)'));
    await fullSize();
  }
  return levels;
}

try {
  await page.until(() => page.log.some(([, s]) => s.includes('site: ready')), 240000);
  await gd(horde + '.load_models()');
  await page.until(async () => await gd(horde + '.ready_to_draw') === 'true', 240000);
  y = await floor(x, z);
  if (field) await combat();
  if (measure) assert.deepEqual(await crowd(combinedFirst), await crowd(!combinedFirst));
  if (fragments) {
    await light(12);
    for (const id of selected.length ? selected : Object.keys(actions)) await sever(id);
  } else if (!(field || measure) || selected.length)
    for (const id of selected.length ? selected : Object.keys(actions)) await capture(id);
  assert.deepEqual(page.faults, []);
  assert.ok(page.sockets().every(s => s === 'ws://127.0.0.1:9'));
  console.log('PASS', count, 'web captures in', out);
} finally {
  await Bun.write(join(out, 'page.log'), page.log.map(([k, v]) => k + ' ' + v).join('\n'));
  await page.quit();
  web.stop(true);
}
