// The reverb of the 2 places must be a diffuse tail: the combs of the engine rang like a metal room.
import { expect, test } from 'bun:test';
import { join } from 'node:path';
import { PLACES, createAudio, impulse } from '../src/audio.js';
import { createTakes, secondsOf } from '../src/takes.js';
import { bandDecay, lines } from '../../tools/echo.mjs';
import { stored, text } from '../../tools/sound_ways.mjs';

const RATE = 48000;
const ctx = { sampleRate: RATE, createBuffer: (n, size) => { const all = Array.from({ length: n }, () => new Float32Array(size)); return { getChannelData: (i) => all[i] }; } };

for (const [name, late] of [['room', 0.05], ['yard', 0.45]]) {
  const rt60 = PLACES[name][1], buffer = impulse(ctx, ...PLACES[name]);
  test(`${name}: falls 60 dB in ${rt60} s, without a tone in the tail`, () => {
    for (const side of [0, 1]) {
      const tail = buffer.getChannelData(side).subarray(late * RATE);
      expect(Math.abs(bandDecay(tail, RATE, 500) / rt60 - 1)).toBeLessThan(0.15);
      expect(lines(tail.subarray(0, 0.4 * RATE), RATE)).toBeLessThan(10);
    }
  });
}

test('the measure finds the lines of a comb', () => {
  const tail = new Float32Array(0.4 * RATE);
  for (let i = 0; i < tail.length; i += 1116) tail[i] = 10 ** (-3 * i / RATE / 1.7);
  expect(lines(tail, RATE)).toBeGreaterThan(20);
});

test('a battle far away: the sound comes after its light, and the 8 loudest stay', async () => {
  const made = [];
  class Param { constructor(v = 0) { this.value = v; } setTargetAtTime(v) { this.goal = v; } setValueAtTime() {} linearRampToValueAtTime() {} }
  class Part { constructor(_, o = {}) { for (const k of ['gain', 'frequency', 'positionX', 'positionY', 'positionZ']) this[k] = new Param(o[k]); Object.assign(this, { buffer: o.buffer }); } connect(to) { this.to ??= to; return to; } }
  class Source extends Part { constructor(c, o) { super(c, o); made.push(this); } start(t) { this.at = t; } stop(t) { this.end = t; } }
  const names = { GainNode: Part, BiquadFilterNode: Part, PannerNode: Part, ConvolverNode: Part, DynamicsCompressorNode: Part, AudioBufferSourceNode: Source }, was = {};
  for (const [name, type] of Object.entries(names)) { was[name] = globalThis[name]; globalThis[name] = type; }
  try {
    class Context { state = 'running'; sampleRate = 8000; currentTime = 10; destination = new Part(); createBuffer(n, size) { const all = Array.from({ length: n }, () => new Float32Array(size)); return { getChannelData: (i) => all[i] }; } async decodeAudioData() { return { duration: 1.4 }; } }
    const audio = createAudio({ read: async () => new ArrayBuffer(1), Context });
    audio.open(JSON.stringify({ shot_far: [0.35, 14, 1500] }));
    await new Promise((ok) => audio.load('shot_far', 1, ok));
    expect(audio.far('shot_far', 1029, 0, 0, 0.01, 1, 1)).toBe(true);
    expect(made[0].at - 10).toBeCloseTo(3.0, 3);
    expect(made[0].to.gain.value * 14 / 1029).toBeCloseTo(0.01, 6);      // what the panner leaves
    for (let i = 0; i < 7; i++) expect(audio.far('shot_far', 1029, 0, 0, 0.02, 1, 1)).toBe(true);
    expect(audio.far('shot_far', 1029, 0, 0, 0.009, 1, 1)).toBe(false);      // weaker than all
    expect(audio.far('shot_far', 1029, 0, 0, 0.03, 1, 0.6)).toBe(true);
    expect(made.length).toBe(9);
    expect(made.map((s) => s.end !== undefined)).toEqual([true, ...Array(8).fill(false)]);      // the weakest gave its place
  } finally { Object.assign(globalThis, was); }
});

test('the numbers of the page that the player of the app is compared with are those of today', async () => {
  expect(await stored()).toBe(await text());      // else: tools/sound_ways.mjs
});

test('the length of a file of Vorbis is known before it is decoded', async () => {
  const seconds = async (name) => secondsOf(await Bun.file(join(import.meta.dir, '../../data/sfx', name)).arrayBuffer());
  expect(await seconds('life_radio_loop.ogg')).toBeCloseTo(21.12, 1);
  expect(await seconds('ui_hit_1.ogg')).toBeLessThan(0.12);
  expect(secondsOf(new ArrayBuffer(80))).toBeNaN();
});

test('only the takes that play are decoded, and the oldest ones go over the limit', async () => {
  const file = await Bun.file(join(import.meta.dir, '../../data/sfx/ui_hit_1.ogg')).arrayBuffer(), made = [];
  const ctx = { currentTime: 10, async decodeAudioData() { made.push(1); return { length: 250, numberOfChannels: 1, duration: 0.1 }; } };
  const takes = createTakes({ ctx, budget: 2000, fault: (text) => { throw new Error(text); } });
  for (const title of ['a', 'b', 'c']) expect(await takes.add(title, [file])).toBe(1);
  expect([takes.size().decoded, made.length]).toEqual([0, 0]);
  const source = () => ({ start(t) { this.at = t; }, stop(t) { this.end = t; } });
  const first = source(), gone = source(), loop = { ...source(), loop: true };
  takes.begin(first, takes.choose('a'), 10.2);
  takes.begin(gone, takes.choose('b'), 10.2);
  takes.halt(gone, 10.3);      // before its bytes are decoded
  await Bun.sleep(1);
  expect([first.at, gone.at, gone.end]).toEqual([10.2, undefined, undefined]);
  ctx.currentTime = 20;
  takes.begin(loop, takes.choose('c'));
  await Bun.sleep(1);
  expect(takes.size().decoded).toBe(2000);      // `a` is gone, the loop stays
  takes.begin(source(), takes.choose('b'));
  takes.begin(source(), takes.choose('a'));
  await Bun.sleep(1);
  expect(made.length).toBe(4);      // `b` was still there
});
