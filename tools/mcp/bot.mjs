// A player without a page: it speaks the WebSocket protocol of the server (README of kalkune-16-server, "Protocol"). It walks on data and not on collision, so walls,
// windows and slopes do not stop it, and it sees through houses. It moves the zombies that the server gives it, as a page must: straight to their target.
//
// THE RULE: a bot that plays joins a TEST ROOM only. Without a room it can only watch (`spec`), and then it sends nothing but its place and `ping`.
import { Problem } from './api.mjs';
import ARSENAL from '../../game/weapons/arsenal.json';
import { WORLD, dist, flat, height, metres, place, route, sectorOf } from './world.mjs';

const GUNS = ARSENAL.guns;
const G = 9.81, TICK_MS = 33, KEPT = 300;
export const SKILLS = {
  poor: { hit: 0.3, head: 0.02, react: 800 }, normal: { hit: 0.55, head: 0.1, react: 400 }, good: { hit: 0.8, head: 0.2, react: 250 }, perfect: { hit: 1, head: 0.5, react: 0 },
};
const KINDS = ['walker', 'runner', 'fat', 'crawler', 'maimed', 'lurker', 'screamer', 'brute', 'siren', 'glutton'];
export const kindOf = (k) => KINDS[k] ?? `kind ${k}`;
// speed, reach, seconds between two blows of each kind (`ZOMBIES` in src/game/siege.rs)
const MOVES = [[1.3, 1.5, 1.6], [5, 1.5, 1], [1, 1.7, 2.2], [1, 1.3, 1.4], [1.9, 1.5, 1.5], [5.4, 1.6, 1.6], [2.6, 1.5, 1.6], [2.2, 2.6, 2.6], [3.2, 2, 1.4], [1.1, 2.4, 2.8]];
const CRAWLER = 3, BRUTE = 7, HUNT = 5, KPVT = 100, PKT = 101, BTR = 1;
const WALK = 1, RUN = 2, CRAWL = 3, BEATS = 4, RISE = 7;
const DIGS = 1, CLIMB_S = 3.4;
const SPEEDS = { walk: 2, jog: 4.4, run: 6 };
const GRENADES = { f1: 0, rgd5: 1, smoke: 2, flare: 3 }, PIECES = { straight: 0, corner: 1, low: 2, embrasure: 3 };

const now = () => performance.now() / 1000;
const pause = (s) => new Promise((r) => setTimeout(r, s * 1000));
/** Where a dead of the land walks at the time `t` of the server: `Walk::at` of src/game/roam.rs, tools/walk.mjs of the server. */
export function walkAt([ax, ay, az, bx, by, bz, seed, start], t) {
  const r = (n) => {
    let x = (seed + Math.imul(n, 0x85EBCA6B)) >>> 0;
    x = Math.imul(x ^ (x >>> 15), 0x2C1B3C6D) >>> 0;
    x = Math.imul(x ^ (x >>> 12), 0x297A2D39) >>> 0;
    return ((x ^ (x >>> 15)) >>> 0) / 4294967296;
  };
  const dx = bx - ax, dz = bz - az, way = Math.hypot(dx, dz), go = way / (0.45 + 0.4 * r(0)), there = 3 + 8 * r(1), all = 2 * go + there + 3 + 8 * r(2), s = (((t - start + all * r(3)) % all) + all) % all;
  const u = s < go ? s / go : s < go + there ? 1 : s < 2 * go + there ? 1 - (s - go - there) / go : 0, side = (r(4) - 0.5) * Math.sin(Math.PI * u) / way;
  return [ax + u * dx - side * dz, ay + u * (by - ay), az + u * dz + side * dx];
}
const yawTo = (a, b) => Math.atan2(a[0] - b[0], a[2] - b[2]);
/** A point of the frame of a vehicle that stands level, in game axes. */
const outOf = (car, [x, z]) => [car.p[0] + x * Math.cos(car.yaw) + z * Math.sin(car.yaw), car.p[1], car.p[2] - x * Math.sin(car.yaw) + z * Math.cos(car.yaw)];
const yawOf = ([x, y, z, w]) => Math.atan2(2 * (w * y + x * z), 1 - 2 * (y * y + x * x));

export class Bot {
  /** `room` = the field `room` of `join`, from the answer of `test/rooms`; `id` = the number of the room, which `welcome` repeats; `origin` = one of K16_ORIGINS of the server. */
  constructor({ url, room = '', id = room, name = 'mcp-bot', spec = false, origin = 'https://edgarmeinart.github.io' }) {
    if (!spec && !room) throw new Problem('A bot plays only in a test room, never in the live game. Make one with room_create, or join as a spectator (spectator=true), which only watches.');
    Object.assign(this, { url, room, expected: id, name, spec, origin });
    this.id = 0;
    this.p = [0, 0, 0];
    this.yaw = 0;
    this.pitch = 0;
    this.alive = false;
    this.hp = 0; this.armor = 0; this.ammo = []; this.weapon = 1;
    this.zombies = new Map(); this.players = new Map(); this.cars = new Map(); this.folk = new Map(); this.walls = new Map(); this.turrets = new Map();
    this.burrows = new Map(); this.folkShots = new Map(); this.heaves = new Map(); this.sectors = new Map(); this.stages = new Map(); this.fights = new Map(); this.locals = new Map(); this.blocks = new Map(); this.dealers = [];
    this.purse = {}; this.env = {}; this.clock = 0; this.ping = null;
    this.log = []; this.counts = {}; this.n = 0;
    this.stats = { deaths: 0, kills: 0, shots: 0, hits: 0, damage: 0, hurt: 0, unknown: {} };
    this.bytes = { in: 0, out: 0 };
    this.closed = null; this.task = null; this.fire = null; this.drive = null; this.seat = null; this.hands = 0;
    this.waits = new Set();
  }

  // ---- the link

  /** Joins; done when the server let the bot in and, for a player, when it lives. */
  async join(ms = 12_000) {
    this.start = now();
    const ws = this.ws = new WebSocket(this.url, { headers: { Origin: this.origin } });
    ws.binaryType = 'arraybuffer';
    ws.onopen = () => ws.send(JSON.stringify({ t: 'join', name: this.name, spec: this.spec, v: WORLD.proto, n: WORLD.n, lang: 'en', ...(this.room && { room: this.room }) }));
    ws.onclose = (e) => this.ends(this.refusal ?? `the server closed the link (${e.code}${e.reason ? `, ${e.reason}` : ''})`);
    ws.onerror = () => { this.refusal ??= 'the link broke, or the server does not answer'; };
    ws.onmessage = ({ data }) => (typeof data === 'string' ? this.text(data) : this.binary(data));
    this.timers = [setInterval(() => this.step(), this.spec ? 250 : TICK_MS), setInterval(() => this.send({ t: 'ping', c: performance.now() }), 5000)];
    try {
      await this.until(() => this.id && (this.spec || this.alive), ms / 1000, 'the join');
    } catch (e) {
      this.leave();
      throw e;
    }
    return this;
  }

  ends(why) {
    if (this.closed) return;
    this.closed = why;
    this.note('closed', { why });
    for (const t of this.timers ?? []) clearInterval(t);
    for (const w of [...this.waits]) w();
  }

  leave() {
    this.refusal ??= 'the bot left';
    this.ends(this.refusal);
    this.ws?.close();
  }

  send(m) {
    if (this.ws?.readyState !== WebSocket.OPEN) return;
    const raw = m instanceof ArrayBuffer;
    // a spectator changes nothing, whatever a caller asks for
    if (this.spec && !(raw ? new Uint8Array(m)[0] === 1 : m.t === 'ping')) throw new Problem('This bot is a spectator: it only watches. Join a test room to do something.');
    const data = raw ? m : JSON.stringify(m);
    this.bytes.out += data.byteLength ?? data.length;
    this.ws.send(data);
  }

  /** Waits for `test`; the answer is its value. */
  until(test, s, what) {
    return new Promise((done, fail) => {
      const look = () => {
        const v = test();
        if (!v && !this.closed && now() < end) return;
        clearInterval(timer);
        this.waits.delete(look);
        if (v) done(v);
        else fail(new Problem(this.closed ? `${what}: ${this.closed}` : `${what}: nothing after ${s} s.`));
      };
      const end = now() + s, timer = setInterval(look, 50);
      this.waits.add(look);
    });
  }

  /** Keeps an event for bot_see. */
  note(kind, facts = {}) {
    this.log.push({ n: ++this.n, s: Math.round((now() - this.start) * 10) / 10, kind, ...facts });
    if (this.log.length > KEPT) this.log.shift();
  }

  text(data) {
    this.bytes.in += data.length;
    let e;
    try { e = JSON.parse(data); } catch { return; }
    this.counts[e.t] = (this.counts[e.t] ?? 0) + 1;
    ON[e.t]?.call(this, e);
  }

  binary(data) {
    this.bytes.in += data.byteLength;
    const v = new DataView(data), kind = v.getUint8(0);
    if (![2, 7, 8].includes(kind)) return;
    this.clock = v.getFloat64(1, true) - now();
    const at = (o) => [0, 4, 8].map((d) => v.getInt32(o + d, true) / 100);
    for (let k = 0, o = 10; k < v.getUint8(9); k++) {
      if (kind === 2) {
        const id = v.getUint16(o, true), flags = v.getUint8(o + 17);
        if (id !== this.id) this.players.set(id, { ...this.players.get(id), p: at(o + 2), yaw: v.getInt16(o + 14, true) / 1e4, alive: !!(flags & 2), weapon: v.getUint8(o + 18) });
        o += 20;
      } else if (kind === 7) {
        const car = this.cars.get(v.getUint8(o));
        if (car && car.auth !== this.id) {
          const q = [14, 16, 18, 20].map((d) => v.getInt16(o + d, true) / 32767);
          Object.assign(car, { p: at(o + 2), yaw: yawOf(q), speed: Math.hypot(...[22, 24, 26].map((d) => v.getInt16(o + d, true) / 100)), moved: now() });
        }
        o += 36;
      } else {
        const z = this.zombies.get(v.getUint16(o, true));
        if (z && z.own !== this.id) z.p = at(o + 2);
        o += 18;
      }
    }
  }

  time() { return this.clock + now(); }

  // ---- what it does 30 times in a second

  step() {
    if (!this.id || this.closed) return;
    const t = now(), dt = Math.min(t - (this.stepped ?? t), 0.2);
    this.stepped = t;
    if (this.spec) return this.pose();
    const car = this.seat && this.cars.get(this.seat.c);
    if (this.alive && this.path && !this.seat) this.walks(dt);
    if (car) {
      if (car.auth === this.id) this.drives(car, dt);
      this.p = [...car.p];
    }
    if (this.alive) this.pose();
    if (t - (this.strolled ?? 0) > 0.3) { this.strolled = t; for (const z of this.zombies.values()) if (z.walk) z.p = walkAt(z.walk, this.time()); }
    this.leads(t, dt);
    this.watches(t);
    if (this.alive && this.fire) this.shoots(t);
  }

  pose() {
    const f = new DataView(new ArrayBuffer(18));
    f.setUint8(0, 1);
    this.p.forEach((c, k) => f.setInt32(1 + 4 * k, Math.round(c * 100), true));
    f.setInt16(13, Math.round(Math.atan2(Math.sin(this.yaw), Math.cos(this.yaw)) * 1e4), true);
    f.setInt8(15, Math.round(Math.max(-1.5, Math.min(1.5, this.pitch)) * 80));
    f.setUint8(16, this.spec ? 0 : this.crouched ? 1 : 0);
    f.setUint8(17, this.spec || this.weapon >= KPVT ? 255 : this.weapon);
    this.send(f.buffer);
  }

  walks(dt) {
    let left = this.pace * dt;
    while (left > 0 && this.path.length) {
      const to = this.path[0], d = flat(this.p, to);
      this.yaw = d > 0.05 && !this.fire ? yawTo(this.p, to) : this.yaw;
      if (d <= left) { this.p = [...to]; this.path.shift(); left -= d; continue; }
      this.p = this.p.map((c, k) => c + (to[k] - c) * left / d);
      left = 0;
    }
    if (!this.path.length) this.path = null;
  }

  drives(car, dt) {
    const go = this.drive, to = go?.way[0];
    let v = 0;
    if (to) {
      const d = flat(car.p, to), far = go.way.slice(1).reduce(([sum, was], p) => [sum + flat(was, p), p], [d, to])[0];
      // it slows down before the end and in a bend
      const turn = Math.abs(Math.atan2(Math.sin(yawTo(car.p, to) - car.yaw), Math.cos(yawTo(car.p, to) - car.yaw)));
      const most = Math.min(go.speed, Math.sqrt(6 * far) + 0.5, turn > 0.5 ? 5 : Infinity);
      v = Math.min(most, (car.speed ?? 0) + 4 * dt);
      const m = Math.min(v * dt, d);
      if (d > 0.05) {
        const want = yawTo(car.p, to), off = Math.atan2(Math.sin(want - car.yaw), Math.cos(want - car.yaw));
        car.yaw += Math.max(-2 * dt, Math.min(2 * dt, off));
        car.p = car.p.map((c, k) => c + (to[k] - c) * m / d);
      }
      if (d - m < 0.5) go.way.shift();
      if (!go.way.length) { this.drive = null; v = 0; }
      this.runsOver(car, v);
    }
    car.speed = v;
    const f = new DataView(new ArrayBuffer(36)), half = car.yaw / 2, way = [-Math.sin(car.yaw), 0, -Math.cos(car.yaw)];
    f.setUint8(0, 6);
    f.setUint8(1, car.c);
    car.p.forEach((c, k) => f.setInt32(2 + 4 * k, Math.round(c * 100), true));
    [0, Math.sin(half), 0, Math.cos(half)].forEach((c, k) => f.setInt16(14 + 2 * k, Math.round(c * 32767), true));
    way.forEach((c, k) => f.setInt16(22 + 2 * k, Math.round(c * v * 100), true));
    f.setUint8(29, v ? 60 : 20);
    f.setUint8(30, v ? 16 : 0);
    f.setUint8(31, v ? 2 : 255);
    for (let k = 32; k < 36; k++) f.setUint8(k, car.kind === BTR ? 0x77 : 22);
    this.send(f.buffer);
  }

  runsOver(car, v) {
    if (v < 2) return;
    const [w, l] = car.kind === BTR ? [1.9, 4] : [1.2, 2.5];
    for (const z of this.zombies.values()) {
      if (dist(z.p, car.p) > 6 || now() - (z.struck ?? 0) < 1) continue;
      const dx = z.p[0] - car.p[0], dz = z.p[2] - car.p[2], side = dx * Math.cos(car.yaw) - dz * Math.sin(car.yaw), along = dx * Math.sin(car.yaw) + dz * Math.cos(car.yaw);
      if (Math.abs(side) > w || Math.abs(along) > l) continue;
      z.struck = now();
      this.send({ t: 'zrun', c: car.c, z: z.id, v, s: Math.max(-1, Math.min(1, side / w)), w: 0 });
    }
  }

  /** The zombies that the server gave to this bot: straight to their target, through all walls but sandbags. */
  leads(t, dt) {
    const mine = [...this.zombies.values()].filter((z) => z.own === this.id && !z.asleep && !z.rides);
    for (let from = 0; from < mine.length; from += 50) {
      const part = mine.slice(from, from + 50), f = new DataView(new ArrayBuffer(2 + 17 * part.length));
      f.setUint8(0, 9);
      f.setUint8(1, part.length);
      part.forEach((z, k) => {
        const mode = this.leadsOne(z, t, dt), o = 2 + 17 * k;
        f.setUint16(o, z.id, true);
        z.p.forEach((c, a) => f.setInt32(o + 2 + 4 * a, Math.round(c * 100), true));
        f.setInt16(o + 14, Math.round(z.yaw * 1e4), true);
        f.setUint8(o + 16, mode);
      });
      this.send(f.buffer);
    }
  }

  leadsOne(z, t, dt) {
    if (t < (z.stands ?? 0)) return RISE;
    if (z.act && z.act[0] !== HUNT) return WALK;
    const prey = z.tgt && (this.folk.get(z.tgt) ?? this.turrets.get(z.tgt)), car = !prey && this.seat && this.cars.get(this.seat.c);
    if (!prey && !this.alive) return WALK;
    const [slow, reach, rest] = MOVES[z.k] ?? MOVES[0], crawl = z.k === CRAWLER || (z.lost & 24) !== 0;
    let to = prey?.p ?? this.p, near = reach * 0.8 + (car ? 0.8 : 0), clip = null;
    if (car?.kind === BTR && z.k === BRUTE) {
      // he goes to the start of a blow, and the server decides about it
      [to, clip] = WORLD.brute.map((c) => [outOf(car, c.at), c]).sort((a, b) => dist(a[0], z.p) - dist(b[0], z.p))[0];
      near = 0.3;
    }
    const d = dist(z.p, to);
    z.yaw = yawTo(z.p, prey?.p ?? this.p);
    if (d > near) {
      const m = Math.min((crawl ? 1 : slow) * dt, d) / d, next = z.p.map((c, a) => c + (to[a] - c) * m), wall = this.wallAt(next);
      if (!wall) { z.p = next; return crawl ? CRAWL : slow > 3 ? RUN : WALK; }
      if (t - (z.beat ?? 0) > rest) { z.beat = t; this.send({ t: 'zwall', z: z.id, b: wall }); }
      return BEATS;
    }
    if (t - (z.beat ?? 0) < (clip ? 1.5 : rest)) return WALK;
    z.beat = t;
    if (clip) this.send({ t: 'heave', z: z.id, c: car.c, do: clip.act, side: clip.side, f: clip.f });
    else {
      this.send({ t: 'zatk', z: z.id, a: 0 });
      setTimeout(() => this.send({ t: 'zhit', z: z.id, id: prey ? z.tgt : this.id, a: 0 }), 300);
    }
    return BEATS;
  }

  /** The sandbag wall at `p` (straight pieces of 2 m). */
  wallAt(p) {
    for (const [id, w] of this.walls) {
      if (w.hp <= 0 || Math.abs(w.p[0] - p[0]) > 2 || Math.abs(w.p[2] - p[2]) > 2) continue;
      const x = p[0] - w.p[0], z = p[2] - w.p[2], along = x * Math.cos(w.yaw) - z * Math.sin(w.yaw), side = x * Math.sin(w.yaw) + z * Math.cos(w.yaw);
      if (Math.hypot(Math.max(Math.abs(along) - 1, 0), side) < 0.5) return id;
    }
    return 0;
  }

  /** The eyes of the squads, the free people and the turrets near the bot, as a page: without them nobody of them shoots. */
  watches(t) {
    if (!this.alive || t - (this.watched ?? 0) < 0.5) return;
    this.watched = t;
    const awake = [...this.zombies.values()].filter((z) => !z.asleep && t >= (z.stands ?? 0));
    const seen = (f) => awake.filter((z) => dist(z.p, f.p) < 60).sort((a, b) => dist(a.p, f.p) - dist(b.p, f.p)).slice(0, 6).map((z) => z.id);
    const squad = this.eyes && [...this.folk.values()].filter((f) => f.sec === this.eyes).slice(0, 4);
    if (squad?.length) this.send({ t: 'fsee', s: this.eyes, l: squad.map((f) => [f.id, seen(f)]) });
    const free = [...this.folk.values()].filter((f) => !f.sec && dist(f.p, this.p) < 80).slice(0, 6);
    // `corner`: a person has no line where he stands, only when he leans out of this place
    const offer = (f) => { const p = this.corner?.(f); return p && dist(p, f.p) > 0.6; };
    if (free.length) this.send({ t: 'fsee', s: '', l: free.map((f) => [f.id, offer(f) ? [] : seen(f)]), ...(this.corner && { c: free.filter(offer).map((f) => [f.id, ...this.corner(f)]) }) });
    if (!this.turrets.size) return;
    this.send({ t: 'turkeep', l: [...this.turrets.keys()].slice(0, 40) });
    for (const g of this.turrets.values()) {
      const def = this.turretKinds?.[g.k];
      if (g.keeper !== this.id || g.st !== 'scan' || !def) continue;
      const [best] = awake.map((z) => [dist(z.p, g.p), z]).filter(([d, z]) => d < def.range && d > Math.max(def.least, 1) && Math.abs(Math.atan2(Math.sin(yawTo(g.p, z.p) - g.yaw), Math.cos(yawTo(g.p, z.p) - g.yaw))) < def.arc * Math.PI / 360).sort((a, b) => a[0] - b[0]);
      if (best) this.send({ t: 'turfire', g: g.id, z: best[1].id });
    }
  }

  // ---- shots

  /** The gun that fires now: the own one, or that of the BTR for the gunner. */
  gun() {
    const car = this.seat && this.cars.get(this.seat.c);
    if (car?.kind === BTR && (this.seat.s === 2 || (this.seat.s === 0 && !car.seats[2]))) {
      const w = this.fire?.weapon >= KPVT ? this.fire.weapon : KPVT;
      return { w, def: this.vguns?.[w - KPVT], rounds: car.gun || (car.belt?.[w - KPVT] ?? 0) > now() ? 0 : car.arms?.[w - KPVT] ?? 0, up: 2.2, car };
    }
    const w = this.weapon;
    return { w, def: this.weapons?.[w], rounds: this.ammo[w] ?? 0, up: 1.6 };
  }

  target() {
    const f = this.fire, want = f.target;
    if (typeof want === 'number') return this.zombies.get(want);
    let best = null;
    for (const z of this.zombies.values()) {
      if (want !== 'nearest' && kindOf(z.k) !== want && !(want === 'boss' && z.k >= BRUTE)) continue;
      if (now() < (z.stands ?? 0)) continue;
      const d = dist(z.p, this.p);
      if (d < f.range && (!best || d < best.d)) best = { d, z };
    }
    return best?.z;
  }

  shoots(t) {
    const f = this.fire, g = this.gun();
    if (!g.def || t < (f.ready ?? 0) || t - (f.at ?? 0) < g.def.cd * 1.05) return;
    if (g.rounds < 1) {
      // `loads` belongs to the bot and not to one action: a short `shoot` must not begin the reload again and again
      if (g.car) {
        // an empty belt changes by itself, but the server can have a round left that this count does not have
        if (!g.car.gun && (g.car.belt?.[g.w - KPVT] ?? 0) <= t && t - (this.loads?.at ?? 0) > 1) { this.loads = { at: t }; this.send({ t: 'reload', w: g.w }); }
        return;
      }
      if (this.loads?.w !== g.w) { this.loads = { w: g.w, at: t + g.def.reload }; this.send({ t: 'reload', w: g.w }); }
      if (t < this.loads.at) return;
      this.loads = null;
      this.ammo[g.w] = g.def.mag;
      return;
    }
    const z = this.target();
    if (!z) return;
    if (z.id !== f.on) { f.on = z.id; f.ready = t + f.skill.react / 1000; if (f.skill.react) return; }
    const o = [this.p[0], this.p[1] + g.up, this.p[2]], head = Math.random() < f.skill.head, p = [z.p[0], z.p[1] + (z.k === CRAWLER ? 0.3 : head ? 1.65 : 1), z.p[2]], l = dist(o, p);
    if (l > g.def.range) return;
    const hit = Math.random() < f.skill.hit, s = this.s = (this.s ?? 0) + 1;
    this.yaw = yawTo(this.p, z.p);
    this.pitch = Math.asin((p[1] - o[1]) / l);
    const d = o.map((c, k) => (p[k] - c) / l), row = g.car ? null : GUNS[g.w], z_ = hit && { z: [z.id, head ? 1 : 0] };
    if (row?.lob) {
      (this.lobs ??= []).push({ p: hit ? p : p.map((c, k) => c + (k === 1 ? 0 : 5)), ms: 1000 * l / row.lob });      // `lob` has its number
      this.send({ t: 'fire', w: g.w, o, d });
    } else {
      this.send({ t: 'fire', w: g.w, o, d, s });
      // a pellet counts on its line: those that pass the chest at most 0.3 m away hit
      if (row?.pellets) this.send({ t: 'pelt', s, r: Array.from({ length: row.pellets }, (_, i) => {
        const at = pelletWay(d, s, i, row).map((c, k) => o[k] + c * l);
        return { i, p: at, ...(dist(at, p) < 0.3 && z_) };
      }) });
      else this.send({ t: 'land', s, p, ...z_ });
    }
    f.at = t;
    f.shots++;
    this.stats.shots++;
    if (hit) { f.hits++; this.stats.hits++; }
    if (g.car) g.car.arms[g.w - KPVT]--; else this.ammo[g.w]--;
  }
}

/** The way of pellet `i` of shot `s`: `Fan::way` of the server, `Ballistics.pellet_way` of the game. */
export function pelletWay(d, s, i, { pellets, spread }) {
  const dice = (k) => {
    let x = (Math.imul(s, 0x9E3779B1) + Math.imul(i, 0x85EBCA77) + Math.imul(k, 0xC2B2AE3D)) >>> 0;
    x = Math.imul(x ^ (x >>> 15), 0x2C1B3C6D) >>> 0;
    x = Math.imul(x ^ (x >>> 12), 0x297A2D39) >>> 0;
    return ((x ^ (x >>> 15)) >>> 0) / 2 ** 32;
  };
  const r = spread * Math.sqrt((i + dice(0)) / pellets), a = i * 2.399963 + dice(1) * 1.2, flat = Math.hypot(d[0], d[2]);
  const right = flat > 1e-3 ? [-d[2] / flat, 0, d[0] / flat] : [1, 0, 0];
  const up = [right[1] * d[2] - right[2] * d[1], right[2] * d[0] - right[0] * d[2], right[0] * d[1] - right[1] * d[0]];
  const v = d.map((c, k) => c + r * (Math.cos(a) * right[k] + Math.sin(a) * up[k])), long = Math.hypot(...v);
  return v.map((c) => c / long);
}

/** What the bot does with each event of the server. */
const ON = {
  lob(e) {
    const mine = e.by === this.id && this.lobs?.shift();
    if (mine) setTimeout(() => this.send({ t: 'gboom', id: e.id, p: mine.p, v: [] }), mine.ms);
  },
  welcome(e) {
    // an old server does not know `room`: then this is the game of the players, and the bot must not be there
    if (this.room && e.room !== this.expected) {
      this.refusal = 'the server let the bot into the live game and not into the test room (it does not know rooms), so the bot left at once';
      this.ws.close();
      return;
    }
    this.id = e.id;
    this.welcomed = { room: e.room, bytes: JSON.stringify(e).length };
    Object.assign(this, { env: e.env ?? {}, weapons: e.weapons, vguns: e.vguns, turretKinds: e.turretkinds?.kinds, prices: e.prices, dealers: e.dealers ?? [] });
    for (const p of e.players ?? []) if (p.id !== e.id) this.players.set(p.id, { ...this.players.get(p.id), name: p.name });
    for (const c of [...e.cars ?? [], ...e.bases ?? []]) this.car(c);
    for (const z of e.zombies ?? []) this.zombie(z);
    for (const f of e.folk ?? []) this.folk.set(f.id, f);
    for (const w of e.works ?? []) this.wall(w);
    for (const g of e.turrets ?? []) this.turrets.set(g.id, g);
    for (const h of e.burrows ?? []) this.burrows.set(h.id, h);
    for (const h of e.heaves ?? []) this.heaves.set(h.z, h);
    for (const r of e.war?.rows ?? []) this.sectors.set(r[0], r);
    for (const [id, stage] of e.war?.stages ?? []) this.stages.set(id, stage);
    for (const s of e.assaults ?? []) this.fights.set(s.sec, s);
    for (const b of e.roadblocks ?? []) this.blocks.set(`${b.a}-${b.b}`, b);
    this.note('welcome', { id: e.id, room: e.room, zombies: this.zombies.size, players: this.players.size });
  },
  stale(e) { this.refusal = `the server has protocol ${e.v}, this tool ${WORLD.proto}, or the houses changed. Run "bun tools/mcp/world_data.mjs <server repository>" on the new state of the server`; },
  noroom() { this.refusal = 'the test room is closed or unknown: room_list has the open ones, room_create makes one'; },
  full() { this.refusal = 'the room is full'; },
  auth(e) { if (!e.ok) this.refusal = `the server refused the name (${e.why}): use another name`; },
  pong(e) { this.ping = Math.round(performance.now() - e.c); },
  env(e) { Object.assign(this.env, e); },
  joined(e) { this.players.set(e.id, { name: e.name }); this.note('joined', { id: e.id, name: e.name }); },
  left(e) { this.note('left', { id: e.id, name: this.players.get(e.id)?.name }); this.players.delete(e.id); },
  spawn(e) {
    if (e.id !== this.id) return;
    this.loads = null;
    this.p = [...e.p]; this.yaw = e.yaw; this.alive = true; this.hp = 100; this.path = null;
    this.note('spawn', { p: metres(e.p) });
  },
  inv(e) { Object.assign(this, { hp: e.hp, armor: e.armor, ammo: e.ammo }); },
  hurt(e) { this.stats.hurt += e.dmg; this.hp = Math.max(0, this.hp - e.dmg); },
  kill(e) {
    if (e.id !== this.id) return;
    this.alive = false; this.path = null; this.drive = null; this.fire = null; this.stats.deaths++;
    this.note('death', { by: e.by, w: e.w });
  },
  purse(e) { const { t, ...rest } = e; this.purse = rest; this.bought = e.why === 'buy' ? now() : this.bought; if (e.gain) this.note('money', { gain: e.gain, why: e.why, money: e.money }); },
  nobuy(e) { this.refused = e.why; this.note('nobuy', { i: e.i, why: e.why }); },
  zspawn(e) { e.z.forEach((z) => this.zombie(z)); const boss = e.z.filter((z) => z.k >= BRUTE); for (const z of boss) this.note('boss', { id: z.id, who: kindOf(z.k), hp: z.hp, p: metres(z.p) }); },
  zown(e) { for (const [id, own] of e.z) { const z = this.zombies.get(id); if (z) { z.own = own; if (own) z.walk = null; } } },
  ztgt(e) { for (const [id, tgt] of e.z) if (this.zombies.has(id)) this.zombies.get(id).tgt = tgt; },
  zactivity(e) { for (const [id, ...act] of e.z) { const z = this.zombies.get(id); if (z) { z.act = act; z.walk = act[3]; } } },
  zwake(e) { if (this.zombies.has(e.z)) this.zombies.get(e.z).asleep = false; },
  zgone(e) { e.z.forEach((id) => this.zombies.delete(id)); },
  zhurt(e) {
    const z = this.zombies.get(e.z);
    if (!z) return;
    if (e.by === this.id) this.stats.damage += Math.max(0, z.hp - e.hp);
    Object.assign(z, { hp: e.hp, lost: e.lost, asleep: false });
  },
  zdie(e) {
    const z = this.zombies.get(e.z);
    if (e.by === this.id) { this.stats.kills++; if (z) this.stats.damage += z.hp; }
    if (z?.k >= BRUTE) this.note('boss dead', { id: e.z, who: kindOf(z.k), by: e.by });
    this.zombies.delete(e.z);
  },
  heave(e) {
    const z = this.zombies.get(e.z);
    if (z) z.rides = e.st === 0;
    this.note('heave', { z: e.z, c: e.c, do: ['swing', 'turn over', 'gun'][e.do], st: ['begins', 'broken off', 'hits'][e.st] });
  },
  gun(e) { if (this.cars.has(e.c)) this.cars.get(e.c).gun = e.broken; this.note('gun', { c: e.c, broken: e.broken }); },
  cbase(e) { this.car({ c: e.c, kind: 0, p: e.home.slice(0, 3), q: null, home: e.home, seats: [0, 0, 0, 0, 0], auth: 0, hp: 600, st: 0, base: true, paint: e.paint }); this.note('base car', { c: e.c, p: metres(e.home.slice(0, 3)) }); },
  cbaseoff(e) { this.cars.delete(e.c); this.note('base car gone', { c: e.c }); },
  cspawn(e) { const c = this.cars.get(e.c); if (c) Object.assign(c, { p: e.home.slice(0, 3), yaw: e.home[3], st: 0, hp: c.kind === BTR ? 1500 : 600, seats: c.seats.map(() => 0) }); },
  seat(e) {
    const c = this.cars.get(e.c);
    if (c) c.seats[e.s] = e.id;
    if (e.id === this.id) this.seat = { c: e.c, s: e.s };
    else if (this.seat?.c === e.c && this.seat.s === e.s) { this.seat = null; this.drive = null; }
  },
  throw(e) { if (e.id === this.id) { this.seat = null; this.drive = null; this.note('thrown out', { c: e.c }); } },
  cauth(e) { if (this.cars.has(e.c)) this.cars.get(e.c).auth = e.id; },
  cdmg(e) { const c = this.cars.get(e.c); if (!c) return; if (this.seat?.c === e.c) this.note('vehicle hurt', { c: e.c, hp: e.hp }); c.hp = e.hp; },
  cfire(e) { if (this.cars.has(e.c)) this.cars.get(e.c).st = 1; this.note('vehicle burns', { c: e.c, left: e.left }); },
  cboom(e) { if (this.cars.has(e.c)) this.cars.get(e.c).st = 2; this.note('vehicle exploded', { c: e.c }); },
  carms(e) { const c = this.cars.get(e.c); if (c) { c.arms = [...e.ammo]; c.belt = e.left.map((s) => now() + s); } },
  shove(e) { if (this.cars.get(e.c)?.auth === this.id) this.note('shove', { c: e.c, not: 'a bot has no physics: the car stays' }); },
  folk(e) { e.list.forEach((f) => this.folk.set(f.id, { ...this.folk.get(f.id), ...f })); },
  fmove(e) { for (const [id, ...p] of e.f) if (this.folk.has(id)) this.folk.get(id).p = p.slice(0, 3); },
  fpose(e) { for (const [id, pose, post] of e.l) { const f = this.folk.get(id); if (f) { f.pose = [pose, post]; if (pose >= 6) this.note('corner', { f: id, pose: pose === 6 ? 'beside it' : 'leans out', side: post ? 'right' : 'left' }); } } },
  fshot(e) { this.folkShots.set(e.f, (this.folkShots.get(e.f) ?? 0) + 1); },
  fgone(e) { this.note('person gone', { f: e.f, why: e.why }); this.folk.delete(e.f); },
  fwatch(e) { if (e.on) this.eyes = e.sec; else if (this.eyes === e.sec) this.eyes = null; },
  bnew(e) { e.b.forEach((w) => this.wall(w)); if (e.b[0][8] === 1) this.built = e.b[0][0]; },
  bhp(e) { for (const [id, hp, sacks] of e.l) if (this.walls.has(id)) Object.assign(this.walls.get(id), { hp, sacks }); },
  bgone(e) { for (const [id] of e.l) this.walls.delete(id); },
  bno(e) { this.refused = e.why; this.note('no wall', { why: e.why }); },
  turret(e) { for (const g of e.list) { this.turrets.set(g.id, { ...this.turrets.get(g.id), ...g }); if (g.me) this.put = g.id; } },
  turs(e) { for (const [id, hp, n, box, heat, kills, st] of e.l) if (this.turrets.has(id)) Object.assign(this.turrets.get(id), { hp, n, box, heat, kills, st }); },
  turown(e) { for (const [id, own] of e.l) if (this.turrets.has(id)) this.turrets.get(id).keeper = own; },
  turgone(e) { this.turrets.delete(e.g); },
  noturret(e) { this.refused = e.why; this.note('no turret', { why: e.why }); },
  burrow(e) { for (const h of e.b) this.burrows.set(h.id, h); },
  sector(e) {
    const was = this.sectors.get(e.row[0])?.[1];
    this.sectors.set(e.row[0], e.row);
    if (was !== e.row[1]) this.note('sector', { id: e.row[0], was, now: e.row[1] });
    if (!e.stage) return;
    const old = this.stages.get(e.row[0]);
    this.stages.set(e.row[0], e.stage);
    if (old?.n !== e.stage.n || e.stage.why) this.note('stage', { id: e.row[0], n: e.stage.n, holes: e.stage.holes, zombies: e.stage.zombies, why: e.stage.why });
  },
  siege(e) {
    const was = this.fights.get(e.sec ?? '');
    this.fights.set(e.sec ?? '', e);
    if (was?.st !== e.st || was?.wave !== e.wave) this.note('fight', { sec: e.sec, st: e.st, wave: e.wave, waves: e.waves, total: e.total, lives: e.lives, why: e.why });
  },
  assault_end(e) { this.ended = e; this.note('assault end', { sec: e.sec, won: e.won, why: e.why, killed: e.killed, time: Math.round(e.time) }); },
  local(e) { const { t, ...rest } = e; this.locals.set(e.id, rest); this.note('local event', { k: e.k, sec: e.sec, c: e.c, p: metres(e.p), cause: e.cause, why: e.why }); },
  roadblock(e) { const { t, ...rest } = e; this.blocks.set(`${e.a}-${e.b}`, rest); this.note('road block', { a: e.a, b: e.b, left: e.left, p: metres(e.p) }); },
  dealer(e) { const d = this.dealers.find((x) => x.s === e.s); if (d) d.open = e.open; },
  gren(e) { if (e.by === this.id) this.thrown = { id: e.id, fuse: e.fuse, at: now() }; },
  say(e) { this.note('says', { text: e.text, radio: e.radio }); },
};

Object.assign(Bot.prototype, {
  zombie(z) { this.zombies.set(z.id, { ...z, asleep: z.how > 1, stands: z.how === DIGS ? now() + CLIMB_S : 0 }); },
  car(c) { this.cars.set(c.c, { ...c, yaw: c.q ? yawOf(c.q) : c.home[3], speed: 0 }); },
  wall([id, k, x, y, z, yaw, hp, sacks, own]) { this.walls.set(id, { k, p: [x, y, z], yaw, hp, sacks, own }); },
});

// ---- what an agent can ask for. Each action resolves with facts, or throws a Problem that says what to do.

const need = (v, what) => { if (v === undefined || v === null || v === '') throw new Problem(`This action needs "${what}".`); return v; };
const lives = (b) => { if (!b.alive) throw new Problem('The bot is dead. It lives again about 5 s after its death: wait, and look with bot_see.'); };
const onFoot = (b) => { lives(b); if (b.seat) throw new Problem(`The bot sits in vehicle ${b.seat.c}. Use do=leave_vehicle first.`); };
const free = (b, stop) => { if (stop()) throw new Problem('The action was stopped.'); if (b.closed) throw new Problem(b.closed); };

export const ACTIONS = {
  async walk(b, a, stop) {
    onFoot(b);
    const to = place(need(a.to, 'to')), r = route(b.p, to), pace = SPEEDS[a.pace ?? 'jog'];
    b.pace = pace;
    b.path = r.way.map((p) => [...p]);
    const path = b.path, s = r.m / pace;
    while (b.path === path && b.alive) { if (stop()) b.path = null; await pause(0.1); if (b.closed) throw new Problem(b.closed); }
    return { at: metres(b.p), arrived: flat(b.p, to) < 1.5, metres: Math.round(r.m), planned_s: Math.round(s), ...(r.houses && { note: `the way crosses ${r.houses} houses: a player must go round them` }), ...(!b.alive && { died: true }) };
  },
  async look(b, a) {
    lives(b);
    const to = a.target ? b.zombies.get(Number(a.target))?.p : place(need(a.to, 'to'));
    if (!to) throw new Problem(`There is no zombie ${a.target}: bot_see has the ids.`);
    b.yaw = yawTo(b.p, to);
    b.pitch = Math.atan2(to[1] - b.p[1] - 1.6, flat(b.p, to));
    return { yaw: Math.round(b.yaw * 100) / 100, pitch: Math.round(b.pitch * 100) / 100 };
  },
  async shoot(b, a, stop) {
    lives(b);
    const skill = { ...SKILLS[a.skill ?? 'normal'], ...(a.hit !== undefined && { hit: a.hit }) }, target = /^\d+$/.test(a.target ?? '') ? Number(a.target) : a.target ?? 'nearest';
    if (typeof target === 'number' && !b.zombies.has(target)) throw new Problem(`There is no zombie ${target}: bot_see has the ids.`);
    if (a.weapon !== undefined && a.weapon < KPVT) b.weapon = a.weapon;
    const kills = b.stats.kills, damage = b.stats.damage, fire = b.fire = { target, skill, weapon: a.weapon, range: a.range ?? 60, shots: 0, hits: 0 }, end = now() + (a.seconds ?? 15), t0 = now();
    while (b.fire === fire && b.alive && !stop() && now() < end && fire.shots < (a.rounds ?? Infinity) && !(typeof target === 'number' && !b.zombies.has(target))) {
      if (b.closed) throw new Problem(b.closed);
      await pause(0.1);
    }
    if (b.fire === fire) b.fire = null;
    return { shots: fire.shots, hits: fire.hits, kills: b.stats.kills - kills, damage: Math.round(b.stats.damage - damage), s: Math.round(now() - t0), ...(typeof target === 'number' && { target_dead: !b.zombies.has(target) }),
      ...(!fire.shots && { note: 'No round went out: no target in range, or the gun is empty, broken or not carried. A bot sees through houses, so walls are not the reason.' }), ...(!b.alive && { died: true }) };
  },
  async sit(b, a) {
    lives(b);
    const cars = [...b.cars.values()].filter((c) => !c.st), c = a.vehicle !== undefined ? b.cars.get(a.vehicle) : cars.sort((x, y) => dist(x.p, b.p) - dist(y.p, b.p))[0];
    if (!c) throw new Problem(`There is no vehicle ${a.vehicle}: bot_see near=vehicles has them.`);
    const inside = b.seat?.c === c.c;
    if (b.seat && !(inside && c.kind === BTR)) throw new Problem(`The bot sits in vehicle ${b.seat.c}. Use do=leave_vehicle first.`);
    if (!inside && dist(c.p, b.p) > 60) throw new Problem(`Vehicle ${c.c} is ${Math.round(dist(c.p, b.p))} m away at ${metres(c.p)}. Walk or teleport there first.`);
    if (!inside) { b.path = null; b.p = [c.p[0] + 2 * Math.cos(c.yaw), c.p[1], c.p[2] - 2 * Math.sin(c.yaw)]; await pause(0.2); }
    const s = a.seat ?? c.seats.indexOf(0);
    b.send({ t: 'sit', c: c.c, s });
    await b.until(() => b.seat?.c === c.c && b.seat.s === s, 3, `seat ${s} of vehicle ${c.c} (taken, or the vehicle burns, lies on its side or is under water)`);
    return { vehicle: c.c, kind: c.kind === BTR ? 'BTR' : 'car', seat: s, hp: c.hp };
  },
  async leave_vehicle(b) {
    if (!b.seat) return { note: 'The bot is on foot.' };
    const car = b.cars.get(b.seat.c);
    b.drive = null;
    b.send({ t: 'unsit' });
    await b.until(() => !b.seat, 3, 'the way out');
    if (car.auth === b.id) b.send({ t: 'crest', c: car.c });
    b.p = [car.p[0] + 2.5 * Math.cos(car.yaw), car.p[1], car.p[2] - 2.5 * Math.sin(car.yaw)];
    return { at: metres(b.p) };
  },
  async drive(b, a, stop) {
    lives(b);
    if (b.seat?.s !== 0) throw new Problem('The bot must be the driver: do=sit seat=0 first.');
    const car = b.cars.get(b.seat.c), to = place(need(a.to, 'to')), r = route(car.p, to, { vehicle: true }), hp = car.hp, t0 = now();
    await b.until(() => car.auth === b.id, 3, 'the server did not give the vehicle to the bot');
    const drive = b.drive = { way: r.way.map((p) => [...p]), speed: Math.min(a.speed ?? 40, 80) / 3.6 };
    while (b.drive === drive && b.alive) { if (stop()) b.drive = null; await pause(0.1); if (b.closed) throw new Problem(b.closed); }
    return { at: metres(car.p), arrived: flat(car.p, to) < 4, metres: Math.round(r.m), s: Math.round(now() - t0), hp: car.hp, hp_lost: hp - car.hp, note: 'without physics: no slope, wall or tree stops this vehicle' };
  },
  async throw(b, a) {
    onFoot(b);
    const k = GRENADES[a.item ?? 'f1'];
    if (k === undefined) throw new Problem(`item must be one of ${Object.keys(GRENADES).join(', ')}.`);
    const to = place(need(a.to, 'to')), o = [b.p[0], b.p[1] + 1.6, b.p[2]], T = Math.min(Math.max(dist(o, to) / 15, 0.6), 2.5), v = to.map((c, i) => (c - o[i]) / T + (i === 1 ? G * T / 2 : 0));
    if (Math.hypot(...v) > 27.5) throw new Problem(`${Math.round(flat(b.p, to))} m is too far: a throw reaches about 45 m.`);
    if (k === 3) { b.send({ t: 'light' }); await pause(0.4); b.send({ t: 'throw', k, o, v }); return { thrown: 'flare', to: metres(to) }; }
    b.thrown = null;
    b.send({ t: 'throw', k, o, v });
    const g = await b.until(() => b.thrown, 2, `the server took no throw (the bot has ${JSON.stringify(b.purse.gren)} of F-1, RGD-5, smoke; one in 0.8 s)`);
    const kills = b.stats.kills;
    await pause(T);
    b.send({ t: 'gmove', id: g.id, p: to, v: [0, 0, 0] });
    await pause(Math.max(0, g.fuse - T) + 0.05);
    b.send({ t: 'gboom', id: g.id, p: to, v: [] });
    await pause(0.5);
    return { thrown: a.item ?? 'f1', to: metres(to), kills: b.stats.kills - kills };
  },
  async plant(b, a) {
    onFoot(b);
    const at = a.to ? place(a.to) : [...b.p];
    if (dist(at, b.p) > 2.5) throw new Problem('A charge goes at most 2.5 m from the bot: walk there first.');
    b.send({ t: 'plant', p: at, n: [0, 1, 0], fuse: a.seconds ?? 5 });
    return { planted: metres(at), fuse_s: a.seconds ?? 5, note: 'go more than 9 m away' };
  },
  async buy(b, a) {
    onFoot(b);
    need(a.item, 'item');
    const shops = [...WORLD.places.filter((p) => p[1] === 'shop').map((p, s) => ({ s, p: [p[2], height(p[2], p[4]), p[4]] })), ...b.dealers.filter((d) => d.open)];
    const shop = shops.map((s) => [flat(s.p, b.p), s]).sort((x, y) => x[0] - y[0])[0];
    if (shop[0] > 6) throw new Problem(`The nearest dealer is ${Math.round(shop[0])} m away at ${metres(shop[1].p)}. Walk or teleport there first (at most 6 m).`);
    b.p = [b.p[0], shop[1].p[1], b.p[2]];
    await pause(0.2);
    const t = now();
    b.refused = null;
    b.send({ t: 'buy', s: shop[1].s, i: a.item });
    await b.until(() => b.refused || b.bought > t, 3, `no answer for "${a.item}" (the ids are in data_get name=arsenal)`);
    if (b.refused) throw new Problem(`The dealer refused: ${b.refused} (far, full = the bot has it, money, limit, shut). It has ${b.purse.money} Ls.`);
    return { bought: a.item, money: b.purse.money };
  },
  async build(b, a, stop) {
    onFoot(b);
    const yaw = a.yaw ?? b.yaw, at = a.to ? place(a.to) : [b.p[0] - 2.5 * Math.sin(yaw), b.p[1], b.p[2] - 2.5 * Math.cos(yaw)], item = a.item ?? 'straight';
    b.refused = b.built = b.put = null;
    if (PIECES[item] === undefined) {
      const k = b.turretKinds?.findIndex((x) => x.id === item) ?? -1;
      if (k < 0) throw new Problem(`item must be a wall (${Object.keys(PIECES).join(', ')}) or a turret (${b.turretKinds?.map((x) => x.id).join(', ') ?? 'none here'}).`);
      b.send({ t: 'turput', k, p: at, yaw });
      await b.until(() => b.put || b.refused, 7, 'the turret');
      if (b.refused) throw new Problem(`No turret there: ${b.refused}. It must be bought first, at most 4 m away and on free ground.`);
      return { turret: b.put, at: metres(at) };
    }
    b.send({ t: 'bplan', k: PIECES[item], p: at, yaw });
    await b.until(() => b.built || b.refused, 3, 'the plan of the wall');
    if (b.refused) throw new Problem(`No wall there: ${b.refused} (far, wait, sector = the horde has it, zone, room, limit, money).`);
    const id = b.built, full = () => (b.walls.get(id)?.hp ?? 0) >= [240, 180, 120, 300][PIECES[item]] - 0.5, end = now() + 25;
    while (!full() && now() < end && b.alive && !b.closed && !stop()) { b.send({ t: 'bwork', b: id, on: true }); await pause(0.3); }
    b.send({ t: 'bwork', b: id, on: false });
    return { wall: id, item, at: metres(at), hp: b.walls.get(id)?.hp ?? 0, whole: full(), money: b.purse.money };
  },
  async order(b, a) {
    lives(b);
    const s = need(a.sector, 'sector'), k = need(a.item, 'item');
    if (!['shoot', 'repair', 'back', 'front', 'watch'].includes(k)) throw new Problem('item must be shoot (with target = a zombie), repair (target = a wall), back, front or watch.');
    b.send({ t: 'forder', s, k, ...(k === 'shoot' && { z: Number(need(a.target, 'target')) }), ...(k === 'repair' && { b: Number(need(a.target, 'target')) }) });
    return { ordered: k, note: 'the bot must be within 30 m of the squad; one order in 5 s' };
  },
  async use(b, a, stop) {
    lives(b);
    const what = need(a.item, 'item'), hold = async (m, done, s) => {
      const end = now() + s, was = b.p;
      while (!done() && now() < end && b.alive && !stop()) { free(b, stop); b.send(m); await pause(0.4); }
      return { done: !!done(), s: Math.round(s - Math.max(0, end - now())), moved: b.p !== was };
    };
    const n = () => Number(need(a.target, 'target')), sec = () => need(a.sector, 'sector');
    switch (what) {
      case 'hole': {
        const h = Number(a.target ?? 0), hole = sectorOf(sec()).breach[h];
        if (hole && dist(hole.p, b.p) > 2.5) b.p = [...hole.p];
        return { hole: h, ...await hold({ t: 'dig', sector: a.sector, hole: h }, () => b.stages.get(a.sector)?.holes?.[h] === 0, a.seconds ?? 16) };
      }
      case 'flare': return hold({ t: 'flare', sector: sec() }, () => b.stages.get(a.sector)?.n === 4 || b.stages.get(a.sector)?.left > 0, a.seconds ?? 8);
      case 'ready': b.send({ t: 'ready', sector: sec() }); return { sent: true };
      case 'reload': b.send({ t: 'reload', w: b.weapon }); await pause(b.weapons?.[b.weapon]?.reload ?? 2.5); b.ammo[b.weapon] = b.weapons?.[b.weapon]?.mag; return { rounds: b.ammo[b.weapon] };
      case 'weapon': b.weapon = n(); return { weapon: b.weapon };
      case 'door': b.send({ t: 'set', k: 'door', i: n(), v: a.value ?? 1.6 }); return { sent: true };
      case 'switch': b.send({ t: 'set', k: 'sw', i: n(), v: a.value ?? 1 }); return { sent: true };
      case 'lift': await pause(4); b.send({ t: 'lift', f: n() }); await pause(0.5); return { person: b.folk.get(n())?.st };
      case 'lead': b.send({ t: 'lead', f: n() }); await pause(0.5); return { person: b.folk.get(n())?.st };
      case 'crate': b.send({ t: 'crateuse', id: n() }); return { sent: true };
      case 'ammo': b.send({ t: 'fammo', s: sec() }); await pause(0.5); return { money: b.purse.money };
      case 'detonator': b.send({ t: 'det' }); return { sent: true };
      case 'repair_vehicle': {
        const c = n();
        b.send({ t: 'vhold', c, do: a.value ?? 3, on: true });
        await pause(a.seconds ?? 10);
        b.send({ t: 'vhold', c, do: a.value ?? 3, on: false });
        return { hp: b.cars.get(c)?.hp };
      }
      default: throw new Problem('item must be hole, flare, ready, reload, weapon, door, switch, lift, lead, crate, ammo, detonator or repair_vehicle.');
    }
  },
  async send(b, a) {
    const m = need(a.message, 'message');
    if (typeof m.t !== 'string' || m.t === 'join') throw new Problem('message must be one JSON event of the protocol with the field "t", and not "join".');
    b.send(m);
    await pause(0.5);
    if (b.closed) throw new Problem(`${b.closed}. The server ends a link for an event that it cannot read: compare the fields with docs_search "${m.t}".`);
    return { sent: m.t };
  },
  async stop(b) { b.path = b.drive = b.fire = null; return { at: metres(b.p) }; },
};

/** What the bot knows now, in short lists. */
export function see(b, { near = 'all', radius = 100, limit = 15, since = 0 } = {}) {
  const by = (list, f) => list.filter((x) => x.p && dist(x.p, b.p) <= radius).map((x) => [dist(x.p, b.p), x]).sort((x, y) => x[0] - y[0]).slice(0, limit).map(([d, x]) => ({ ...f(x), p: metres(x.p), m: Math.round(d * 10) / 10 }));
  const want = (k) => near === 'all' || near === k, count = (list) => list.filter((x) => x.p && dist(x.p, b.p) <= radius).length;
  const zombies = [...b.zombies.values()], cars = [...b.cars.values()], folk = [...b.folk.values()];
  const g = b.spec ? null : b.gun();
  return {
    bot: { name: b.name, id: b.id, room: b.room ? b.welcomed?.room : undefined, spectator: b.spec || undefined, link: b.closed ?? 'open', ping_ms: b.ping, kb_in: Math.round(b.bytes.in / 1024), kb_out: Math.round(b.bytes.out / 1024) },
    me: b.spec ? { p: metres(b.p) } : { alive: b.alive, hp: b.hp, armor: b.armor, p: metres(b.p), weapon: g.w, rounds: g.rounds, money: b.purse.money, grenades: b.purse.gren, seat: b.seat ?? undefined, busy: b.task?.name, ...b.stats, unknown: undefined },
    env: { hour: b.env.hour === undefined ? undefined : Math.round((b.env.hour % 24) * 10) / 10, weather: ['clear', 'cloudy', 'overcast', 'drizzle', 'rain', 'fog', 'wet snow'][b.env.weather] },
    counts: { radius_m: radius, zombies: count(zombies), zombies_all: zombies.length, players: b.players.size, people: count(folk), vehicles: count(cars) },
    ...(want('zombies') && { zombies: by(zombies, (z) => ({ id: z.id, kind: kindOf(z.k), hp: z.hp, asleep: z.asleep || undefined, mine: z.own === b.id || undefined })) }),
    ...(want('people') && { people: by(folk, (f) => ({ id: f.id, name: f.name, hp: f.hp, st: f.st, sector: f.sec })) }),
    ...(want('vehicles') && { vehicles: by(cars, (c) => ({ id: c.c, kind: c.kind === BTR ? 'BTR' : 'car', hp: c.hp, state: ['ok', 'burns', 'wreck'][c.st], seats: c.seats.join() , base: c.base })) }),
    ...(want('players') && { players: by([...b.players].map(([id, p]) => ({ id, ...p })), (p) => ({ id: p.id, name: p.name, alive: p.alive })) }),
    ...(near === 'walls' && { walls: by([...b.walls].map(([id, w]) => ({ id, ...w })), (w) => ({ id: w.id, kind: Object.keys(PIECES)[w.k], hp: w.hp })) }),
    ...(near === 'turrets' && { turrets: by([...b.turrets.values()], (t) => ({ id: t.id, kind: b.turretKinds?.[t.k]?.id, hp: t.hp, st: t.st, rounds: t.n })) }),
    ...(near === 'holes' && { holes: by([...b.burrows.values()], (h) => ({ id: h.id, st: h.st })) }),
    ...(near === 'sectors' && { sectors: Object.fromEntries([...b.sectors.values()].map((r) => [r[0], `${r[1]} S=${r[2]} D=${r[3]}`])) }),
    stages: b.stages.size ? Object.fromEntries(b.stages) : undefined,
    fights: [...b.fights.values()].filter((f) => f.st !== 'idle').map((f) => ({ sector: f.sec, st: f.st, wave: `${f.wave}/${f.waves}`, left: f.left, lives: f.lives })),
    events: b.log.filter((e) => e.n > since).slice(-limit), next_since: b.n,
  };
}
