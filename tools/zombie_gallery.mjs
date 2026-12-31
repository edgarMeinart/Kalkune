#!/usr/bin/env bun
// bun tools/zombie_gallery.mjs [--browser]. Take the chrome lease for --browser.
// Check the review files in a checkout without exporting or running the game.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync } from 'node:fs';
import { open } from './page.mjs';

const root = new URL('../samples/zombies/', import.meta.url);
const { width, height, fps, loop, actors } = JSON.parse(readFileSync(new URL('cameras.json', root), 'utf8'));
const ids = actors.map(a => a.id);
const hash = data => createHash('sha256').update(data).digest('hex');
assert.deepEqual([width, height, fps, loop], [1080, 1350, 30, 'infinite']);
assert.equal(new Set(ids).size, 28);
assert.deepEqual(readdirSync(root).filter(n => n.endsWith('.avif')).sort(), ids.map(id => id + '.avif').sort());

let frames = 0;
for (const a of actors) {
  assert.match(a.id, /^[a-z_]+$/);
  assert.equal(a.file, a.id + '.avif');
  assert.equal(a.plate, 'plates/' + a.id + '.webp');
  const film = readFileSync(new URL(a.file, root));
  assert.equal(film.length, a.bytes);
  assert.equal(film.toString('ascii', 4, 12), 'ftypavis', a.file);
  assert.equal(hash(film), a.sha256, a.file);
  assert.equal(hash(readFileSync(new URL(a.plate, root))), a.plateSha256, a.plate);
  assert.equal(a.shots[0].view, 'orbit');
  assert.equal(a.shots.at(-1).view, 'action');
  let first = 0;
  for (const shot of a.shots) {
    assert.equal(shot.first, first, a.id);
    assert.ok(shot.frames > 0 && shot.speed > 0);
    first += shot.frames;
    if (shot.contact != null) assert.ok(shot.contact >= shot.first && shot.contact < first);
  }
  assert.equal(first, a.frames);
  frames += first;
}
console.log(actors.length, 'films and plates,', frames, 'frames');
if (process.argv.includes('--browser')) await playback();

// In the page, sample every shot in the animation. The still cover can also be exposed as a track.
async function decode(actor) {
  const r = await fetch(actor.file);
  const dec = new ImageDecoder({ type: 'image/avif', data: await r.arrayBuffer(), preferAnimation: true });
  const canvas = new OffscreenCanvas(48, 60);
  const ctx = canvas.getContext('2d', { willReadFrequently: true });
  try {
    await dec.tracks.ready;
    const t = dec.tracks.selectedTrack;
    if (!t.animated || t.frameCount !== actor.frames || t.repetitionCount !== Infinity) return 'track';
    const indices = [0, 37, 74, 112, 149];
    for (const shot of actor.shots.slice(1)) indices.push(shot.contact ?? shot.first + Math.floor(shot.frames / 2));
    indices.push(actor.frames - 1);
    let previous;
    for (const index of indices) {
      const { image } = await dec.decode({ frameIndex: index });
      try {
        if (image.displayWidth !== actor.width || image.displayHeight !== actor.height) return 'size';
        if (Math.abs(image.timestamp - index * 1e6 / actor.fps) >= 2) return 'time at ' + index;
        ctx.drawImage(image, 0, 0, 48, 60);
        const data = ctx.getImageData(0, 0, 48, 60).data;
        if (previous && data.every((v, i) => v === previous[i])) return 'frozen at ' + index;
        previous = data;
      } finally { image.close(); }
    }
    return 'ok';
  } finally { dec.close(); }
}

async function playback() {
  const profile = process.env.AQ_PROFILE;
  assert.ok(profile, 'Take the chrome lease first');
  const page = await open('about:blank', { profile, network: true });
  const network = offline => page.send('Network.emulateNetworkConditions', {
    offline, latency: 0, downloadThroughput: -1, uploadThroughput: -1,
  });
  const wait = name => page.until(() => page.eval('document.querySelector("#media img")?.src.endsWith("' + name + '")'), 15000);
  let server;
  try {
    // First check the actual offline viewer with no HTTP server.
    await network(true);
    await page.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
    await page.send('Page.navigate', { url: new URL('index.html', root).href + '#witch' });
    await wait('witch.webp');
    assert.equal(await page.eval('document.querySelector("#download").target'), '_blank');
    assert.equal(await page.eval('document.querySelector("#download").hasAttribute("download")'), false);
    assert.deepEqual(await page.eval('cast.map(item => item[0])'), ids);
    await page.key('Digit3', true);
    await page.key('Digit3', false);
    assert.equal(await page.eval('document.querySelectorAll("#angles button")[2].getAttribute("aria-pressed")'), 'true');
    await page.key('Escape', true);
    await page.key('Escape', false);
    assert.equal(await page.eval('document.querySelectorAll("#angles button:not([hidden])").length'), 4);
    await page.eval('document.getElementById("motion").click()');
    await wait('witch.avif');
    await page.key('ArrowRight', true);
    await page.key('ArrowRight', false);
    await wait('avg_worker.avif');
    assert.equal(await page.eval('document.querySelector("#download").getAttribute("href")'), 'avg_worker.avif');
    assert.deepEqual(page.net(), []);
    assert.deepEqual(page.sockets(), []);

    // ImageDecoder needs the bytes. A file: page cannot fetch its neighbours.
    await network(false);
    const files = new Map(actors.map(a => ['/' + a.file, new URL(a.file, root)]));
    server = Bun.serve({ hostname: '127.0.0.1', port: 0, fetch(request) {
      const path = new URL(request.url).pathname;
      if (path === '/') return new Response('<title>Frames</title>', { headers: { 'Content-Type': 'text/html' } });
      return files.has(path) ? new Response(Bun.file(files.get(path))) : new Response('', { status: 404 });
    } });
    await page.send('Page.navigate', { url: server.url.href });
    await page.until(() => page.eval('document.title==="Frames"'), 10000);
    for (const actor of actors) {
      const data = JSON.stringify({ ...actor, fps, width, height });
      assert.equal(await page.eval('(' + decode.toString() + ')(' + data + ')'), 'ok', actor.file);
    }
    assert.deepEqual(page.log.filter(([k]) => k === 'exception'), []);
    assert.deepEqual(page.faults, []);
    console.log('Offline navigation and all animated tracks passed');
  } finally {
    server?.stop(true);
    await page.quit();
  }
}
