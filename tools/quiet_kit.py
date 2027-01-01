#!/usr/bin/env python3
"""Makes game/weapons/quiet.json, the sapper shovel MPL-50 and the bottle of the quiet mode (#311): python3 tools/quiet_kit.py

All of it is made here; the texture is that of the PKP (worn paint, scratched metal), the colours are paints of `GunModels.SKINS`. In the axes of a
thing that a fist holds: +y up through the fist, 0 = the middle of the fist. The flat of the shovel looks to +z and -z."""
import json
from pathlib import Path

import numpy as np

from flamer import DARK, METAL, PAINT, Part, lathe, spot

OUT = Path(__file__).resolve().parent.parent / 'game/weapons/quiet.json'
UP = [0, 1, 0]
# MPL-50: 50 cm in all, the blade 18 x 15 cm, the handle of birch 3.3 cm thick with a round end
END, NECK, TIP = -0.085, 0.235, 0.415
WIDE = 0.0745


def turned(part, profile, rect, sides=20, v=None):
    lathe(part, [0, 0, 0], UP, profile, rect, sides=sides, v=v)


def handle():
    part = Part()
    knob = [(END - 0.022 * np.sin(a), 0.0205 * np.cos(a)) for a in np.linspace(np.pi / 2, 0, 6)]
    line = [(END + 0.010, 0.0185), (END + 0.03, 0.0158), (-0.02, 0.0165), (0.06, 0.0172), (0.14, 0.0165), (NECK - 0.045, 0.0158)]
    turned(part, knob + line, PAINT)
    return part


def outline(k):
    """Half of the width of the blade at k = 0 (shoulder) .. 1 (point), the side edges nearly parallel, the front a blunt point."""
    side = WIDE * (0.95 + 0.05 * np.clip(k / 0.1, 0, 1))
    front = np.clip((k - 0.70) / 0.30, 0, 1)
    return side * np.sqrt(np.clip(1 - front ** 2.3, 0, 1)) * (1 - 0.10 * front)


def dish(x, k):
    """The blade is a shallow bowl with a rib that runs out of the socket."""
    rib = 0.0065 * np.exp(-(x / 0.011) ** 2) * (1 - np.clip(k / 0.62, 0, 1)) ** 1.2
    return 0.007 * (x / WIDE) ** 2 - 0.006 * np.clip(k, 0, 1) ** 2 + rib


def sheet(part, k0, k1, lo, hi, rect):
    """A piece of the blade: k0..k1 along it, lo..hi = the parts of its half width from the middle to the edge, on both sides and both faces."""
    ks, rows = np.linspace(k0, k1, 26), 7
    for sx in (-1, 1):
        for face in (1, -1):
            s = np.linspace(lo, hi, rows)
            K, S = np.meshgrid(ks, s, indexing='ij')
            X = sx * S * outline(K)
            thick = 0.0011 * np.clip((1 - S) * 9, 0.05, 1) * np.clip((1 - K) * 16, 0.05, 1)
            Z = dish(X, K) + face * thick
            p = np.stack([X, NECK + (TIP - NECK) * K, Z], -1)
            n = np.cross(np.gradient(p, axis=0), np.gradient(p, axis=1))
            n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
            n = np.where(n[..., 2:] * face < 0, -n, n)
            part.grid(p, n, spot(rect, 0.5 + X / WIDE * 2.0, K * 3.0))


def steel():
    """The socket round the handle with its ring, and the painted blade."""
    part = Part()
    turned(part, [(NECK - 0.072, 0.0160), (NECK - 0.072, 0.0188), (NECK - 0.058, 0.0190), (NECK - 0.056, 0.0178), (NECK - 0.006, 0.0172), (NECK + 0.012, 0.0125), (NECK + 0.045, 0.0055), (NECK + 0.075, 0.0)], PAINT, 20)
    sheet(part, 0.0, 0.94, 0.0, 0.90, PAINT)
    for sx in (-1, 1):      # the shoulder has a folded edge for the boot
        a, b = np.array([sx * 0.012, NECK, 0.004]), np.array([sx * WIDE * 0.94, NECK, 0.006])
        lathe(part, a, b - a, [(0, 0.0), (0, 0.0028), (float(np.linalg.norm(b - a)), 0.0028), (float(np.linalg.norm(b - a)), 0.0)], PAINT, sides=8)
    return part


def edge():
    """The ground edge: bare metal round the blade."""
    part = Part()
    sheet(part, 0.02, 0.94, 0.90, 1.0, METAL)
    sheet(part, 0.94, 0.999, 0.0, 1.0, METAL)
    for side in (-1, 1):      # two rivets through the socket
        lathe(part, [side * 0.0165, NECK - 0.035, 0], [side, 0, 0], [(0, 0.0042), (0.0022, 0.0034), (0.003, 0.0)], METAL, sides=10)
    return part


def glass():
    """A half-litre bottle of brown glass, held by its neck, the body up."""
    part = Part()
    body = [(0.172, 0.0), (0.172, 0.024), (0.169, 0.0305), (0.163, 0.0335), (0.066, 0.0335), (0.055, 0.0320), (0.044, 0.0270), (0.032, 0.0200), (0.018, 0.0158), (-0.028, 0.0137), (-0.030, 0.0158), (-0.041, 0.0155), (-0.043, 0.0138), (-0.043, 0.0)]
    turned(part, body[::-1], DARK, 44)
    return part


def label():
    """What is left of its paper."""
    part, t = Part(), np.linspace(-1.15, 1.25, 22)
    torn = 0.5 + 0.5 * np.sin(t * 9) * np.sin(t * 23)
    lo, hi = 0.082 + 0.012 * torn * (t > 0.5), 0.142 - 0.016 * torn * (t < -0.2)
    ring = np.stack([np.sin(t), 0 * t, np.cos(t)], -1)
    part.grid(np.stack([ring * 0.0338 + np.outer(lo, UP), ring * 0.0338 + np.outer(hi, UP)]), np.stack([ring, ring]), np.stack([spot(PAINT, t, 0 * t + 0.1), spot(PAINT, t, 0 * t + 0.9)]))
    return part


def main():
    out = {}
    for name, rows in (('mpl50', (('handle', handle, 'wood'), ('steel', steel, 'olive'), ('edge', edge, 'steel'))), ('bottle', (('glass', glass, 'bottle'), ('label', label, 'paper')))):
        parts = {role: {**make().out(), 'skin': skin} for role, make, skin in rows}
        out[name] = {'like': 'w_pkp', 'parts': parts, 'places': []}
        print(name, {k: len(v['i']) // 3 for k, v in parts.items()})
    OUT.write_text(json.dumps(out, separators=(',', ':')))
    print(OUT, OUT.stat().st_size)


if __name__ == '__main__':
    main()
