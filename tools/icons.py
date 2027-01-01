#!/usr/bin/env python3
"""The pixel pictures of the HUD and the menus, from the sheets of the image generator.

  uv run --no-project --with pillow --with numpy --with scipy python tools/icons.py <directory of the sheets> <icons/ of the branch issue-assets/professions>

The sheets (`gen_*.png`), the renders of our own models (`own_*.png`, and `gun_*.png` of tools/guns.mjs) and the prompts lie on the branch `issue-assets/icon-art`, in `sheets/`.
game/hud/art/icons.webp  all frames in real pixels, one palette of 48 colours for the icons
game/hud/art/icons.json  name -> {at: [x, y] of the first frame, size, frames, fps, once, rest, ...}; the frames stand side by side
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SRC, OUT = Path(sys.argv[1]), ROOT / "game/hud/art"
SIDE, COLOURS, WIDE = 48, 48, 1024
STILL = {
    "S1": "car btr wheel gas brake park beam horn cam port exit closed gauge vest bag fix money shop lamp house wall ladder eye people crouch prone stand net map shield torch radio bullet1 reload aim bipod",
    "S2": "warning up down left right pause mouse click clickR check wait cloud dawn dusk moon holeShut bones post stronger feint rank1 rank2 rank3 rank4 edge ao shadow bump far tree puddle rays blur pixels sound rest",
    "S3": "tur_sg tur_mg tur_mk semi burst mode kpvt pkt map.you map.way map.far map.flats - aim.turret aim.siege aim.sector nav.next nav.pick wall.straight wall.corner wall.low wall.embrasure "
          "plate.free plate.threatened plate.assault plate.held plate.contested plate.round tyre seat - sign.safe - sign.armed sign.wreck -",
}
# sheet: (columns, [(name, frames a second, played once, the frame that stands still)])
MOVES = {
    "A1": (6, [("cmd_dispatcher", 5, 0, 0), ("cmd_stationmaster", 5, 0, 0), ("cmd_forester", 5, 0, 0), ("cmd_foreman", 5, 0, 0), ("skull", 6, 0, 2), ("flag", 6, 0, 0)]),
    "A2": (4, [("run", 12, 0, 0), None, ("jump", 12, 1, 3), None]),
    "A3": (6, [("flame", 12, 0, 3), ("fire2", 10, 0, 2), ("flare", 10, 0, 3), ("gr2", 7, 0, 3), ("boom", 12, 1, 3), ("fire", 12, 1, 2)]),
    "A4": (6, [("window", 9, 1, 3), ("back", 7, 0, 0), ("peekL", 9, 1, 5), ("lungs", 4, 0, 2), ("lean", 9, 1, 5), ("nest", 3, 0, 1)]),
    "A5": (6, [("door", 9, 1, 3), ("gate", 9, 1, 3), ("hatch", 9, 1, 5), ("curtain", 9, 1, 2), ("panel", 6, 0, 0), ("hole", 5, 0, 3)]),
    "A6": (6, [("clear", 3, 0, 0), ("sun", 3, 0, 0), ("drizzle", 7, 0, 0), ("rain", 10, 0, 0), ("fog", 4, 0, 0), ("snow", 6, 0, 0)]),
    "A7": (6, [("water", 6, 0, 0), ("grass", 5, 0, 0), ("march", 7, 0, 0), ("glow", 5, 0, 2), ("roadblock", 5, 0, 3), ("timer", 6, 0, 0)]),
}
INK = "skull bones flag warning check shop btr car radio tur_mg roadblock march bullet1 flare post nest stronger exit eye feint people hole gate panel".split()
# the vest in the second row of gen_B, px of the sheet
VESTS = {"stand": [(180, 98), (254, 98), (254, 200), (180, 200)], "crouch": [(584, 162), (628, 168), (664, 182), (660, 214), (632, 220), (626, 254), (590, 254)], "prone": [(1030, 210), (1108, 204), (1134, 222), (1110, 224), (1084, 246), (1084, 274), (1032, 276)]}
ONCE = ("move.detonator", "move.snare", "move.stamp")
CLEAN = ("plate.", "ink.", "gun.")      # (the game gives their colour: they stay out of the palette)

frames: dict[str, list[np.ndarray]] = {}
info: dict[str, dict] = {}


def sheet(name: str) -> np.ndarray:
    return np.asarray(Image.open(SRC / f"{name}.png").convert("RGBA")).astype(np.float32)


def cells(pic: np.ndarray, cols: int, rows: int) -> list[np.ndarray]:
    h, w = pic.shape[:2]
    out = [pic[round(r * h / rows):round((r + 1) * h / rows), round(c * w / cols):round((c + 1) * w / cols)].copy() for r in range(rows) for c in range(cols)]
    for p in out:      # what a neighbour left at the rim of the cell
        marks, n = ndimage.label(p[..., 3] > 64, np.ones((3, 3)))
        sizes = np.bincount(marks.ravel(), minlength=n + 1)
        rim = np.unique(np.concatenate([marks[:2].ravel(), marks[-2:].ravel(), marks[:, :2].ravel(), marks[:, -2:].ravel()]))
        p[np.isin(marks, [m for m in rim if m and sizes[m] < 0.12 * sizes[1:].max()]), 3] = 0
    return out


def box_of(pics: list[np.ndarray]) -> tuple[int, int, int, int]:
    """The box round all that shows in any of the frames; a line of a neighbour at the rim does not count."""
    seen = np.max([p[: min(q.shape[0] for q in pics), : min(q.shape[1] for q in pics), 3] for p in pics], axis=0) > 128
    ys, xs = np.where(seen.sum(1) > 2)[0], np.where(seen.sum(0) > 2)[0]
    return xs[0], ys[0], xs[-1] + 1, ys[-1] + 1


def small(pic: np.ndarray, w: int, h: int, scale: float, foot: bool = False) -> np.ndarray:
    """`pic` in w x h real pixels, `scale` px of the sheet for one of them, in the middle; `foot` = at the lower edge."""
    ph, pw = pic.shape[:2]
    x0, y0 = pw / 2 - w * scale / 2, (ph - h * scale) if foot else ph / 2 - h * scale / 2
    out = np.zeros((h, w, 4), np.float32)
    for y in range(h):
        a, b = int(round(y0 + y * scale)), int(round(y0 + (y + 1) * scale))
        for x in range(w):
            c, d = int(round(x0 + x * scale)), int(round(x0 + (x + 1) * scale))
            part = pic[max(a, 0):max(b, 0), max(c, 0):max(d, 0)].reshape(-1, 4)
            if not len(part) or part[:, 3].sum() < 127 * (b - a) * (d - c):
                continue
            # the median of what shows, not the mean: a pixel keeps a colour of the picture
            shows = part[part[:, 3] > 127]
            out[y, x, :3] = np.median(shows, axis=0)[:3] if len(shows) else 0
            out[y, x, 3] = 255 if len(shows) else 0
    return out


def add(name: str, pics: list[np.ndarray], w=SIDE, h=SIDE, **more) -> None:
    x0, y0, x1, y1 = box_of(pics)
    pics = [p[y0:y1, x0:x1] for p in pics]
    scale = max((x1 - x0) / (w - 2), (y1 - y0) / (h - 2))
    frames[name] = [small(p, w, h, scale) for p in pics]
    info[name] = {k: v for k, v in more.items() if v}


def grow(pic: np.ndarray, by: int) -> np.ndarray:
    """The outline of `pic`, `by` px wider at each side, white."""
    on = np.pad(pic[..., 3] > 0, by)
    for _ in range(by):
        on = on | np.roll(on, 1, 0) | np.roll(on, -1, 0) | np.roll(on, 1, 1) | np.roll(on, -1, 1)
    return np.where(on[..., None], 255.0, 0.0).repeat(4, -1).astype(np.float32)


for key, names in STILL.items():
    for name, pic in zip(names.split(), cells(sheet(f"gen_{key}"), 6, 6), strict=True):
        if name != "-":
            add(name, [pic])
for key, (cols, rows) in MOVES.items():
    parts = cells(sheet(f"gen_{key}"), cols, len(rows))
    for r, row in enumerate(rows):
        if row:
            name, fps, once, rest = row
            many = cols * (2 if r + 1 < len(rows) and rows[r + 1] is None else 1)
            add(name, parts[r * cols:r * cols + many], fps=fps, once=bool(once), rest=rest)
for path in sorted(SRC.glob("gun_*.png")):      # tools/guns.mjs: real px and the palette already
    name = path.stem.replace("_", ".")
    frames[name], info[name] = [sheet(path.stem)], {}
for name in ("gr0", "gr1", "c4"):
    add(name, [sheet(f"own_{name}")])
    pic = frames[name][0]      # the outline that the others have
    rim = (grow(pic, 1)[1:-1, 1:-1, 3] > 0) & (pic[..., 3] == 0)
    pic[rim] = (18, 18, 26, 255)
for name, pic in zip(INK, cells(sheet("gen_T"), 5, 5)):
    add(f"ink.{name}", [pic], 24, 24)
    white = frames[f"ink.{name}"][0]
    white[white[..., 3] > 0] = 255

for name in ("tur_sg", "tur_mg", "tur_mk"):      # the three differ by their outline
    pic = np.kron(frames[name][0], np.ones((2, 2, 1), np.float32))
    add(f"ink.{name}", [pic], 24, 24)
    white = frames[f"ink.{name}"][0]
    white[white[..., 3] > 0] = 255

# made from another picture
frames["peekR"], info["peekR"] = [p[:, ::-1] for p in frames["peekL"]], dict(info["peekL"])
frames["nav.prev"], info["nav.prev"] = [frames["nav.next"][0][:, ::-1]], {}
note = frames["money"][0]      # no letters in a picture: a plain medal
yy, xx = np.mgrid[:SIDE, :SIDE]
far = np.hypot(yy - 23.5, xx - 23.5)
note[far < 6.5], note[far < 5.0], note[far < 2.5] = (52, 58, 40, 255), (190, 178, 130, 255), (92, 98, 62, 255)
lamp = frames["c4"][0].copy()      # its lamp blinks
ys, xs = np.where((lamp[..., 3] > 0) & (lamp[..., :3].max(-1) < 75) & (np.mgrid[:SIDE, :SIDE][0] > 6) & (np.mgrid[:SIDE, :SIDE][0] < 22))
y, x = int(np.median(ys)), int(np.median(xs))
frames["c4"][0][y - 1:y + 2, x - 1:x + 2], lamp[y - 1:y + 2, x - 1:x + 2] = (90, 20, 20, 255), (255, 70, 40, 255)
frames["c4"].append(lamp)
info["c4"] = {"fps": 2, "rest": 1}
for pic in frames["fog"]:      # cold, as the night of the menu
    grey = pic[..., :3].mean(-1, keepdims=True)
    pic[..., :3] = np.where(pic[..., 3:] > 0, np.clip((0.35 * pic[..., :3] + 0.65 * grey) * (0.82, 0.93, 1.08), 0, 255), 0)
info["warning"] = info["click"] = info["clickR"] = {}
for pic in frames["water"]:      # blue between the outline and the crest
    light = pic[..., :3].mean(-1)
    pic[(pic[..., 3] > 0) & (light > 26) & (light < 120), :3] += (-8, 34, 74)
frames["check"][0][..., :3] *= np.where(frames["check"][0][..., :3].max(-1, keepdims=True) > 60, (0.72, 1.18, 0.85), 1.0)
for name in [n for n in frames if n.startswith("plate.")]:
    p = frames[name][0]
    grey = p[..., :3].mean(-1, keepdims=True)
    p[..., :3] = np.clip(grey * 255.0 / max(1.0, np.percentile(grey[p[..., 3] > 0], 80)), 0, 255)      # the light part is white: it takes the colour of the state
    frames[name + ".back"], info[name + ".back"] = [grow(p, 2)], {}

disc = frames["plate.assault"][0][..., 3] > 0      # a dark button with a pale rim
rim = disc & ~ndimage.binary_erosion(disc, iterations=3)
frames["sign.mark"], info["sign.mark"] = [np.where(rim[..., None], (241, 236, 221, 255), np.where(disc[..., None], (14, 21, 18, 255), 0)).astype(np.float32)], {}

# the body and the vehicles: greater, the same px
parts = cells(sheet("gen_B"), 3, 3)
for i, stance in enumerate(("stand", "crouch", "prone")):
    bare, dressed = parts[i], parts[i + 3]
    n = min(bare.shape[0], dressed.shape[0])
    x0, y0, x1, y1 = box_of([bare[:n], dressed[:n]])
    best = min((np.abs(np.roll(dressed[:n], (dy, dx), (0, 1))[y0:y1, x0:x1] - bare[y0:y1, x0:x1]).mean(), dy, dx) for dy in range(-12, 13, 2) for dx in range(-12, 13, 2))
    inside = Image.new("L", dressed.shape[1::-1])
    ImageDraw.Draw(inside).polygon([(x - i * 418, y) for x, y in VESTS[stance]], fill=1)
    dressed = np.roll(dressed[:n] * np.asarray(inside)[:n, :, None], best[1:], (0, 1))
    k = parts[0].shape[0] * 0.84 / 70
    a, b = (small(p[y0 - 4:y1 + 4, x0 - 4:x1 + 4], 72, 72, k) for p in (bare[:n], dressed))
    frames[f"body.{stance}"], frames[f"body.{stance}.vest"] = [a], [b]
    for name in (f"body.{stance}", f"body.{stance}.vest"):
        rows = np.where(frames[name][0][..., 3].any(1))[0]
        info[name] = {"box": [int(rows[0]), int(rows[-1]) + 1]}
for name, pic, w, h in (("plan.car", parts[6], 56, 100), ("plan.btr", parts[7], 56, 100), ("plan.turret", parts[8], 52, 92)):
    add(name, [pic], w, h)

# one palette
own = [n for n in frames if not n.startswith(CLEAN)]
for n in own:      # the night of the menu is too dark for a small picture over a night field: all but the outline gets lighter
    for p in frames[n]:
        inside = (p[..., 3] > 0) & (p[..., :3].max(-1) > 34)
        grey = p[inside, :3].mean(-1, keepdims=True)
        p[inside, :3] = np.clip(255.0 * (np.clip(grey + 1.12 * (p[inside, :3] - grey), 0, 255) / 255.0) ** 0.74, 0, 255)
shows = np.concatenate([p[p[..., 3] > 0][:, :3] for n in own for p in frames[n]])
menu = [np.asarray(Image.open(ROOT / f"game/menu/art/{n}.webp").convert("RGBA")).reshape(-1, 4) for n in ("things", "land", "look_0", "look_8")]
menu = np.concatenate([p[p[:, 3] > 200][::7, :3] for p in menu])


def lab(rgb: np.ndarray) -> np.ndarray:
    """OKLab, with the colour almost three times as strong as the light: the rare green and blue keep a place."""
    c = np.asarray(rgb, np.float64) / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    m = np.cbrt(c @ np.array([[0.4122214708, 0.2119034982, 0.0883024619], [0.5363325363, 0.6806995451, 0.2817188376], [0.0514459929, 0.1073969566, 0.6299787005]]))
    return m @ np.array([[0.2104542553, 1.9779984951, 0.0259040371], [0.7936177850, -2.4285922050, 0.7827717662], [-0.0040720468, 0.4505937099, -0.8086757660]]) * (1.0, 2.8, 2.8)


# the groups: a colour counts by the root of its number, the picture of the menu a quarter
bins, count = np.unique(np.concatenate([shows // 6, menu[::4] // 6]).astype(int), axis=0, return_counts=True)
rgb, weight = bins * 6.0 + 3.0, np.sqrt(count)
at = lab(rgb)
picks = [int(np.argmin(at[:, 0]))]
for _ in range(COLOURS - 1):      # the next one is far from all others and not rare
    away = np.min([((at - at[k]) ** 2).sum(1) for k in picks], axis=0)
    picks.append(int(np.argmax(away * weight)))
means = at[picks]
for _ in range(30):
    who = ((at[:, None] - means[None]) ** 2).sum(-1).argmin(1)
    means = np.array([np.average(at[who == k], axis=0, weights=weight[who == k]) if (who == k).any() else means[k] for k in range(COLOURS)])
who = ((at[:, None] - means[None]) ** 2).sum(-1).argmin(1)
colours = np.array([np.average(rgb[who == k], axis=0, weights=weight[who == k]) if (who == k).any() else (0, 0, 0) for k in range(COLOURS)]).round()
(OUT / "palette.json").write_text(json.dumps(["#%02x%02x%02x" % tuple(c) for c in colours.astype(int)]) + "\n")
for n in own:
    for p in frames[n]:
        on = p[..., 3] > 0
        p[on, :3] = colours[((lab(p[on, :3])[:, None] - means[None]) ** 2).sum(-1).argmin(1)]

# the katana and the chainsaw, drawn here and in the finished palette: the other pictures keep their colours
big = Image.new("RGBA", (480, 480))
pen = ImageDraw.Draw(big)
edge = [(180 + 270 * t + 62 * t * (1 - t), 300 - 270 * t + 62 * t * (1 - t)) for t in np.linspace(0, 1, 24)]
back = [(x - 26 * (1 - 0.75 * t), y - 26 * (1 - 0.75 * t)) for (x, y), t in zip(edge, np.linspace(0, 1, 24))]
pen.line([(166, 300), (44, 422)], fill=(40, 42, 50, 255), width=50)
for k in range(4):
    x, y = 146 - 28 * k, 320 + 28 * k
    pen.line([(x - 14, y - 14), (x + 14, y + 14)], fill=(150, 116, 66, 255), width=12)
pen.polygon(edge + back[::-1], fill=(206, 214, 220, 255))
pen.polygon(back + [((a + c) / 2 - 3, (b + d) / 2 - 3) for (a, b), (c, d) in zip(edge, back)][::-1], fill=(120, 132, 146, 255))
pen.line([(130, 262), (208, 340)], fill=(196, 152, 62, 255), width=30)
add("katana", [np.asarray(big).astype(np.float32)])
# … and the chainsaw
big = Image.new("RGBA", (480, 480))
pen = ImageDraw.Draw(big)
pen.line([(118, 296), (52, 250), (40, 330), (96, 392), (190, 392)], fill=(40, 42, 50, 255), width=34, joint="curve")
pen.line([(196, 300), (206, 196), (286, 196), (296, 292)], fill=(40, 42, 50, 255), width=30, joint="curve")
pen.rounded_rectangle((250, 292, 456, 362), 34, fill=(52, 56, 66, 255))
pen.rounded_rectangle((250, 304, 444, 350), 23, fill=(196, 204, 212, 255))
for x in range(262, 440, 30):
    pen.rectangle((x, 280, x + 14, 296), fill=(150, 158, 170, 255))
    pen.rectangle((x + 8, 358, x + 22, 374), fill=(150, 158, 170, 255))
pen.rounded_rectangle((104, 268, 284, 398), 22, fill=(222, 104, 34, 255))
pen.rectangle((120, 346, 268, 366), fill=(150, 62, 24, 255))
pen.ellipse((150, 288, 214, 352), fill=(58, 60, 70, 255))
add("chainsaw", [np.asarray(big).astype(np.float32)])
for name in ("katana", "chainsaw"):
    pic = frames[name][0]
    rim = (grow(pic, 1)[1:-1, 1:-1, 3] > 0) & (pic[..., 3] == 0)
    pic[rim] = (18, 18, 26, 255)
    on = pic[..., 3] > 0
    pic[on, :3] = colours[((lab(pic[on, :3])[:, None] - means[None]) ** 2).sum(-1).argmin(1)]

# the field kit (#287), in the finished palette too: two renders of our models (blender/build_field_kit.py of kalkune-16) and two drawings
# (tools/draw_field_icons.py there)
for name, source in (("claymore", "own_claymore"), ("glass", "own_binoculars"), ("travel", "own_travel"), ("strike", "own_strike")):
    add(name, [sheet(source)])
    pic = frames[name][0]
    rim = (grow(pic, 1)[1:-1, 1:-1, 3] > 0) & (pic[..., 3] == 0)
    inside = (pic[..., 3] > 0) & (pic[..., :3].max(-1) > 34)
    if name in ("claymore", "glass"):      # as the others: lighter than the thing itself
        pic[inside, :3] = 255.0 * (pic[inside, :3] / 255.0) ** 0.66
    pic[rim] = (18, 18, 26, 255)
    on = pic[..., 3] > 0
    pic[on, :3] = colours[((lab(pic[on, :3])[:, None] - means[None]) ** 2).sum(-1).argmin(1)]
    if name in ("claymore", "strike"):      # a mark of the map: its outline
        add(f"ink.{name}", [np.kron(pic, np.ones((2, 2, 1), np.float32))], 24, 24)
        white = frames[f"ink.{name}"][0]
        white[white[..., 3] > 0] = 255

# the quiet mode and the professions (#311): 48 x 48 px in the finished palette already; `move/` has 6 frames side by side
for path in sorted(Path(sys.argv[2]).rglob("*.png")):
    pic = np.asarray(Image.open(path).convert("RGBA")).astype(np.float32)
    many = pic.shape[1] // SIDE
    frames[path.stem] = [pic[:, i * SIDE:(i + 1) * SIDE] for i in range(many)]
    info[path.stem] = {"fps": 6, **({"once": True} if path.stem in ONCE else {})} if many > 1 else {}
add("ink.tag", [np.kron(frames["tag"][0], np.ones((2, 2, 1), np.float32))], 24, 24)
white = frames["ink.tag"][0]
white[white[..., 3] > 0] = 255

# the atlas: rows of equal height, 1 px free round each frame
out, x, y, row = {}, 0, 0, 0
order = sorted(frames, key=lambda n: (-frames[n][0].shape[0], n))
places = {}
for n in order:
    h, w = frames[n][0].shape[:2]
    if x + (w + 1) * len(frames[n]) > WIDE:
        x, y, row = 0, y + row, 0
    places[n], row = (x, y), max(row, h + 1)
    x += (w + 1) * len(frames[n])
atlas = np.zeros((y + row, WIDE, 4), np.uint8)
for n in sorted(frames):
    x, y = places[n]
    h, w = frames[n][0].shape[:2]
    for i, p in enumerate(frames[n]):
        assert p.shape == (h, w, 4) and set(np.unique(p[..., 3])) <= {0, 255} and (p[..., 3] == 0).any(), n
        atlas[y:y + h, x + i * (w + 1):x + i * (w + 1) + w] = p
    out[n] = {"at": [x, y], "size": [w, h], **({"frames": len(frames[n])} if len(frames[n]) > 1 else {}), **info[n]}
OUT.mkdir(exist_ok=True)
Image.fromarray(atlas).save(OUT / "icons.webp", lossless=True, quality=100, method=6)
(OUT / "icons.json").write_text("{\n" + ",\n".join(f" {json.dumps(n)}: {json.dumps(v)}" for n, v in out.items()) + "\n}\n")
print(f"{len(out)} pictures, {sum(len(f) for f in frames.values())} frames, {atlas.shape[1]} x {atlas.shape[0]}, {(OUT / 'icons.webp').stat().st_size} bytes")
