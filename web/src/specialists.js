// The specialists of the great siege. Each uses the binary library of its
// family for interactions with the world.
export const sources = {
  sprinter: 'thin', jumper: 'thin', frog: 'thin', vomit: 'fat', gas: 'fat',
  sharkhead: 'thin', chainsawhead: 'avg', pinhead: 'brute', succubus: 'fem',
  incubus: 'avg', witch: 'fem',
};

// The binary header excludes tracks that the ordinary family never plays.
// Include the ranged actions and the run used to cross the fields.
const actions = {
  gas: ['Spit', 'Run1'], vomit: ['Spit', 'Run1'], incubus: ['Scream', 'Run1'], chainsawhead: ['Run1'],
};

export function rigFiles(url) {
  const id = /zombies_(\w+)\.glb$/.exec(url)[1], family = Object.hasOwn(sources, id) ? sources[id] : id;
  return { binary: url.replace(/zombies_\w+\.glb$/, `clips_${family}.bin`), keep: actions[id] ?? [] };
}
