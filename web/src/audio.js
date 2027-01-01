// The sound graph of the game in Web Audio: the nodes and the numbers of audio.js of the old game. game/audio/audio.gd says what
// sounds and where; this file makes it heard. The mixer of the engine cannot do it in a browser: it has no convolution (its reverb
// is a set of combs, which rings like a metal room), no HRTF, and without threads it stops when a frame is late. The app has no
// page: game/audio/godot_sound.gd has these functions there, with a library for the echo. A function here needs its twin there.
//
// The way of a sound with a place to the ears (`route`): it arrives distance / 343 m/s later; the air takes its high tones away
// with the distance; a wall muffles it; a part goes into the reverb of the place of the ears (a room, or the yard between the
// houses), and that part falls off slower than the direct sound, so a far sound is mostly echo. A sound without a place is one of the own player.
//
// All arguments are numbers and texts: the engine calls these functions.

import { createTakes } from './takes.js';
import GRAPH from '../../game/audio/graph.json';      // the numbers that the player of the app (game/audio/godot_sound.gd) has too

const HRTF_RANGE = GRAPH.hrtf;      // m; a sound farther than this uses the cheap panner
const SOUND_SPEED = GRAPH.speed;    // m/s
const [AIR, AIR_MIN] = GRAPH.air;   // m; the cut-off falls by e for each AIR m. Hz; the lowest cut-off of the air
const OPEN = GRAPH.open;            // Hz; a filter that takes nothing
const [OCC_GAIN, OCC_CUT] = GRAPH.wall;      // a sound behind a wall: its volume and its cut-off, Hz
/** The sends of the 2 places of the ears: of a sound with a place, of an own one. */
export const REVERB = GRAPH.reverb;
/** The impulse responses of the 2 places: s, s for 60 dB, [s, gain] of the reflections, the tail, the loss of high tones per s. */
export const PLACES = GRAPH.places;
const DOPPLER_MAX = GRAPH.doppler;  // s/s; the fastest change of the delay of a moving loop: the pitch stays in 0.67 .. 2
const LINE = GRAPH.line;            // s; the delay line of a moving loop
const RAIN_INDOORS = GRAPH.rainIndoors;      // the rain in a house: volume, cut-off
const OUT_INDOORS = GRAPH.outIndoors;        // the open air in a house: volume, cut-off, part of its reverb
const MASTER = GRAPH.master;
const CLEAR = new Set(GRAPH.clear);      // the own sounds that the water does not dull
const FAR_VOICES = GRAPH.farVoices; // sounds of far battles at one time
const READERS = 6;          // titles that are read at one time
const BUDGET = 64e6;        // bytes of decoded sound that stay: 5.5 minutes

const airCut = (d) => Math.max(AIR_MIN, OPEN * Math.exp(-d / AIR));

/**
 * An impulse response (2 channels): reflections, then a diffuse tail that falls 60 dB in `rt60` s and loses its high tones (`damp`
 * per s). Unit energy. A fixed seed.
 */
export function impulse(ctx, seconds, rt60, early, tail, damp) {
  const sr = ctx.sampleRate, n = Math.ceil(seconds * sr), buf = ctx.createBuffer(2, n, sr);
  let seed = 0x2545f491;
  const rand = () => {
    seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5;
    return (seed >>> 0) / 4294967296 * 2 - 1;
  };
  for (let ch = 0; ch < 2; ch++) {
    const data = buf.getChannelData(ch);
    let lp = 0, energy = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr, a = Math.exp(-2 * Math.PI * (9000 * Math.exp(-t * damp) + 300) / sr);
      lp = lp * a + rand() * (1 - a);
      data[i] = lp * tail * 10 ** (-3 * t / rt60) * Math.min(1, t / 0.008);
    }
    for (const [t, g] of early) {
      const from = Math.floor((t + ch * 0.0007 * (1 + rand())) * sr);      // the two ears hear a wall a little apart
      for (let k = 0; k < 96 && from + k < n; k++) data[from + k] += g * rand() * Math.exp(-k / 18);
    }
    for (let i = 0; i < n; i++) energy += data[i] * data[i];
    const s = 1 / Math.sqrt(energy);
    for (let i = 0; i < n; i++) data[i] *= s;
  }
  return buf;
}

/** `read(file)` gives the bytes of a sound file. */
export function createAudio({ read, Context = globalThis.AudioContext }) {
  const loops = new Map(), queue = [], distant = [];
  const at = { x: 0, y: 0, z: 0 };      // the ears
  let takes = null, ctx = null, mix = {}, last = 0, reading = 0, place = 'yard', inside = false, volume = 1;
  let master, hearCut, hearGain, outVolume, ringBus, wetIn, places, outCut, outGain, outWet, rainGain, rainCut, humGain;

  const glide = (param, to, s, t = ctx.currentTime) => param.setTargetAtTime(to, t, s);
  const lowpass = (frequency) => new BiquadFilterNode(ctx, { type: 'lowpass', frequency, Q: GRAPH.q });
  const gain = (value) => new GainNode(ctx, { gain: value });
  const away = (x, y, z) => Math.hypot(x - at.x, y - at.y, z - at.z);
  const wetOf = (ref, d) => REVERB[place].wet * ref / (ref + GRAPH.wetFall * d);

  // a browser starts the sound only after an action of the user
  const wake = () => { if (ctx && ctx.state !== 'running') ctx.resume(); };      // `interrupted` too: Safari after a call
  for (const what of ['pointerdown', 'keydown']) globalThis.addEventListener?.(what, wake, true);

  /** `table` = JSON { title: [volume, distance with the full volume (m), distance where it is not played] }. */
  function open(table) {
    mix = JSON.parse(table);
    ctx = new Context({ latencyHint: 'interactive' });
    takes = createTakes({ ctx, budget: BUDGET, fault: (text) => console.error(`audio: ${text}`) });
    // many shots at one time must not clip
    const limiter = new DynamicsCompressorNode(ctx, GRAPH.limiter);
    // the hearing: all sounds but the ringing of the ears go through it
    master = gain(MASTER); hearCut = lowpass(OPEN); hearGain = gain(1); outVolume = gain(volume);
    master.connect(hearCut).connect(hearGain).connect(limiter).connect(outVolume).connect(ctx.destination);
    ringBus = gain(1);
    ringBus.connect(limiter);
    wetIn = gain(1);
    places = {};
    for (const [name, shape] of Object.entries(PLACES)) {
      places[name] = gain(name === place ? 1 : 0);
      wetIn.connect(places[name]).connect(new ConvolverNode(ctx, { buffer: impulse(ctx, ...shape), disableNormalization: true })).connect(master);
    }
    // the sounds of the open air: dull and low in a house
    outCut = lowpass(OPEN); outGain = gain(1); outWet = gain(1);
    outCut.connect(outGain).connect(master);
    outWet.connect(wetIn);
    rainCut = lowpass(OPEN); rainGain = gain(0); humGain = gain(0);
    rainCut.connect(rainGain).connect(master);
    humGain.connect(ringBus);
  }

  /** Reads all takes of a sound; `done(title, takes that came, fault)`. */
  function load(title, count, done) {
    queue.push([title, count, done]);
    more();
  }
  async function more() {
    while (reading < READERS && queue.length) {
      const [title, count, done] = queue.shift();
      reading++;
      let fault = '';
      const got = (await Promise.all(Array.from({ length: count }, (_, i) => read(`${title}${count > 1 ? `_${i + 1}` : ''}.ogg`).catch((e) => { fault = `${title}: ${e?.message ?? e}`; })))).filter(Boolean);
      const there = got.length ? await takes.add(title, got) : 0;
      reading--;
      for (const name in beds) bed(name);
      done(title, there, fault);
    }
  }

  // the rain and the hum of the water: one loop each, from the first time that it is heard
  const beds = { rain_loop: { level: 0 }, under_loop: { level: 0 } };
  function bed(title, level = beds[title].level, seconds = 0) {
    const b = beds[title], to = title === 'rain_loop' ? rainGain : humGain;
    b.level = level;
    if (seconds) glide(to.gain, level, seconds);
    if (b.source || !level || !takes.has(title)) return;
    b.source = new AudioBufferSourceNode(ctx, { loop: true });
    b.source.connect(title === 'rain_loop' ? rainCut : humGain);
    takes.begin(b.source, takes.first(title));
  }

  function panner(x, y, z, ref, far) {
    return new PannerNode(ctx, { panningModel: away(x, y, z) < HRTF_RANGE ? 'HRTF' : 'equalpower', distanceModel: 'inverse', refDistance: ref, maxDistance: far || 10000, positionX: x, positionY: y, positionZ: z });
  }
  function sweep(pan, from, to, t0, t1) {
    [pan.positionX, pan.positionY, pan.positionZ].forEach((param, i) => {
      param.setValueAtTime(from[i], t0);
      param.linearRampToValueAtTime(to[i], t1);
    });
  }

  /** The way from a place to the ears for the node `out`. `wall` = true, or the volume behind it. `keep` = the wall can come and go (a loop). */
  function route(out, x, y, z, ref, far, wall, keep) {
    const d = away(x, y, z), air = lowpass(airCut(d));
    let node = out.connect(air), wallCut = null, wallGain = null;
    if (wall || keep) {
      wallCut = lowpass(wall ? OCC_CUT : OPEN);
      wallGain = gain(wall === true ? OCC_GAIN : wall || 1);
      node = node.connect(wallCut).connect(wallGain);
    }
    const pan = panner(x, y, z, ref, far), send = gain(wetOf(ref, d));
    node.connect(pan).connect(master);
    node.connect(send).connect(wetIn);
    return { d, pan, air, send, wallCut, wallGain };
  }

  /**
   * One take. `placed` = it sounds at x, y, z; else it is a sound of the own player. `delay` in s (the way to the ears adds its own).
   * `moves` = it goes to tx, ty, tz while it plays. `wall` = one is between it and the ears.
   */
  function play(title, placed, x, y, z, level, delay, moves, tx, ty, tz, rate, wall) {
    if (!takes.has(title) || ctx.state !== 'running') return;
    const [loud, ref, far] = mix[title], take = takes.choose(title);
    const source = new AudioBufferSourceNode(ctx, { playbackRate: rate * (GRAPH.take[0] + Math.random() * GRAPH.take[1]) }), out = source.connect(gain(loud * level));
    let start = ctx.currentTime + delay;
    if (placed) {
      const way = route(out, x, y, z, ref, far, wall, false);
      start += way.d / SOUND_SPEED;
      if (moves) sweep(way.pan, [x, y, z], [tx, ty, tz], start, start + take.seconds / source.playbackRate.value);
    } else {
      const clear = CLEAR.has(title);
      out.connect(clear ? ringBus : master);
      if (ref > 0 && !clear) out.connect(gain(REVERB[place].own)).connect(wetIn);      // not the sounds of the HUD
    }
    takes.begin(source, take, start);
  }

  /** One take of a battle far away. `heard` = its volume at the ears, `open` = 1, or the part that comes round a hill or a wall. The loudest FAR_VOICES stay. */
  function far(title, x, y, z, heard, rate, open) {
    if (!takes.has(title) || ctx.state !== 'running') return false;
    const [, ref, most] = mix[title], now = ctx.currentTime, d = away(x, y, z), start = now + d / SOUND_SPEED, take = takes.choose(title), end = start + take.seconds / rate;
    heard *= open;
    for (let i = distant.length - 1; i >= 0; i--) if (distant[i].end < now) distant.splice(i, 1);
    const beside = distant.filter((o) => o.end > start && o.start < end);
    if (beside.length >= FAR_VOICES) {
      const weak = beside.reduce((a, b) => (b.heard < a.heard ? b : a));
      if (weak.heard >= heard) return false;
      glide(weak.level.gain, 0, GRAPH.farFade[0], Math.max(now, start - GRAPH.farFade[1]));
      takes.halt(weak.source, Math.max(now, start) + GRAPH.farFade[1]);
      distant.splice(distant.indexOf(weak), 1);
    }
    const source = new AudioBufferSourceNode(ctx, { playbackRate: rate }), level = gain(heard / open * Math.max(d, ref) / ref);
    route(source.connect(level), x, y, z, ref, most, open < 1 && open, false);
    takes.begin(source, take, start);
    distant.push({ start, end, heard, level, source });
    return true;
  }

  function keep(one, source) {
    loops.set(++last, one);
    source.onended = ((id) => () => loops.delete(id))(last);
    return last;
  }

  /**
   * An ambient voice: a take, its volume, a low-pass of `cut` Hz (a door, a window, a wall), the panner and the send. `outdoor` = dull and
   * low when the ears are in a house. `fade` s: the fade in. No delay of the way: such a sound has no moment that the eyes see. The number of it, or 0.
   */
  function voice(title, placed, x, y, z, looped, level, cut, fade, rate, outdoor, moves, tx, ty, tz) {
    if (!takes.has(title) || ctx.state !== 'running') return 0;
    const [loud, ref, far] = mix[title], take = takes.choose(title), now = ctx.currentTime;
    const source = new AudioBufferSourceNode(ctx, { loop: looped, playbackRate: rate }), g = gain(fade > 0 ? 0 : loud * level), lp = lowpass(cut);
    if (fade > 0) glide(g.gain, loud * level, fade / 3);
    source.connect(g).connect(lp);
    let pan = null, send = null;
    if (placed) {
      pan = panner(x, y, z, ref, far);
      send = gain(wetOf(ref, away(x, y, z)));
      lp.connect(pan).connect(outdoor ? outCut : master);
      lp.connect(send).connect(outdoor ? outWet : wetIn);
      if (moves) sweep(pan, [x, y, z], [tx, ty, tz], now, now + take.seconds / rate);
    } else lp.connect(outdoor ? outCut : master);
    const id = keep({
      mix(v, c, s) {
        glide(g.gain, loud * v, s / 3);
        if (c > 0) glide(lp.frequency, c, s / 3);
      },
      move(px, py, pz, s) {
        if (!pan) return;
        glide(pan.positionX, px, s / 3);
        glide(pan.positionY, py, s / 3);
        glide(pan.positionZ, pz, s / 3);
        glide(send.gain, wetOf(ref, away(px, py, pz)), s / 3);
      },
      rate(r) { glide(source.playbackRate, r, 0.1); },
      wall() {},
      stop(s) {
        glide(g.gain, 0, s / 3);
        takes.halt(source, ctx.currentTime + s + 0.05);
      },
    }, source);
    takes.begin(source, take, now, looped ? Math.random() * take.seconds : 0);
    return id;
  }

  /**
   * A loop at a place that moves (a rocket, an engine). Its sound comes over a delay line of distance / 343 m/s: a source that comes near
   * is heard higher, one that goes away lower (Doppler).
   */
  function loop(title, x, y, z, wall) {
    if (!takes.has(title)) return 0;
    const [loud, ref, far] = mix[title], source = new AudioBufferSourceNode(ctx, { loop: true });
    const line = new DelayNode(ctx, { maxDelayTime: LINE }), level = gain(loud);
    const way = route(source.connect(level).connect(line), x, y, z, ref, far, wall, true);
    let delay = Math.min(LINE - 0.1, way.d / SOUND_SPEED), t = ctx.currentTime;
    line.delayTime.value = delay;
    const id = keep({
      mix(v) { glide(level.gain, loud * v, 0.05); },
      move(px, py, pz) {
        const now = ctx.currentTime, dt = Math.max(1e-3, now - t), d = away(px, py, pz);
        t = now;
        delay = Math.max(delay - DOPPLER_MAX * dt, Math.min(delay + DOPPLER_MAX * dt, LINE - 0.1, d / SOUND_SPEED));
        glide(line.delayTime, delay, 0.02);
        glide(way.air.frequency, airCut(d), 0.05);
        glide(way.send.gain, wetOf(ref, d), 0.05);
        way.pan.positionX.value = px;
        way.pan.positionY.value = py;
        way.pan.positionZ.value = pz;
      },
      rate(r) { glide(source.playbackRate, r, 0.05); },
      wall(on) {
        glide(way.wallCut.frequency, on ? OCC_CUT : OPEN, 0.1);
        glide(way.wallGain.gain, on ? OCC_GAIN : 1, 0.1);
      },
      stop() { takes.halt(source, ctx.currentTime + delay); },      // the sound on its way still arrives
    }, source);
    takes.begin(source, takes.first(title));
    return id;
  }

  return {
    open, load, play, far, voice, loop,
    /** A new volume (a part of that of the table) and cut-off (0 = as it is) of a voice or a loop, reached in about `s` s. */
    mix(id, v, c, s) { loops.get(id)?.mix(v, c, s); },
    move(id, x, y, z, s) { loops.get(id)?.move(x, y, z, s); },
    rate(id, r) { loops.get(id)?.rate(r); },
    wall(id, on) { loops.get(id)?.wall(on); },
    stop(id, s) { loops.get(id)?.stop(s); loops.delete(id); },
    /** The ears: the place, the way they look, the way up. */
    ears(x, y, z, fx, fy, fz, ux, uy, uz) {
      const l = ctx.listener;
      at.x = x; at.y = y; at.z = z;
      if (l.positionX) {
        l.positionX.value = x; l.positionY.value = y; l.positionZ.value = z;
        l.forwardX.value = fx; l.forwardY.value = fy; l.forwardZ.value = fz;
        l.upX.value = ux; l.upY.value = uy; l.upZ.value = uz;
      } else {                     // Firefox
        l.setPosition(x, y, z);
        l.setOrientation(fx, fy, fz, ux, uy, uz);
      }
    },
    /** The ears are in a house, or in the open air. */
    indoors(on) {
      if (on === inside) return;
      inside = on;
      place = on ? 'room' : 'yard';
      for (const name in places) glide(places[name].gain, name === place ? 1 : 0, GRAPH.placeGlide);
      glide(outCut.frequency, on ? OUT_INDOORS[1] : OPEN, GRAPH.indoorsGlide);
      glide(outGain.gain, on ? OUT_INDOORS[0] : 1, GRAPH.indoorsGlide);
      glide(outWet.gain, on ? OUT_INDOORS[2] : 1, GRAPH.indoorsGlide);
      glide(rainCut.frequency, on ? RAIN_INDOORS[1] : OPEN, GRAPH.indoorsGlide);
    },
    /** 0 = no rain. */
    rain(level) { bed('rain_loop', (level > 0 ? GRAPH.rain + level : 0) * (inside ? RAIN_INDOORS[0] : 1) * mix.rain_loop[0], GRAPH.indoorsGlide); },
    /** The hearing: the cut-off and the volume of all but the ringing. */
    hearing(cut, level) {
      glide(hearCut.frequency, cut, GRAPH.hearingGlide);
      glide(hearGain.gain, level, GRAPH.hearingGlide);
    },
    /** The hum of the water. */
    under(on) { bed('under_loop', on ? mix.under_loop[0] : 0, GRAPH.underGlide); },
    /** The ears ring after a loud sound of the strength 0..1: a high whistle that drifts a little, with a recording over it. */
    ring(strength) {
      const R = GRAPH.ring, now = ctx.currentTime, len = R.seconds[0] + R.seconds[1] * strength, loud = mix.ear_ring[0] * strength, g = gain(0);
      glide(g.gain, loud * R.level, R.rise);
      glide(g.gain, 0, len / R.fall, now + R.hold);
      g.connect(ringBus);
      for (const [f, a] of R.tones.map(([low, wide, part]) => [low + Math.random() * wide, part])) {
        const osc = new OscillatorNode(ctx, { type: 'sine', frequency: f });
        osc.frequency.setValueAtTime(f, now);
        osc.frequency.linearRampToValueAtTime(f * R.drift, now + len);
        osc.connect(gain(a)).connect(g);
        osc.start(now);
        osc.stop(now + len + 1);
      }
      if (!takes.has('ear_ring')) return;
      const source = new AudioBufferSourceNode(ctx);
      source.connect(gain(loud)).connect(ringBus);
      takes.begin(source, takes.first('ear_ring'), now);
    },
    /** The option of the player, 0..1. */
    volume(v) {
      volume = v;
      if (ctx) glide(outVolume.gain, v, GRAPH.volumeGlide);
    },
    /** For tests: all loops end, and their state. */
    hush() { for (const one of loops.values()) one.stop(0.3); loops.clear(); },
    state: () => JSON.stringify({ context: ctx?.state ?? 'none', rate: ctx?.sampleRate ?? 0, loops: loops.size, place, ...takes?.size() }),
  };
}
