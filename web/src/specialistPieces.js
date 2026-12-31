// The local pack has a different silhouette for each head, shoe and glove.
// Save rigid fragments once, on the unpack worker, from the nearest mesh.
// 'membership' is one-based, the same as the cut number in skin.gdshaderinc.
export function pieces(mesh, membership, joints, pack) {
  const { pos, nor, tan, uv, idx, bones, weights } = mesh;
  const count = pos.length / 3, share = joints.map(() => new Float32Array(count));
  for (let k = 0; k < weights.length; k++) {
    const cut = membership[bones[k]];
    if (cut) share[cut - 1][k >> 2] += weights[k];
  }
  return joints.map((joint, cut) => {
    const fraction = share[cut], vertices = [], indices = [], order = new Map();
    for (let i = 0; i < idx.length; i += 3) {
      // All boundary edges collapse to the same point on the joint.
      if (Math.max(fraction[idx[i]], fraction[idx[i + 1]], fraction[idx[i + 2]]) <= .35) continue;
      for (let j = i; j < i + 3; j++) {
        const v = idx[j];
        if (!order.has(v)) {
          order.set(v, vertices.length);
          vertices.push(v);
        }
        indices.push(order.get(v));
      }
    }
    if (!vertices.length) throw Error('Empty cut ' + cut);
    function copy(array, stride) {
      const out = new Float32Array(stride * vertices.length);
      for (let i = 0; i < vertices.length; i++) {
        const v = vertices[i];
        for (let k = 0; k < stride; k++) out[i * stride + k] = array[v * stride + k];
      }
      return out;
    }
    // Rotate about the centre of the fragment, away from the severed end.
    const xyz = copy(pos, 3), lo = [Infinity, Infinity, Infinity], hi = lo.map(x => -x);
    for (let i = 0; i < vertices.length; i++) {
      const w = Math.max(0, Math.min(1, (fraction[vertices[i]] - .35) * 2));
      for (let k = 0; k < 3; k++) {
        const j = 3 * i + k;
        xyz[j] = joint[k] + (xyz[j] - joint[k]) * w;
        lo[k] = Math.min(lo[k], xyz[j]);
        hi[k] = Math.max(hi[k], xyz[j]);
      }
    }
    const centre = lo.map((v, k) => (v + hi[k]) * .5);
    for (let i = 0; i < xyz.length; i++) xyz[i] -= centre[i % 3];
    return {
      centre, support: pack.add(supportPoints(xyz)), pos: pack.add(xyz), nor: pack.add(copy(nor, 3)),
      tan: pack.add(copy(tan, 4)), uv: pack.add(copy(uv, 2)), idx: pack.add(Uint32Array.from(indices)),
    };
  });
}

// Sample the convex hull in fixed directions, including each box face.
// The floor test then needs only a few dozen points regardless of detail.
function supportPoints(xyz) {
  const points = new Set();
  for (let i = -2; i <= 2; i++) for (let j = -2; j <= 2; j++) for (let k = -2; k <= 2; k++) {
    if (Math.max(Math.abs(i), Math.abs(j), Math.abs(k)) !== 2) continue;
    let at = 0, top = -Infinity;
    for (let n = 0; n < xyz.length; n += 3) {
      const projection = xyz[n] * i + xyz[n + 1] * j + xyz[n + 2] * k;
      if (projection > top) { top = projection; at = n; }
    }
    points.add(at);
  }
  return Float32Array.from([...points].flatMap(n => [xyz[n], xyz[n + 1], xyz[n + 2]]));
}
