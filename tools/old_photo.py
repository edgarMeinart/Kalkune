#!/usr/bin/env python3
"""Makes an old photograph of the notes (game/life/art) from a picture of the game.

  uv run --no-project --with pillow --with numpy python tools/old_photo.py <picture> <out.webp> [left top right bottom, 0..1]
"""
import sys

import numpy as np
from PIL import Image, ImageFilter, ImageOps

src, out, *box = sys.argv[1:]
im = Image.open(src).convert("RGB")
a, b, c, d = map(float, box) if box else (0, 0, 1, 1)
im = im.crop((int(a * im.width), int(b * im.height), int(c * im.width), int(d * im.height)))
im = ImageOps.autocontrast(ImageOps.fit(im, (840, 560)).convert("L").filter(ImageFilter.GaussianBlur(0.9)), cutoff=(1, 2))
v = np.asarray(im, float) / 255
v = v ** 0.72
v = v + 0.12 * np.sin(2 * np.pi * (v - 0.5)) * -0.6          # more contrast in the middle
rng = np.random.default_rng(sum(out.encode()))
grain = np.asarray(Image.fromarray(rng.normal(128, 46, v.shape).clip(0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(0.7)), float) / 255 - 0.5
y, x = np.mgrid[-1:1:560j, -1:1:840j]
v = (0.1 + 0.8 * v + 0.13 * grain) * (1 - 0.22 * (x * x + y * y)) + 0.05
for _ in range(7):                                         # hairs and scratches
    p, q, s = rng.uniform(0, 840), rng.uniform(0, 560), rng.uniform(-0.4, 0.4)
    n = np.arange(int(rng.uniform(30, 160)))
    v[(q + n).astype(int).clip(0, 559), (p + s * n + 3 * np.sin(n / 23)).astype(int).clip(0, 839)] += 0.22
v = v.clip(0, 1)[..., None]
tone = (1 - v) * np.array([38, 28, 22]) + v * np.array([236, 222, 190])
card = np.full((612, 892, 3), (238, 231, 212), float)
card[26:-26, 26:-26] = tone
Image.fromarray(card.clip(0, 255).astype("uint8")).save(out, quality=80, method=6)
