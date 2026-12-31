#!/usr/bin/env bun
// Optional offline check after installing the preview. Test glancing
// hits and detached parts in Godot with the worker output used in the game.
import { mkdtempSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';
import { checkBakes } from './specialists.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));
const dir = mkdtempSync(join(tmpdir(), 'siege-'));
const base = join(root, 'build/specialists/models');
try {
  await checkBakes(join(base, 'specialists'), base, (id, data) => Bun.write(join(dir, id + '.pack'), data));
  await Bun.write(join(dir, 'specialists.json'), Bun.file(join(base, 'specialists/specialists.json')));
  const game = Bun.spawnSync(['godot', '--headless', '--path', join(root, 'game'), '--script',
    join(root, 'tools/specialist_physics.gd'), '--', dir], {
    env: { ...process.env, XDG_DATA_HOME: dir }, timeout: 120000,
  });
  const result = game.stdout.toString() + game.stderr.toString();
  console.log(result.trim());
  if (!game.success || /ERROR:/.test(result) || !result.includes('PASS 5280 drops') || !result.includes('edge shots passed'))
    throw Error('Problem with a fitted head or a moving fragment');
} finally {
  rmSync(dir, { recursive: true, force: true });
}
