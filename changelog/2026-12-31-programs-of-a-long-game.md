# The page makes no program of the graphics card in a long game

Date: 2026-12-31.

## The fault

A script played 20 minutes on a private server. It had a fight in the yard, the night, a drive to Tirgonu iela, the guns of the BTR and a death. The page made seven programs of the graphics card in the game. A new program can hold the picture. The two of the far town kept the graphics process busy for 90 ms.

- The ground and the river of the far town. The tool that collects the programs looked at the far town only from the yard.
- The grey picture after the own death, and the copy of the picture that it needs.
- The sight of the BTR.
- The small lamp of an own charge. The engine threw this program away with the charge, and it made it again for the next one.

## What changes

- `tools/programs.mjs` looks at all of them. `programs.bin` has 152 programs, before 146.
- One material of the lamp stays while the game runs, so its program stays too (`game/weapons/charges.gd`).

## Checks

Linux, NVIDIA, Chrome.

- The same chapters again, and three deaths by an own charge: no program after the entry.
- The first death in the yard, three times before and three times after. The longest wait between two frames was 35.7, 35.5 and 35.6 ms. Now it is 18.4, 14.6 and 18.1 ms.
- Tests: `weapons`.

One long wait stays: 42 to 60 ms after a death at the brick works. It was there before, and it is no program. Not measured: a Mac, and how much longer its first visit is with six programs more.

## The texts of the engine

The engine writes up to six texts of a shader when it draws it for the first time. It does so also when the graphics card has the program already. For the river of the far town one frame took 62 ms at the brick works.

The loading now draws a grain of three more materials (`Shaders.grains`): this water, the near ground of the far town and the lamp of the charge. Two runs to the same place wrote no text of the water any more. Tests: `territory`, `weapons`.
