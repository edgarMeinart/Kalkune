#!/usr/bin/env python3
"""Makes the sounds of the world in data/sfx: guns, steps, the dead, vehicles, blasts, the place, the interface.

python3 tools/world_sounds.py [title ...]      all titles, or only these; the other files stay as they are
python3 tools/world_sounds.py --table <file>   the loudness of all files of data/sfx that this script makes

The recipes are in tools/world_sounds/*.py. A recipe gives samples; here they get one loudness for all takes of a title, a limit
for the peaks, and a file: mono Ogg Vorbis, 44.1 kHz. All chance has a fixed seed: the same files come again. A file here with the
name of a file of the model archive takes its place (tools/build.sh, tools/models.mjs native). The sources with their licences go
into data/sfx/LICENSE_world.txt, which the page "Credits" reads (tools/credits.mjs). The downloads stay in ~/.cache/k16-sfx.

Needs numpy and ffmpeg. The tools for samples are those of tools/shell_sounds.py."""
import importlib
import json
import os
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE / 'world_sounds'))
import kit      # noqa: E402

OUT = HERE.parent / 'data/sfx'
PARTS = ['guns', 'hands', 'blasts', 'steps', 'dead', 'engines', 'place', 'life', 'signs', 'siege', 'bosses', 'flats']


def titles():
    """title -> Sound of all parts."""
    out = {}
    for part in PARTS:
        for title, sound in importlib.import_module(part).SOUNDS.items():
            assert title not in out, title
            out[title] = sound
    return out


def make(title):
    """Writes all takes of a title: {file: [sources]}."""
    sound, used = titles()[title], {}
    takes = []
    for i, recipe in enumerate(sound.takes):
        kit.start(f'{title} {i}')
        takes.append(np.asarray(recipe(), float))
        used[name_of(title, i, len(sound.takes))] = sorted(map(str, kit.used()))
    for i, x in enumerate(takes):
        x = kit.leveled(x if sound.loop else kit.trimmed(x), sound.loud, sound.peak, sound.loop)
        path = OUT / name_of(title, i, len(takes))
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ar', str(kit.RATE), '-ac', '1', '-i', '-', '-c:a', 'libvorbis', '-q:a', str(sound.quality),
                        '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', path], check=True, input=x.astype(np.float32).tobytes())
    return used


def name_of(title, i, count):
    return f'{title}_{i + 1}.ogg' if count > 1 else f'{title}.ogg'


def main(only):
    everything = titles()
    if wrong := set(only) - set(everything):
        raise SystemExit(f'no such title: {", ".join(sorted(wrong))}')
    OUT.mkdir(exist_ok=True)
    book = HERE / 'world_sounds/sources.json'      # file -> its sources, of the last run of each title
    known = json.loads(book.read_text()) if book.exists() else {}
    with ProcessPoolExecutor(min(3, os.cpu_count())) as pool:
        for title, used in zip(only or everything, pool.map(make, only or list(everything))):
            known.update(used)
            print(f'{title}: {len(used)}')
    files = {name_of(t, i, len(s.takes)) for t, s in everything.items() for i in range(len(s.takes))}
    for old in set(known) - files:
        known.pop(old)
        (OUT / old).unlink(missing_ok=True)
    book.write_text(json.dumps(known, indent=0, sort_keys=True) + '\n')
    lines = [f'{name:26s}{licence:14s}{text}' for name in sorted(known) for licence, text in map(kit.credit, known[name])]
    (OUT / 'LICENSE_world.txt').write_text('tools/world_sounds.py made these files from the sources below (cut, mixed, other speed, filters, distortion, level).\n'
                                           'A file that is not in the list is made by the script alone, without a recording: CC0 1.0.\n\n' + '\n'.join(lines) + '\n')


if __name__ == '__main__':
    main(sys.argv[1:])
