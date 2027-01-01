#!/usr/bin/env bun
// A run of the game without a page (`godot --path game`, as the app) for the tools, in place of the browser of page.mjs. The commands of
// the page (`k16(code)`, `kalkune.debug(command)`, `kalkune.town(command)`) go through the port of game/core/probe_door.gd: only
// 127.0.0.1, only a debug build, only with KALKUNE_PORT.
//   as a module   open() starts a run and gives { k16, debug, town, ready, until, log, faults, close }: tour.mjs --native
//   as a tool     native.mjs --port <n> k16 '<code>' | debug '<JSON>' | town '<JSON>'
//                 speaks to a run that somebody started: KALKUNE_PORT=<n> KALKUNE_SERVER=ws://127.0.0.1:9 godot --path game
// A run of `open` has a server address of this computer where nothing listens: it is alone and never meets the players.
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url)));
export const HOST = '127.0.0.1';

/** The link to the port `port`: `ask(name, words)` gives the answer of the command `name`, as the page gives it. */
export async function link(port) {
  const waiting = [];
  let text = '', shut = false;
  const end = (why) => { shut = true; for (const w of waiting.splice(0)) w.fail(new Error(why)); };
  const socket = await Bun.connect({
    hostname: HOST, port,
    socket: {
      data(_, bytes) {
        text += bytes.toString();
        for (let at = text.indexOf('\n'); at >= 0; at = text.indexOf('\n')) {
          const line = JSON.parse(text.slice(0, at)), w = waiting.shift();
          text = text.slice(at + 1);
          if ('fault' in line) w?.fail(new Error(line.fault)); else w?.ok(line.answer);
        }
      },
      close() { end('the game closed the link'); },
      error(_, e) { end(String(e)); },
    },
  });
  return {
    ask: (name, words) => new Promise((ok, fail) => {
      if (shut) return fail(new Error('the game closed the link'));
      waiting.push({ ok, fail });
      socket.write(`${JSON.stringify({ do: name, text: words })}\n`);
    }),
    close() { socket.end(); },
  };
}

/** What a tool does with a page (page.mjs), over the link `to`. */
function commands(to) {
  return {
    /** The value of a GDScript expression on the `world`, as text. */
    k16: (code) => to.ask('k16', code),
    /** A command of game/net/debug.gd. */
    debug: async (command = {}) => JSON.parse(await to.ask('debug', JSON.stringify(command))),
    /** A command of game/territory/tour.gd. */
    town: async (ask) => JSON.parse(await to.ask('town', JSON.stringify(ask))),
  };
}

/** Starts the game without a page. `window` = with a window (else it draws nothing); `tiles` = a directory with the tiles of the
 *  territory (else the host of web/tiles.json gives them); `args` = the parameters of the address (`join=Anna`); `expected` = a pattern of the faults that the run makes itself. */
export async function open({ window = false, tiles, env = {}, args = [], expected = null, binary = 'godot' } = {}) {
  const home = mkdtempSync(join(tmpdir(), 'k16-native-')), log = [], faults = [];
  const child = Bun.spawn([binary, ...(window ? [] : ['--headless']), '--path', join(ROOT, 'game'), ...(args.length ? ['--', ...args] : [])], {
    stdout: 'pipe', stderr: 'pipe',
    // its own files of a player, and no server of the players
    env: { ...process.env, XDG_DATA_HOME: home, KALKUNE_SERVER: `ws://${HOST}:9`, KALKUNE_PORT: '0', ...(tiles && { TILES: tiles }), ...env },
  });
  let port = 0, ended = false;
  const read = async (stream) => {
    let rest = '';
    for await (const part of stream.pipeThrough(new TextDecoderStream())) {
      const lines = (rest + part).split('\n');
      rest = lines.pop();
      for (const text of lines) {
        const kind = /^\s*(USER )?(SCRIPT )?ERROR: /.test(text) ? 'error' : /^\s*(USER )?WARNING: /.test(text) ? 'warning' : 'log';
        log.push([kind, text]);
        port ||= +(/^probe: 127\.0\.0\.1:(\d+)$/.exec(text)?.[1] ?? 0);
        if (kind !== 'log' && !expected?.test(text)) { faults.push(text); if (faults.length <= 10) console.error(`game: ${text.slice(0, 600)}`); process.exitCode = 1; }
      }
    }
  };
  read(child.stdout); read(child.stderr);
  child.exited.then((code) => { ended = true; log.push(['log', `the game ended with ${code}`]); });
  const run = {
    log, faults,
    async until(test, ms = 120000) {
      for (const end = Date.now() + ms; Date.now() < end; await Bun.sleep(200)) {
        if (await test()) return true;
        if (ended) throw new Error(`the game ended; the last lines of the log: ${JSON.stringify(log.slice(-5))}`);
      }
      throw new Error(`waited ${ms / 1000} s; the last lines of the log: ${JSON.stringify(log.slice(-5))}`);
    },
    async close() { to?.close(); child.kill(); await child.exited; rmSync(home, { recursive: true, force: true }); },
  };
  let to;
  try {
    await run.until(() => port > 0, 60000);
    to = await link(port);
  } catch (e) { await run.close(); throw e; }
  return Object.assign(run, commands(to), {
    port,
    /** The territory answers, as `page.ready()`. */
    ready: (ms = 600000) => run.until(() => run.town({ do: 'state' }).then(() => true, (e) => { if (/^no command/.test(e.message)) return false; throw e; }), ms),
  });
}

if (import.meta.main) {
  const { values: o, positionals: [name, words] } = parseArgs({ options: { port: { type: 'string' } }, allowPositionals: true });
  if (!o.port || !['k16', 'debug', 'town'].includes(name) || words === undefined) { console.error("use: native.mjs --port <n> k16 '<code>' | debug '<JSON>' | town '<JSON>'"); process.exit(2); }
  const to = await link(+o.port);
  try { console.log(await to.ask(name, words)); } finally { to.close(); }
}
