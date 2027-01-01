// The lorries and the tractor of Selhoztekhnika that stand on their wheels are vehicles of the server (`SELHOZ` in tools/parked_cars.py of kalkune-16-server): their faces in
// kvartal.glb (build_selhoz.py) go, in the picture and in the collision. The wrecks without wheels stay.

const NORTH = [195.6, -146.5, 136.75, -1.95 + 0.15], YARD = [257, -34, 48.75];
/** The frame, the place and the turn (degrees) in it, half the length, and in the yard the height of the ground; the middle of a tractor lies 0.16 m before its place. */
const MACHINES = [[NORTH, 2.6, -4.2, -90, 3.2], [NORTH, 17.0, -4.4, -90, 3.4], [NORTH, 24.2, -4.76, -90, 1.9], [YARD, -104.5, 0.5, 8, 3.2, -2.1], [YARD, -104.0, -6.0, 3, 3.4, -2.13]];
const WIDE = 1.2, HIGH = 2.6, PAD = 0.06;

/** {x, z, c, s (the way of the nose), y, long} */
export const BOXES = MACHINES.map(([[cx, cz, deg, floor], u, v, turn, long, ground]) => {
  const a = deg * Math.PI / 180, t = (deg + turn) * Math.PI / 180, c = Math.cos(a), s = Math.sin(a);
  const x = cx + u * c - v * s, z = cz + u * s + v * c;
  return { x, z, c: Math.cos(t), s: Math.sin(t), y: floor ?? ground, long };
});

/** The point (x, y, z) is in the box `b`. */
const holds = (b, x, y, z) => {
  const dx = x - b.x, dz = z - b.z;
  return Math.abs(dx * b.c + dz * b.s) <= b.long + PAD && Math.abs(dz * b.c - dx * b.s) <= WIDE + PAD && y >= b.y - 0.3 && y <= b.y + HIGH;
};

/** What lies under the machines stays. */
export const isFloor = (material) => /gravel|floor|soil|grass|track|asphalt/.test(material);

/** `idx` without the triangles of the machines; `at(v)` = the place of vertex v. */
export function withoutParked(idx, at, boxes = BOXES) {
  const inside = (b, i) => [0, 1, 2].every((k) => holds(b, ...at(idx[i + k])));
  const out = [];
  let cut = false;
  for (let i = 0; i < idx.length; i += 3) {
    if (boxes.some((b) => inside(b, i))) cut = true;
    else out.push(idx[i], idx[i + 1], idx[i + 2]);
  }
  return cut ? idx.constructor.from(out) : idx;
}
