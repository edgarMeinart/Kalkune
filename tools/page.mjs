// The web build in a Chromium without a window, over the DevTools protocol: for tools/tour.mjs and for a look at a change.
// Take `chrome` of agent_queue.py first (AGENTS.md section 3) and give its profile.
import { spawn } from 'node:child_process';
import { existsSync, statSync } from 'node:fs';
import { join } from 'node:path';

// a Mac draws with Metal, as the Chrome of a player; on Linux without a desktop session only EGL finds the graphics card
const GL = process.env.ANGLE ?? (process.platform === 'darwin' ? 'metal' : process.env.DISPLAY || process.env.WAYLAND_DISPLAY ? 'gl' : 'gl-egl');
const FLAGS = ['--headless=new', `--use-angle=${GL}`, '--ignore-gpu-blocklist', '--enable-gpu', '--disable-gpu-vsync', '--disable-frame-rate-limit', '--disable-backgrounding-occluded-windows',
  '--disable-renderer-backgrounding', '--no-first-run', '--remote-debugging-port=0', '--autoplay-policy=no-user-gesture-required', '--mute-audio'];      // a test plays nothing aloud; the page measures its sounds as before

const MAC = process.platform === 'darwin', CHROME = MAC ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' : '/usr/sbin/chromium';
if (MAC) FLAGS.push('--use-mock-keychain', '--no-default-browser-check');

const CODES = { ShiftLeft: 16, ControlLeft: 17, AltLeft: 18, Space: 32, Escape: 27, Enter: 13, Backspace: 8, Tab: 9, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40 };
/** The name, the number and the text of a key by its code (`KeyW`, `Digit1`, `Enter`): a menu takes a key by its name. */
function keyOf(code) {
  const sign = /^(?:Key|Digit)(.)$/.exec(code)?.[1].toLowerCase();
  if (sign) return { key: sign, windowsVirtualKeyCode: sign.toUpperCase().charCodeAt(0) };
  return { key: code === 'Space' ? ' ' : code.replace(/(Shift|Control|Alt)Left$/, '$1'), windowsVirtualKeyCode: CODES[code], ...(code === 'Enter' && { text: '\r' }) };
}

/** Serves build/web; `tiles` = a directory with the streamed files (else the page asks the host of tiles.json). */
export function serve(root, { tiles, port = 0, headers = {} } = {}) {
  return Bun.serve({
    port, hostname: '127.0.0.1',
    fetch(req) {
      const path = decodeURIComponent(new URL(req.url).pathname), file = path.startsWith('/town/') && tiles ? join(tiles, path.slice(6)) : join(root, path === '/' ? '/index.html' : path);
      return existsSync(file) && statSync(file).isFile() ? new Response(Bun.file(file), { headers }) : new Response('no', { status: 404 });
    },
  });
}

/** `ratio` = the real pixels of a point of the page (a Retina display has 2); `before` = a script that runs before those of the page;
 *  `expected` = a pattern of the faults that the run makes itself. */
export async function open(url, { profile, size = [1280, 720], ratio = 1, before = '', binary = CHROME, flags = [], env = {}, network = false, expected = null }) {
  const child = spawn(binary, [...FLAGS, ...flags, `--user-data-dir=${profile}`, `--window-size=${size}`, 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'], env: { ...process.env, ...env } });
  const at = await new Promise((ok, fail) => {
    child.on('error', fail);
    let text = '';
    child.stderr.on('data', (d) => { text += d; const m = /DevTools listening on (ws:\S+)/.exec(text); if (m) ok(m[1]); });
    child.on('exit', () => fail(new Error(text)));
  });
  const base = at.replace(/^ws/, 'http').replace(/\/devtools.*/, ''), tab = (await (await fetch(`${base}/json`)).json()).find((t) => t.type === 'page');
  const ws = new WebSocket(tab.webSocketDebuggerUrl), waiting = new Map(), log = [], net = new Map(), sockets = [];
  await new Promise((ok) => { ws.onopen = ok; });
  let last = 0;
  // a fault of the game makes each run red, also one that looks at something else. Only a build with `tools/build.sh --debug` tells the
  // faults of scripts: in a release build a wrong key of a table is an empty value without a word.
  // A warning of the engine counts too: "Image format … not supported by hardware" is a texture of 8 times its size.
  const say = (kind, text) => {
    log.push([kind, text]);
    if (!/^(USER )?(SCRIPT )?(ERROR|WARNING): /.test(text) || expected?.test(text)) return;
    page.faults.push(text);
    if (page.faults.length <= 10) console.error(`page: ${text.slice(0, 600)}`);
    process.exitCode = 1;
  };
  const page = { faults: [] };      // `onFrame` of it gets each picture of Page.startScreencast
  ws.onmessage = ({ data }) => {
    const m = JSON.parse(data), from = m.params, id = `${m.sessionId} ${from?.requestId}`;
    if (m.method === 'Target.attachedToTarget') watch(from.sessionId);
    if (m.method === 'Network.requestWillBeSent' && from.request.url.startsWith('http')) net.set(id, { url: from.request.url, begin: from.timestamp, end: null, status: 0, bytes: 0, cached: false });
    if (m.method === 'Network.webSocketCreated') sockets.push(from.url);
    if (m.method === 'Network.webSocketFrameReceived' && from.response.opcode === 1)
      page.onText?.(from.response.payloadData, from.timestamp);
    if (m.method === 'Network.webSocketFrameSent' && from.response.opcode === 1)
      page.onSend?.(from.response.payloadData, from.timestamp);
    const one = net.get(id);
    if (one && m.method === 'Network.responseReceived') { one.status = from.response.status; one.cached ||= from.response.fromDiskCache; }
    if (one && m.method === 'Network.requestServedFromCache') one.cached = true;
    if (one && /^Network.loading(Finished|Failed)$/.test(m.method)) { one.end = from.timestamp; one.bytes = from.encodedDataLength ?? 0; }
    if (m.id) { waiting.get(m.id)?.(m); waiting.delete(m.id); }
    if (m.method === 'Runtime.consoleAPICalled') say(m.params.type, m.params.args.map((a) => a.value ?? a.description).join(' '));
    if (m.method === 'Runtime.exceptionThrown') log.push(['exception', m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text]);
    if (m.method === 'Page.screencastFrame') page.onFrame?.(m.params);
    if (m.method === 'Log.entryAdded') log.push([m.params.entry.level, `${m.params.entry.text} ${m.params.entry.url ?? ''}`]);
  };
  const send = (method, params = {}) => new Promise((ok, fail) => { const id = ++last; waiting.set(id, (m) => (m.error ? fail(new Error(`${method}: ${m.error.message}`)) : ok(m.result))); ws.send(JSON.stringify({ id, method, params })); });
  // the requests of the page and of its workers: a worker waits until we listen
  async function watch(sessionId) {
    const to = (method, params = {}) => ws.send(JSON.stringify({ id: ++last, method, params, sessionId }));
    to('Network.enable');
    to('Runtime.runIfWaitingForDebugger');
  }
  if (network) { await send('Network.enable'); await send('Target.setAutoAttach', { autoAttach: true, waitForDebuggerOnStart: true, flatten: true }); }
  await send('Runtime.enable');
  await send('Log.enable');
  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: size[0], height: size[1], deviceScaleFactor: ratio, mobile: false });
  if (before) await send('Page.addScriptToEvaluateOnNewDocument', { source: before });
  await send('Page.navigate', { url });
  Object.assign(page, {
    log, send,
    /** With `network`: { url, begin, end (s), status, bytes (on the way), cached } of each request. */
    net: () => [...net.values()],
    /** With `network`: the address of each WebSocket that the page and its workers asked for. */
    sockets: () => sockets,
    async eval(code) {
      const r = await send('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true });
      if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description ?? r.exceptionDetails.text);
      return r.result.value;
    },
    /** A command of game/territory/tour.gd. */
    async town(ask) { return JSON.parse(await page.eval(`(kalkune.town(${JSON.stringify(JSON.stringify(ask))}), kalkune.answer)`)); },
    async until(test, ms = 120000) {
      for (const end = Date.now() + ms; Date.now() < end; await Bun.sleep(200)) if (await test()) return true;
      throw new Error(`waited ${ms / 1000} s; the last lines of the log: ${JSON.stringify(log.slice(-5))}`);
    },
    /** The user changes the window or moves it to another display. */
    async resize([w, h], k = ratio) { size = [w, h]; ratio = k; await send('Emulation.setDeviceMetricsOverride', { width: w, height: h, deviceScaleFactor: k, mobile: false }); },
    async ready() { await page.until(() => page.eval('!!window.kalkune?.town')); },
    async key(code, down) { await send('Input.dispatchKeyEvent', { type: down ? 'keyDown' : 'keyUp', code, ...keyOf(code) }); },
    async click(x = size[0] / 2, y = size[1] / 2) { for (const type of ['mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', clickCount: 1 }); },
    async shot(file) { await Bun.write(file, Buffer.from((await send('Page.captureScreenshot', { format: 'png' })).data, 'base64')); return file; },
    /** The times of `n` frames in ms, sorted. */
    async frames(n = 300) { return page.eval(`new Promise((ok) => { const t = []; let was = 0; const f = (now) => { if (was) t.push(now - was); was = now; t.length < ${n} ? requestAnimationFrame(f) : ok(t.sort((a, b) => a - b)); }; requestAnimationFrame(f); })`); },
    close() { ws.close(); child.kill(); },
    /** Closes as a user does: the browser writes its caches. */
    async quit() { const gone = new Promise((ok) => child.on('exit', ok)); await send('Browser.close').catch(() => {}); await Promise.race([gone, Bun.sleep(8000)]); child.kill(); },
  });
  return page;
}
