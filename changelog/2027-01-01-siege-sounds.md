# The siege, the bosses and the houses have new sounds, and the page needs less memory

2027-01-01. Pull request: [#337](https://github.com/edgarMeinart/Kalkune/pull/337)

## What changes for the player

- **The siege.** The siren of the town has two horns that are not in tune, and the walls of the blocks give it back. Each wave, a boss, the first one that is seen, the victory and the loss have their own music. The wait and the fight have a new piece of 48 s each. All pieces are in D minor, so one can begin over the other.
- **The bosses.** The brute has a chest: a second voice one octave lower. His steps and his blow of both fists are heavy now: the blow was quieter than his cry of pain, and is 6 dB louder. The siren weeps quietly and screams loudly. The glutton gurgles, bursts, and it rains.
- **Doors.** A door of a room, a door of a flat and a door of steel (entrance, cellar, garage, hatch) sound different. A steel door falls shut in the echo of the stair hall.
- **Houses.** Light switches are heard again. Behind the walls somebody walks over your head, opens a tap, shuts his door and turns the key, or goes up the stairs. The television, the music and the talk of the neighbours are equally loud now.

## The memory of the page

The page decoded every take after the start and kept it for the whole visit: about 2370 s of sound, 450 MB as samples at 48 kHz.

Now the page keeps the files as they are and decodes a take when it plays (`web/src/takes.js`). The decoded takes have a limit of 64 MB. When it is full, the takes that were not heard for the longest time go. In the real page:

| | Files | Decoded |
| --- | --- | --- |
| Before (computed from the lengths) | 0 | about 450 MB |
| After the load of all 422 titles | 22.8 MB | 23.3 MB |
| After shots at three places, four blasts, a walk, a rainy night and a train | 22.8 MB | 63.1 MB |
| After 50 more titles one after the other | 22.8 MB | 63.9 MB |

A take that is not decoded begins some milliseconds late. When another take of the same title is ready, that one plays, and the chosen one is decoded for the next time. A single sound that is more than 0.6 s late does not come.

## Listen

[The siren](audio/2027-01-01-siege-sounds/siege_start.mp3), [a wave](audio/2027-01-01-siege-sounds/siege_wave_1.mp3), [the wait](audio/2027-01-01-siege-sounds/siege_tension_loop.mp3), [the fight](audio/2027-01-01-siege-sounds/siege_battle_loop.mp3), [victory](audio/2027-01-01-siege-sounds/siege_win.mp3), [loss](audio/2027-01-01-siege-sounds/siege_lose.mp3), [the brute](audio/2027-01-01-siege-sounds/boss_brute_roar_1.mp3) and [his blow](audio/2027-01-01-siege-sounds/boss_brute_slam_1.mp3), [the siren woman](audio/2027-01-01-siege-sounds/boss_siren_scream_1.mp3), [the glutton](audio/2027-01-01-siege-sounds/boss_glutton_idle_1.mp3), [a door of steel](audio/2027-01-01-siege-sounds/door_steel_close_1.mp3), [a door of a flat](audio/2027-01-01-siege-sounds/door_flat_close_1.mp3), [the stairs](audio/2027-01-01-siege-sounds/flat_stairs_2.mp3), [a tap](audio/2027-01-01-siege-sounds/flat_tap_2.mp3).

## Loudness before and after

LUFS of the loudest 0.4 s; the number in brackets is the difference between the loudest and the quietest take. "In the game" = with the volume in `mix.json`.

| Sound | Takes | LUFS (spread) | In the game | Takes | LUFS (spread) | In the game |
| --- | --- | --- | --- | --- | --- | --- |
| `siege_start` | 1 | -11.0 (0.0) | -17.0 | 1 | -13.0 (0.0) | -16.7 |
| `siege_warn` | 1 | -16.1 (0.0) | -20.5 | 1 | -16.0 (0.0) | -20.4 |
| `siege_wave` | 2 | -15.3 (0.3) | -19.8 | 3 | -14.0 (0.1) | -18.5 |
| `siege_boss` | 1 | -14.9 (0.0) | -16.8 | 1 | -12.9 (0.0) | -14.8 |
| `siege_first` | 1 | -11.2 (0.0) | -17.2 | 1 | -14.9 (0.0) | -19.3 |
| `siege_win` | 1 | -11.5 (0.0) | -17.5 | 1 | -14.0 (0.0) | -17.7 |
| `siege_lose` | 1 | -15.6 (0.0) | -20.0 | 1 | -14.1 (0.0) | -18.5 |
| `siege_tension_loop` | 1 | -14.4 (0.0) | -24.9 | 1 | -17.0 (0.0) | -25.0 |
| `siege_battle_loop` | 1 | -14.4 (0.0) | -22.4 | 1 | -14.9 (0.0) | -22.4 |
| `siege_heart` | 2 | -18.2 (0.3) | -20.2 | 2 | -17.9 (0.0) | -19.8 |
| `boss_brute_roar` | 3 | -12.6 (3.5) | -12.6 | 3 | -10.6 (0.1) | -10.6 |
| `boss_brute_step` | 4 | -19.1 (3.2) | -19.1 | 4 | -15.9 (0.1) | -15.9 |
| `boss_brute_charge` | 2 | -15.1 (0.1) | -15.1 | 2 | -12.0 (0.0) | -12.0 |
| `boss_brute_slam` | 3 | -17.9 (0.3) | -17.9 | 3 | -11.6 (0.0) | -11.6 |
| `boss_brute_hurt` | 4 | -9.5 (1.9) | -12.6 | 4 | -14.1 (0.0) | -17.2 |
| `boss_brute_death` | 1 | -18.5 (0.0) | -18.5 | 1 | -11.6 (0.0) | -11.6 |
| `boss_siren_weep_loop` | 1 | -12.7 (0.0) | -17.1 | 1 | -18.2 (0.0) | -19.1 |
| `boss_siren_scream` | 3 | -12.4 (0.9) | -12.4 | 3 | -11.1 (0.1) | -11.1 |
| `boss_siren_hurt` | 3 | -11.1 (1.1) | -13.0 | 3 | -15.1 (0.2) | -17.0 |
| `boss_siren_death` | 1 | -10.1 (0.0) | -10.1 | 1 | -12.2 (0.0) | -12.2 |
| `boss_glutton_idle` | 4 | -15.7 (2.3) | -16.6 | 4 | -16.0 (0.1) | -16.9 |
| `boss_glutton_spit` | 3 | -18.3 (1.4) | -18.3 | 3 | -13.0 (0.1) | -13.0 |
| `boss_glutton_hurt` | 3 | -12.1 (1.1) | -14.1 | 3 | -15.0 (0.1) | -17.0 |
| `boss_glutton_death` | 1 | -18.1 (0.0) | -18.1 | 1 | -11.4 (0.0) | -11.4 |
| `door_open` | 3 | -23.9 (2.6) | -29.9 | 4 | -24.2 (0.1) | -28.6 |
| `door_close` | 4 | -20.3 (5.7) | -24.7 | 4 | -20.1 (0.2) | -24.5 |
| `door_creak` | 3 | -19.1 (2.4) | -29.5 | 3 | -25.2 (0.1) | -30.4 |
| `door_flat_open` | | new | | 2 | -21.1 (0.1) | -24.2 |
| `door_flat_close` | | new | | 2 | -16.1 (0.1) | -18.6 |
| `door_steel_open` | | new | | 2 | -19.1 (0.1) | -21.1 |
| `door_steel_close` | | new | | 2 | -13.1 (0.0) | -14.0 |
| `switch` | 3 | -25.6 (8.9) | -31.7 | 4 | -26.0 (0.1) | -26.9 |
| `flat_tv_loop` | 1 | -16.5 (0.0) | -22.5 | 1 | -17.0 (0.0) | -23.0 |
| `flat_music_loop` | 1 | -14.1 (0.0) | -21.0 | 1 | -16.0 (0.0) | -22.9 |
| `flat_vacuum_loop` | 1 | -12.3 (0.0) | -20.3 | 1 | -16.0 (0.0) | -24.0 |
| `flat_wash_loop` | 1 | -14.6 (0.0) | -23.7 | 1 | -18.1 (0.0) | -27.2 |
| `flat_talk` | 4 | -14.5 (2.9) | -20.5 | 4 | -16.1 (0.1) | -22.1 |
| `flat_laugh` | 3 | -14.9 (2.5) | -20.9 | 3 | -16.2 (0.2) | -22.3 |
| `flat_argue` | 2 | -12.6 (5.1) | -17.1 | 2 | -14.1 (0.0) | -18.5 |
| `flat_baby` | 3 | -12.0 (6.7) | -17.2 | 3 | -15.0 (0.1) | -20.2 |
| `flat_dog` | 3 | -19.6 (3.3) | -24.1 | 3 | -14.2 (0.1) | -18.6 |
| `flat_kids` | 3 | -12.6 (1.7) | -18.7 | 3 | -16.2 (0.0) | -22.2 |
| `flat_dishes` | 4 | -19.8 (4.8) | -26.7 | 4 | -19.3 (0.1) | -26.2 |
| `flat_flush` | 1 | -18.7 (0.0) | -25.6 | 1 | -19.2 (0.0) | -26.1 |
| `flat_thump` | 3 | -21.1 (1.1) | -25.5 | 3 | -19.0 (0.1) | -23.5 |
| `flat_cough` | 2 | -17.4 (3.7) | -24.3 | 2 | -18.1 (0.0) | -25.0 |
| `flat_steps` | | new | | 3 | -20.1 (0.0) | -24.5 |
| `flat_tap` | | new | | 3 | -19.1 (0.0) | -25.1 |
| `flat_door` | | new | | 3 | -17.0 (0.1) | -21.5 |
| `flat_stairs` | | new | | 3 | -19.1 (0.2) | -24.3 |

## How it is made

The recipes are `tools/world_sounds/siege.py`, `bosses.py` and `flats.py`. The music is made from nothing: strings, horns, drums and iron. The voices and the doors are recordings with CC0 and CC BY from Freesound on a made body. The old sounds of a television and of a bent door had a licence without commercial use; the television has a new source.

## The limit of the app

The test of the assault failed on GitHub in some runs: 1 or 2 of 490000 samples were at the hard limit. 1 dB less volume was not enough: the compressor of the engine lets the first sample of a near shot pass with a third of what it has too much. Now a second fast compressor follows it. 16 own rifles at one time: the highest sample is 0.84, before it was 0.966 with 13 samples cut. The assault in three runs: 0.83 to 0.84, none cut.

## Checks

- All suites and the web build pass on GitHub. New tests: `web/test/audio.test.mjs` (the length of a file before it is decoded; only takes that play are decoded, and the oldest ones go over the limit).
- `tools/play_sounds.mjs --only '^(siege|boss|flat|door|switch)'` played each of these 50 titles in the web build and measured the output: none is silent, none reaches the limit (the highest peak is -0.9 dBFS), no fault in the page.

## Limits

- All of this is measured, not heard. A person must listen to it.
- The howl of the horde before a wave (`siege_howl`) is the old one.
- The app still keeps its short takes as samples; only the page has the limit.
