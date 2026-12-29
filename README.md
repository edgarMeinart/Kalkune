Pictures for the issue "Replace all icons drawn by Claude". Keep this branch: the issue shows its files. It is never merged.

- `i/` each icon as the game draws it now, 256 × 256 px on a dark ground
- `s/` one sheet for each group
- `style.webp` the target style: the pictures of the main menu
- `icons.json` name, group, what to draw, animation, source
- `sheets/` the new pictures as the image generator of Codex made them on 2026-12-29 (model gpt-6.2-sol, low effort), with the prompts in `generate.py` and `extra_*.json`. `own_*.png` are renders of our own models (`own_models.py`): the generator refused a sheet with explosives. `tools/icons.py` of the game makes the atlas from them.
- `sheets/gun_*.png` the plain guns, drawn by the game from its models (`tools/guns.mjs`).
