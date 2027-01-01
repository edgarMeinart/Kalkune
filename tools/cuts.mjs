// Straight cuts in a cloud: smoke has no straight edge along the rows or the columns of the screen. When a picture has one, the shader of
// the smoke read a wrong texture for the depth, or a pass drew only a part of the screen.
const NONE = 5, CLOUD = 16;      // of 255: the cloud is not there; it is there

/** The pixels of a PNG file as { w, h, rgb }. */
export async function pixels(file) {
  const [w, h] = (await Bun.$`magick identify -format ${'%w %h'} ${file}`.text()).split(' ').map(Number);
  return { w, h, rgb: new Uint8Array(await Bun.$`magick ${file} -alpha off -depth 8 rgb:-`.arrayBuffer()) };
}

/**
 * `before` and `now` = the same view without and with the cloud. The answer: [{ along: 'row' | 'column', at, from, length }], the straight lines
 * of at least `least` (a part of the side of the picture) where the cloud begins or ends within 3 pixels, the longest first.
 */
export function cuts(before, now, least = 0.1) {
  const { w, h } = now, change = new Uint8Array(w * h), out = [];
  if (before.w !== w || before.h !== h) throw new Error('the two pictures have not the same size');
  for (let i = 0, k = 0; i < change.length; i++, k += 3) change[i] = Math.max(Math.abs(now.rgb[k] - before.rgb[k]), Math.abs(now.rgb[k + 1] - before.rgb[k + 1]), Math.abs(now.rgb[k + 2] - before.rgb[k + 2]));
  // an edge or a thin line of the view itself (a sill, a seam of the wall, the own gun that sways) says nothing: the smoke can have the colour of one side of it
  const same = (i, j) => { for (let c = 0; c < 3; c++) if (Math.abs(before.rgb[3 * i + c] - before.rgb[3 * j + c]) > CLOUD) return false; return true; };
  const look = (along, lines, length, step, next) => {
    for (let at = 6; at < lines - 6; at++) {
      let run = 0, gaps = 0, best = 0, end = 0;
      const base = at * step;
      for (let j = 0; j < length; j++) {
        const i = base + j * next, a = change[i - 2 * step], b = change[i + 2 * step], here = change[i];
        const edge = (a < NONE && b > CLOUD) || (b < NONE && a > CLOUD) || (here < NONE && a > CLOUD && b > CLOUD);
        if (edge && same(i - 6 * step, i + 6 * step) && [-2, 0, 2].every((n) => same(i - 6 * step, i + n * step))) { run++; gaps = 0; if (run > best) { best = run; end = j; } } else if (same(i - 6 * step, i + 6 * step) && same(i - 2 * step, i + 2 * step) && ++gaps > 6) run = 0;      // rain and grass cross the line
      }
      if (best >= least * length) out.push({ along, at, from: end - best, length: best });
    }
  };
  look('column', w, h, 1, w);
  look('row', h, w, w, 1);
  // a line shows in some pixels beside it too
  out.sort((a, b) => b.length - a.length);
  return out.filter((c, i) => !out.slice(0, i).some((d) => d.along === c.along && Math.abs(d.at - c.at) < 5));
}
/** The part of the picture that the cloud covers. */
export function covered(before, now) {
  let n = 0;
  for (let k = 0; k < now.rgb.length; k += 3) if (Math.abs(now.rgb[k] - before.rgb[k]) > CLOUD) n++;
  return n / (now.rgb.length / 3);
}
