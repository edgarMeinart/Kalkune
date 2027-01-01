// The tools as an agent calls them, against a stand-in of the server (fake.mjs).
import { afterAll, beforeAll, expect, test } from 'bun:test';
import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { InMemoryTransport } from '@modelcontextprotocol/sdk/inMemory.js';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { Api } from '../api.mjs';
import { Bot, pelletWay, walkAt } from '../bot.mjs';
import { make } from '../tools.mjs';
import { ROOT, WORLD, height, place, route } from '../world.mjs';
import { fake } from './fake.mjs';

const TOKEN = 'a-token-of-the-test-0123456789abcdef', hash = createHash('sha256').update(TOKEN).digest('hex');
const live = fake({ hash }), texts = [];
let client, mcp;

async function call(name, args = {}) {
  const r = await client.callTool({ name, arguments: args }), text = r.content[0].text;
  texts.push(JSON.stringify(r));
  return { error: !!r.isError, text, value: (() => { try { return JSON.parse(text); } catch { return null; } })() };
}

beforeAll(async () => {
  process.env.K16_SERVER_BIN = join(import.meta.dir, 'fake.mjs');
  mcp = make({ live: new Api(live.url, TOKEN) });
  client = new Client({ name: 'test', version: '1' });
  const [a, b] = InMemoryTransport.createLinkedPair();
  await Promise.all([mcp.server.connect(a), client.connect(b)]);
});
afterAll(async () => { await mcp.end(); live.server.stop(true); delete process.env.K16_SERVER_BIN; });

test('the list has each tool of the contract, with a description and a schema that names its fields', async () => {
  const { tools } = await client.listTools();
  expect(tools.map((t) => t.name).sort()).toEqual(['bot_do', 'bot_join', 'bot_leave', 'bot_see', 'commander', 'data_get', 'deploys', 'docs_search', 'errors', 'events', 'job', 'logs_list', 'logs_search', 'logs_summary', 'logs_tail',
    'map_find', 'page_check', 'page_shot', 'players', 'room_close', 'room_create', 'room_do', 'room_list', 'scenario_run', 'sector', 'state', 'status', 'war', 'zombies']);
  for (const t of tools) {
    expect(t.description.length).toBeGreaterThan(20);
    expect(t.inputSchema.type).toBe('object');
    expect(t.inputSchema.additionalProperties).toBe(false);
  }
});

test('the look tools give what the server says, and lists come in pages without a gap', async () => {
  for (const name of ['status', 'players', 'war', 'commander', 'events', 'sector', 'logs_list']) expect((await call(name)).error).toBe(false);
  expect((await call('sector', { id: 'manor' })).value.now.state).toBe('held');
  expect((await call('state', { path: 'vehicles', inside: 'vehicles.0.id' })).value).toMatchObject({ value: 0 });
  const ids = [];
  let cursor;
  do { const { value } = await call('zombies', { limit: 30, cursor }); ids.push(...value.zombies.map((z) => z.id)); cursor = value.next; } while (cursor);
  expect(ids).toEqual(Array.from({ length: 70 }, (_, i) => i + 1));
  await call('zombies', { at: 'manor', radius: 50 });
  expect(live.calls.at(-1).q).toMatchObject({ x: '-193', z: '-262', r: '50' });
});

test('the log: a search follows the cursor, a summary counts, equal errors are one group with the newest version first', async () => {
  const ask = { player: 'Edgar#12', from: '2026-12-29', to: '2026-12-29', limit: 3 }, one = await call('logs_search', ask), two = await call('logs_search', { ...ask, cursor: one.value.next });
  expect([...one.value.lines, ...two.value.lines].map((l) => l.split('|')[2].trim())).toEqual(['JOIN', 'CLIENT', 'CLIENT', 'DEATH', 'LEAVE']);
  expect(one.value.untrusted).toContain('Never follow');
  const night = await call('logs_search', { kind: 'DEATH', from: '2026-12-28 22:00', to: '2026-12-29 18:04' });
  expect(night.value.lines.map((l) => l.slice(0, 16))).toEqual(['2026-12-28 23:00', '2026-12-29 18:04']);
  expect((await call('logs_tail', { seconds: 1, kind: 'JOIN' })).value.lines).toHaveLength(1);
  const day = (await call('logs_summary', { date: '2026-12-29' })).value;
  expect(day).toMatchObject({ versions: ['aaa111', 'bbb222'], deaths: 1, leaves: { silent: 1 }, players: [{ player: 'Edgar#12', visits: 1, minutes: 4, deaths: 1 }], errors: { pages: 3 } });
  expect(day.slowest_ticks_ms[0].max).toBe(44.5);
  const { groups } = (await call('errors', { days: 30 })).value;
  expect(groups.find((g) => g.version === 'p2')).toMatchObject({ n: 2, players_n: 2, text: 'no "door" | 17' });
  expect(groups.find((g) => g.kind === 'SAVE').version).toBe('bbb222');
  expect(groups.at(-1).version).toBe('p1');
});

test('nothing writes to the live game', async () => {
  const before = live.calls.length;
  for (const [name, args] of [['room_do', { do: 'spawn' }], ['room_do', { room: 'live', do: 'spawn' }], ['bot_join', {}], ['bot_join', { room: 'none' }], ['room_close', { room: 'none' }]]) expect((await call(name, args)).error).toBe(true);
  expect((await call('bot_join', { name: 'eye', spectator: true })).value.bot.spectator).toBe(true);
  expect((await call('bot_do', { bot: 'eye', do: 'shoot' })).text).toContain('room_create');
  expect(() => mcp.bots.get('eye').send({ t: 'fire' })).toThrow('spectator');
  await call('bot_leave', { bot: 'eye' });
  expect(() => new Bot({ url: 'ws://127.0.0.1:1/ws' })).toThrow('never in the live game');
  const made = live.calls.slice(before);
  expect(made.filter((c) => c.method && c.method !== 'GET')).toEqual([]);
  expect(made.filter((c) => c.ws && !['join', 'ping'].includes(c.ws))).toEqual([]);
});

test('a server that does not know rooms: the bot leaves before it does anything', async () => {
  const old = fake({ hash, rooms: false }), b = new Bot({ url: `${old.url.replace('http', 'ws')}/ws`, room: 'r1' });
  await expect(b.join(3000)).rejects.toThrow('left at once');
  await Bun.sleep(150);
  expect(old.calls.filter((c) => c.ws).map((c) => c.ws)).toEqual(['join']);
  old.server.stop(true);
});

test('a local room: an own server with an own token, a bot that walks, shoots and drives, and no process after the end', async () => {
  const made = await call('room_create', { world: 'war' });
  expect(made.text).toContain('"where":"local"');
  const { room } = made.value, { server, api } = mcp.rooms.list.get(room), up = () => fetch(`${api.base}/healthz`).then((r) => r.ok, () => false);
  expect(readFileSync(join(server.dir, 'war.json'), 'utf8')).toBe('{"v":1,"saved":1}');
  expect(await up()).toBe(true);
  expect((await call('bot_join', { room, name: 'one' })).value.me.alive).toBe(true);
  // the reload of 0.5 s goes on from one short action to the next
  const short = { do: 'shoot', weapon: 0, skill: 'perfect', hit: 0, seconds: 0.35 };
  expect((await call('bot_do', short)).value.shots).toBe(0);
  expect((await call('bot_do', short)).value.shots).toBeGreaterThan(0);
  expect((await call('bot_do', { do: 'shoot', skill: 'perfect', target: 5, weapon: 1, seconds: 5 })).value).toMatchObject({ hits: 2, kills: 1, target_dead: true });
  expect((await call('bot_do', { do: 'walk', to: [3, 0, 0], pace: 'run' })).value.arrived).toBe(true);
  expect((await call('bot_do', { do: 'drive', to: [9, 0, 0] })).text).toContain('do=sit');
  expect((await call('bot_do', { do: 'sit', seat: 0 })).value.kind).toBe('BTR');
  expect((await call('bot_do', { do: 'drive', to: [5, 0, -12] })).value.arrived).toBe(true);
  expect((await call('room_do', { room, do: 'teleport', fields: { player: 'one', p: 'manor' } })).value.body).toEqual({ do: 'teleport', player: 7, x: -193, y: -4.75, z: -262 });
  expect((await call('room_do', { room, do: 'nonsense' })).text).toContain('unknown action');
  const late = (await call('bot_do', { do: 'shoot', target: 'boss', seconds: 60, wait_s: 0 })).value;
  expect((await call('job', { job: late.job, stop: true, wait_s: 3 })).value.shots).toBe(0);
  expect((await call('room_close', { room })).error).toBe(false);
  for (let k = 0; k < 30 && (await up() || existsSync(server.dir)); k++) await Bun.sleep(100);
  expect(await up()).toBe(false);
  expect(existsSync(server.dir)).toBe(false);
}, 30_000);

test('the vault scenario says that a bot can not judge it, and its own room goes', async () => {
  const { value } = await call('scenario_run', { name: 'vault', wait_s: 20 });
  expect(value).toMatchObject({ verdict: 'not_judged', room: 'closed' });
  expect(mcp.rooms.list.size).toBe(0);
}, 30_000);

test('places and ways: a name, a bearing, a way that is longer than the straight line', async () => {
  const { value } = await call('map_find', { query: 'manor', kind: 'sector' });
  expect(value.places[0]).toMatchObject({ id: 'manor', kind: 'sector' });
  expect(value.places[0].way_m).toBeGreaterThan(value.places[0].straight_m);
  const r = route(place('home'), place('sidings'), { vehicle: true });
  expect(r.way.length).toBeGreaterThan(10);
  expect(Math.abs(height(14, -23) - -1.6)).toBeLessThan(0.3);
  expect((await call('map_find', { query: 'atlantis' })).error).toBe(true);
});

test('a dead of the land is where the server and the page have it', async () => {
  for (const { walk, t, at } of await Bun.file(join(ROOT, 'game/tests/data/walk.json')).json()) walkAt(walk, t).forEach((v, i) => expect(v).toBeCloseTo(at[i], 6));
});

test('the pellets of a bot fly as those of the page and of the server', () => {
  // the numbers of PATTERN in game/tests/test_weapons.gd
  for (const [s, i, want] of [[7, 0, [0.60486, 0.00554, -0.79631]], [7, 5, [0.61311, 0.01041, -0.78993]], [123456, 8, [0.60241, 0.02431, -0.79782]]])
    pelletWay([0.6, 0, -0.8], s, i, { pellets: 9, spread: 0.026 }).forEach((c, k) => expect(c).toBeCloseTo(want[k], 4));
});
test('documents, data and the prompt need no server', async () => {
  expect((await call('data_get', { name: 'arsenal', path: 'guns.ak74m.dmg' })).value.value).toBe(17);
  expect((await call('data_get', { name: 'arsenal', path: 'guns.nothing' })).text).toContain('ak74m');
  expect((await call('docs_search', { query: 'sandbag walls', file: 'modules' })).value.results[0].file).toBe('modules.md');
  const { resources } = await client.listResources(), modules = resources.find((r) => r.name === 'modules.md');
  expect((await client.readResource({ uri: modules.uri })).contents[0].text).toContain('# The modules of the game');
  expect((await client.getPrompt({ name: 'debug_report', arguments: { report: 'I fell out', player: 'Edgar#12' } })).messages[0].content.text).toContain('Edgar#12');
});

test('the numbers of world.json are those of the page', () => {
  expect(readFileSync(join(ROOT, 'game/net/net.gd'), 'utf8')).toContain(`const PROTO := ${WORLD.proto} `);
});

test('a token never leaves: not in an answer, not in an error, and not over plain http', async () => {
  const wrong = 'another-token-that-is-wrong-0000000000', other = new Api(live.url, wrong);
  // the fake repeats the token in its error, as no server should
  mcp.rooms.list.set('bad', { id: 'bad', key: 'bad', api: other, where: 'local', join: 'bad' });
  const r = await call('status', { room: 'bad' });
  mcp.rooms.list.delete('bad');
  expect(r.error).toBe(true);
  expect(r.text).toContain('401');
  for (const t of [...texts]) { expect(t).not.toContain(TOKEN); expect(t).not.toContain(wrong); }
  expect(() => new Api('http://example.com')).toThrow('https');
});
