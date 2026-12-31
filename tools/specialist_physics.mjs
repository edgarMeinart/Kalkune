#!/usr/bin/env bun
// After tools/models.mjs native and the import of Godot: glancing hits and detached parts of the specialists, with the
// output of the worker that the game uses.
import { mkdtempSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url)), home = mkdtempSync(join(tmpdir(), 'siege-'));
try {
  const game = Bun.spawnSync(['godot', '--headless', '--path', join(root, 'game'), '--script',
    join(root, 'tools/specialist_physics.gd'), '--', join(root, 'build')], {
    env: { ...process.env, XDG_DATA_HOME: home }, timeout: 120000,
  });
  const result = game.stdout.toString() + game.stderr.toString();
  console.log(result.trim());
  if (!game.success || /ERROR:/.test(result) || !result.includes('PASS 5280 drops') || !result.includes('edge shots passed'))
    throw Error('Problem with a fitted head or a moving fragment');
} finally {
  rmSync(home, { recursive: true, force: true });
}
