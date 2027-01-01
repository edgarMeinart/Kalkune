#!/usr/bin/env bun
// The authors of the models and the sounds for the page "Credits" of the menu, from the licence files of the model archive: so each new
// model brings its author by itself. What is not in one of the known forms stays as a paragraph, and nothing gets lost.
//   credits.mjs <directory of the models> [<other directory> ...] <file to write>
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { basename, join } from 'node:path';

const FREE = /^CC0/;
/** 'Makarov PM: "Pistol Makarov PM" by Sir Erdees https://…', with `based on` and `(https://…), CC BY 4.0. Changes: …` too. */
const MODEL = /^(.+?): (?:.*?\bbased on )?"(.+?)" by (.+?)[\s,(]+(https:\/\/[^\s),]+)/;
const SOUND = /^(\S+\.ogg)\s*(CC0 1\.0|CC BY(?:-NC|-SA)* \d\.\d)\s+(.+?), (?:(.+), )?(https?:\/\/\S+)(?: \((.+)\))?$/;

/** The lines of a paragraph that begin with a space belong to the line before them. */
const joined = (text) => text.trimEnd().replace(/\r/g, '').replace(/\n[ \t]+/g, ' ').split('\n');

/** `files` = { path: text }. → { works: [{ what, title, by, url, licence }], sounds: [{ title, by, url, licence }], thanks: [name], notes: [text] } */
export function creditsOf(files) {
  const works = [], sounds = new Map(), thanks = new Set(), notes = [];
  for (const [path, text] of Object.entries(files).sort()) {
    const licence = /CC BY(?:-NC|-SA)* \d\.\d/.exec(text)?.[0] ?? 'CC0 1.0';
    let rest = [];
    const end = () => { if (rest.length) notes.push(rest.join(' ')); rest = []; };
    for (const line of joined(text)) {
      const sound = SOUND.exec(line), model = sound ? null : MODEL.exec(line);
      if (sound) {
        const [, , kind, by, title = '', url, part] = sound, name = title.replace(/^"|"$/g, '') || part || basename(url);
        if (FREE.test(kind)) thanks.add(by); else sounds.set(`${url} ${kind}`, { title: name, by, url, licence: kind });
      } else if (model) {
        const [, what, title, by, url] = model;
        works.push({ what, title, by, url, licence });
      } else if (line.trim()) rest.push(line.trim());
      else end();
    }
    end();
  }
  const order = (a, b) => a.localeCompare(b, 'en', { sensitivity: 'base' });
  return { works, sounds: [...sounds.values()].sort((a, b) => order(a.by, b.by) || order(a.title, b.title)), thanks: [...thanks].sort(order), notes };
}

if (import.meta.main) {
  const dirs = process.argv.slice(2), out = dirs.pop();
  const files = Object.fromEntries(dirs.flatMap((dir) => readdirSync(dir, { recursive: true }).filter((n) => /^LICEN[SC]E.*\.txt$/.test(basename(n))).map((n) => [join(dir, n), readFileSync(join(dir, n), 'utf8')])));
  const all = creditsOf(files);
  if (!all.works.length || !all.sounds.length) throw new Error(`credits.mjs: no authors in ${dirs}`);
  writeFileSync(out, JSON.stringify(all));
  console.log(`credits: ${all.works.length} models, ${all.sounds.length} sounds, ${all.thanks.length} names of CC0, ${all.notes.length} notes`);
}
