// The takes of the sounds: the files of Vorbis stay (25 MB for all), and only what plays is decoded. All of them decoded are 450 MB.
// A take is decoded when it is chosen, some ms on a thread of the browser, and its sound begins then. Over `budget` bytes the takes
// that were not heard for the longest time go again.

const LATE = 0.6;      // s: a single sound that is later than this does not come any more

/** The seconds of a file of Ogg Vorbis: the last position of its last page through its rate. NaN = it is another file. */
export function secondsOf(bytes) {
  const b = new Uint8Array(bytes), v = new DataView(bytes), sign = (i) => b[i] === 0x4f && b[i + 1] === 0x67 && b[i + 2] === 0x67 && b[i + 3] === 0x53;
  if (b.length < 58 || !sign(0)) return NaN;
  const first = 27 + b[26];      // the first page has the head: 1, 'vorbis', the version (4), the channels (1), the rate
  let i = b.length - 27;
  while (i > 0 && !sign(i)) i--;
  return (v.getUint32(i + 6, true) + v.getUint32(i + 10, true) * 2 ** 32) / v.getUint32(first + 12, true);
}

export function createTakes({ ctx, budget, fault }) {
  const all = new Map(), last = new Map(), begun = new WeakMap();      // title → its takes
  let decoded = 0;

  function decode(take) {
    return take.work ??= ctx.decodeAudioData(take.bytes.slice(0)).then((buffer) => {
      take.buffer = buffer;
      take.size = 4 * (buffer.length ?? 0) * (buffer.numberOfChannels ?? 1);
      decoded += take.size;
      take.used = Math.max(take.used, ctx.currentTime);
      shrink();
      return buffer;
    }).catch((e) => { take.work = null; fault(`${take.title}: ${e?.message ?? e}`); });
  }

  function shrink() {
    if (decoded <= budget) return;
    const now = ctx.currentTime, old = [...all.values()].flat().filter((t) => t.buffer && t.bytes && t.used < now).sort((a, b) => a.used - b.used);
    for (const t of old) {
      if (decoded <= budget) return;
      decoded -= t.size;
      t.buffer = t.work = null;
    }
  }

  return {
    /** `files` = the bytes of each take. A file whose length cannot be read is decoded at once. */
    async add(title, files) {
      const takes = files.map((bytes) => ({ title, bytes, seconds: secondsOf(bytes), buffer: null, work: null, size: 0, used: 0 }));
      for (const t of takes) if (!(t.seconds > 0)) { t.seconds = (await decode(t))?.duration; t.bytes = null; }
      all.set(title, takes.filter((t) => t.seconds > 0));
      return all.get(title).length;
    },
    has: (title) => all.has(title),
    first: (title) => all.get(title)?.[0],
    /** A take by chance, not the same one two times in sequence. One that is ready goes before one that must be decoded, which then is ready the next time. */
    choose(title) {
      const takes = all.get(title);
      if (!takes) return null;
      let i = Math.floor(Math.random() * takes.length);
      if (takes.length > 1 && i === last.get(title)) i = (i + 1) % takes.length;
      if (!takes[i].buffer) {
        const ready = takes.findIndex((t, k) => t.buffer && k !== last.get(title));
        if (ready >= 0) { decode(takes[i]); i = ready; }
      }
      last.set(title, i);
      return takes[i];
    },
    /** `source` plays the take from `start` (s of the clock), at once when it is decoded. */
    begin(source, take, start = ctx.currentTime, offset = 0) {
      const state = { on: false, off: false };
      begun.set(source, state);
      take.used = source.loop ? Infinity : Math.max(take.used, start + take.seconds * 2);
      const run = () => {
        if (state.off) return;
        const late = ctx.currentTime - start;
        if (!source.loop && late > LATE) { source.onended?.(); return; }
        source.buffer = take.buffer;
        source.start(Math.max(start, ctx.currentTime), offset);
        state.on = true;
      };
      state.take = take;
      if (take.buffer) run();
      else decode(take).then((buffer) => buffer && run());
    },
    /** The end of a source, also of one that did not begin yet. */
    halt(source, at) {
      const state = begun.get(source);
      if (source.loop && state) state.take.used = at;
      if (state && !state.on) { state.off = true; source.onended?.(); } else source.stop(at);
    },
    /** Bytes: of the files, and of what is decoded now. */
    size: () => ({ files: [...all.values()].flat().reduce((n, t) => n + (t.bytes?.byteLength ?? 0), 0), decoded }),
  };
}
