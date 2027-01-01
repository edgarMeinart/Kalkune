#!/usr/bin/env bun
// Puts the sounds of the web build into packs (web/src/sounds.js), in the order in which the game asks for them (game/audio/mix.json).
//   sounds.mjs <directory of the sounds in the build>
import { readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = dirname(dirname(fileURLToPath(import.meta.url))), dir = process.argv[2], SIZE = 1.5e6;
const { takes } = JSON.parse(readFileSync(join(ROOT, 'game/audio/mix.json'), 'utf8'));
const code = readFileSync(join(ROOT, 'game/audio/audio.gd'), 'utf8'), [first, late] = ['FIRST', 'LATE'].map((n) => new RegExp(new RegExp(`^const ${n} := "(.+?)"`, 'm').exec(code)[1]));
const group = (t) => (late.test(t) ? 2 : first.test(t) ? 0 : 1);
const names = [0, 1, 2].map((x) => Object.keys(takes).filter((t) => group(t) === x).flatMap((t) => Array.from({ length: takes[t] }, (_, i) => `${t}${takes[t] > 1 ? `_${i + 1}` : ''}.ogg`)));
const packs = [], files = {};
for (const group of names) {
  let parts = [], size = 0;
  const end = () => { if (parts.length) { writeFileSync(join(dir, `pack_${packs.length}.bin`), Buffer.concat(parts)); packs.push(`pack_${packs.length}.bin`); parts = []; size = 0; } };
  for (const name of group) {
    const bytes = readFileSync(join(dir, name));
    files[name] = [packs.length, size, bytes.length];
    parts.push(bytes);
    size += bytes.length;
    rmSync(join(dir, name));
    if (size > SIZE) end();
  }
  end();
}
for (const name of readdirSync(dir)) if (name.endsWith('.ogg')) rmSync(join(dir, name));      // a take of the archive that no title has any more
writeFileSync(join(dir, 'packs.json'), JSON.stringify({ packs, files }));
console.log(`sounds: ${Object.keys(files).length} files in ${packs.length} packs`);
