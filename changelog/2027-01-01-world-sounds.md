# The guns have a body, and the place has a voice

2027-01-01. Pull request: [#318](https://github.com/edgarMeinart/Kalkune/pull/318)

## What changes for the player

- **Guns.** A shot is now a blow with a body, the bolt of your own gun, the answer of the place, and the case that falls on the floor. A room, a yard and a field answer differently. Each gun has 4 to 6 takes, and no take comes two times in sequence.
- **New guns.** АКМ, СКС, Mosin, ТОЗ-34, Сайга-12, ППШ-41, ДП-27, РГ-6 and the mounted 12.7 mm gun have their own shots and their own sounds of the hands: a bolt, single rounds, a clip, a drum, a pan, the break of a shotgun.
- **Blasts.** What a blast throws up comes down again: earth, stones or sheet metal, as the ground is. All takes of a blast are equally loud now.
- **Steps.** Gravel, sand, mud, wet leaves under the trees, tiles and carpets have their own steps. A player hears what he carries when he walks and runs, and a landing has the sound of the ground.
- **The dead.** A slow one near you breathes. Single groans come out of the dark from 45 to 190 m. The maimed have a voice of their own. The music has an accent when many of them reach you, and when your health falls to 25.
- **Vehicles.** The tractor, the VAZ-2106, the UAZ-452 and the GAZ-53 have engines, starters, doors and horns.
- **The place.** The trees are bare in October, so the wind whistles in them and their stems creak. Trains run on the real line, with the horn of a Soviet locomotive. A rooster calls in the morning, a woodpecker by day, and a loose sheet of a roof knocks in the wind. At night a house creaks and its pipes knock. A cellar drips. The rain sounds on the roof, on the pane, on leaves and in the gutter.
- **Interface.** The map and the inventory have a sound when they open and close.

## The fault that the measurement found

Nobody in the team can hear the game, so each of the 753 files was measured (ITU-R BS.1770, the loudest 0.4 s).

A recording of a shot is one needle of 1 ms and then almost nothing. At the same peak it is much quieter than all other sounds. The own AK had -27.3 LUFS in the game, and **the click of its bolt had -16.6 LUFS**: the bolt was 11 dB louder than the shot. The takes of `explosion` were 13 dB apart, and two of five `explosion_far` had almost all their energy below 40 Hz, where a small loudspeaker gives nothing.

| | Before | Now |
| --- | --- | --- |
| Own shot of the AK | -27.3 LUFS | -16.2 LUFS |
| Bolt of the AK in the hands | -16.6 LUFS | -25.9 LUFS |
| Own shot of the SVD | -26.1 LUFS | -13.6 LUFS |
| Spread of the takes of `explosion` | 13.0 dB | 0.6 dB |
| Spread of the takes of `shot_far` | 9.8 dB | 0.1 dB |

## How a sound is made

`tools/world_sounds.py` makes all files of this change. The recipes are in `tools/world_sounds/`.

- A shot keeps the grain of its recording, but its course of loudness is made new: the blow, 0.07 s, 0.16 s, the end. The pressure, the front of the shock and the gas come under it.
- An engine is a row of ignitions at an exact speed, with the order of its cylinders, and then it gets the spectrum of a recording of an engine of its kind. No free recording of these engines stands still at one speed.
- Each title has one loudness in LUFS for all its takes, and a limiter holds the peaks. The highest peak of a decoded file is -1.0 dBFS.

The sources are recordings with CC0 and CC BY from Freesound and The Free Firearm Sound Library (CC0). `data/sfx/LICENSE_world.txt` has the author of each file, and the page "Credits" of the menu shows them.

## Loudness before and after

"In the game" = the loudness of the file and its volume in `mix.json`: what the player hears at the full-volume distance. The number in brackets is the difference between the loudest and the quietest take. Crest = the peak above the mean level.

| Sound | Takes | LUFS (spread) | Crest dB | In the game | Takes | LUFS (spread) | Crest dB | In the game |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `pistol` | 5 | -26.0 (2.0) | 25 | -26.9 | 5 | -16.8 (0.1) | 16 | -17.7 |
| `ak` | 4 | -26.4 (1.7) | 24 | -27.3 | 6 | -15.3 (0.1) | 15 | -16.2 |
| `rifle` | 4 | -26.1 (1.2) | 23 | -26.1 | 5 | -13.6 (0.1) | 14 | -13.6 |
| `pistol_mid` | 4 | -26.5 (2.3) | 30 | -27.4 | 4 | -20.2 (0.0) | 18 | -21.1 |
| `ak_mid` | 5 | -26.0 (3.7) | 29 | -26.9 | 5 | -18.7 (0.1) | 19 | -19.6 |
| `rifle_mid` | 3 | -24.2 (0.9) | 27 | -24.2 | 4 | -16.9 (0.1) | 19 | -16.9 |
| `shot_far` | 6 | -18.2 (9.8) | 13 | -27.3 | 6 | -20.6 (0.1) | 20 | -27.5 |
| `ar` | 2 | -28.4 (0.4) | 25 | -29.3 | 5 | -15.3 (0.1) | 14 | -16.2 |
| `smg` | 3 | -27.6 (0.1) | 26 | -28.5 | 5 | -17.3 (0.2) | 16 | -18.2 |
| `tt` | 5 | -25.1 (0.8) | 25 | -26.0 | 5 | -15.8 (0.1) | 15 | -16.7 |
| `magnum` | 2 | -26.4 (0.4) | 26 | -26.4 | 4 | -14.3 (0.0) | 14 | -14.3 |
| `ar_mid` | 2 | -25.2 (0.1) | 28 | -26.1 | 3 | -18.7 (0.0) | 19 | -19.6 |
| `smg_mid` | 3 | -28.3 (0.6) | 32 | -29.2 | 3 | -20.7 (0.1) | 17 | -21.6 |
| `tt_mid` | 4 | -23.6 (2.4) | 27 | -24.5 | 4 | -19.7 (0.1) | 18 | -20.6 |
| `magnum_mid` | 2 | -21.6 (0.6) | 23 | -21.6 | 2 | -18.1 (0.0) | 18 | -18.1 |
| `supp_pistol` | 5 | -24.2 (2.0) | 18 | -31.1 | 5 | -24.2 (2.0) | 18 | -25.6 |
| `supp_rifle` | 2 | -24.7 (4.1) | 18 | -30.7 | 2 | -24.7 (4.1) | 18 | -25.6 |
| `explosion` | 5 | -14.5 (13.0) | 15 | -14.5 | 5 | -11.0 (0.6) | 12 | -11.0 |
| `explosion_far` | 5 | -17.5 (10.9) | 18 | -21.9 | 5 | -15.2 (0.2) | 17 | -19.6 |
| `nade_blast` | 3 | -11.1 (1.8) | 13 | -11.1 | 4 | -11.7 (0.1) | 15 | -11.7 |
| `nade_blast_far` | 3 | -16.7 (5.5) | 20 | -20.5 | 3 | -16.6 (0.1) | 17 | -20.3 |
| `dirt_rain` | 3 | -23.8 (3.4) | 26 | -29.8 | 4 | -22.2 (0.1) | 26 | -26.7 |
| `kpvt` | 3 | -16.5 (1.4) | 16 | -16.5 | 5 | -11.5 (0.1) | 12 | -11.5 |
| `kpvt_mid` | 2 | -13.8 (0.5) | 17 | -13.8 | 3 | -14.9 (0.1) | 18 | -14.9 |
| `kpvt_far` | 3 | -20.9 (6.3) | 23 | -21.8 | 3 | -18.1 (0.1) | 20 | -19.0 |
| `kpvt_cover` | 2 | -17.8 (1.6) | 17 | -22.2 | 2 | -17.8 (1.6) | 17 | -24.7 |
| `broom` | 4 | -18.6 (0.7) | 20 | -18.6 | 5 | -13.3 (0.1) | 14 | -13.3 |
| `broom_mid` | 3 | -13.0 (0.9) | 18 | -13.9 | 3 | -17.6 (0.0) | 18 | -18.5 |
| `pm_mag_out` | 2 | -20.9 (2.6) | 23 | -25.3 | 2 | -20.9 (2.6) | 23 | -27.8 |
| `pm_mag_in` | 2 | -14.4 (4.8) | 16 | -18.2 | 2 | -14.4 (4.8) | 16 | -26.1 |
| `pm_slide` | 2 | -16.6 (1.1) | 20 | -19.7 | 2 | -16.6 (1.1) | 20 | -27.1 |
| `ak_mag_in` | 2 | -19.8 (1.8) | 21 | -22.9 | 2 | -19.8 (1.8) | 21 | -26.7 |
| `ak_bolt` | 3 | -13.5 (1.6) | 18 | -16.6 | 3 | -13.5 (1.6) | 18 | -25.9 |
| `ar_mag_out` | 1 | -20.4 (0.0) | 21 | -24.8 | 1 | -20.4 (0.0) | 21 | -26.4 |
| `ar_mag_in` | 1 | -14.2 (0.0) | 18 | -17.3 | 1 | -14.2 (0.0) | 18 | -25.5 |
| `ar_bolt` | 1 | -11.0 (0.0) | 15 | -14.1 | 1 | -11.0 (0.0) | 15 | -25.9 |
| `shell` | 5 | -24.5 (9.5) | 24 | -36.5 | 5 | -24.5 (9.5) | 24 | -32.4 |
| `weapon_switch` | 1 | -17.3 (0.0) | 20 | -24.2 | 1 | -17.3 (0.0) | 20 | -26.9 |
| `ui_hit` | 1 | -31.5 (0.0) | 16 | -37.5 | 3 | -25.2 (0.2) | 14 | -32.1 |
| `ui_kill` | 1 | -15.3 (0.0) | 10 | -21.4 | 2 | -20.5 (0.0) | 14 | -23.6 |
| `ui_click` | 1 | -33.7 (0.0) | 20 | -41.7 | 3 | -27.3 (0.0) | 14 | -36.4 |
| `ppsh` | | new | | | 6 | -16.3 (0.1) | 15 | -17.2 |
| `akm` | | new | | | 6 | -14.3 (0.1) | 14 | -14.7 |
| `sks` | | new | | | 5 | -14.3 (0.1) | 14 | -14.8 |
| `mosin` | | new | | | 5 | -13.1 (0.1) | 14 | -13.1 |
| `dp27` | | new | | | 6 | -14.3 (0.1) | 14 | -14.7 |
| `toz34` | | new | | | 4 | -12.8 (0.1) | 14 | -12.8 |
| `saiga12` | | new | | | 5 | -13.5 (0.1) | 13 | -13.5 |
| `gl_shot` | | new | | | 4 | -16.2 (0.0) | 11 | -17.1 |
| `nsv` | | new | | | 6 | -12.1 (0.1) | 12 | -12.1 |
| `akm_mid` | | new | | | 5 | -17.7 (0.1) | 19 | -18.1 |
| `shotgun_mid` | | new | | | 4 | -17.2 (0.1) | 18 | -17.2 |
| `gl_mid` | | new | | | 2 | -21.1 (0.0) | 14 | -22.0 |
| `tail_room` | | new | | | 4 | -18.2 (0.2) | 17 | -24.2 |
| `tail_yard` | | new | | | 4 | -20.2 (0.1) | 17 | -24.6 |
| `tail_field` | | new | | | 4 | -22.1 (0.1) | 17 | -24.6 |
| `mech_rifle` | | new | | | 4 | -25.2 (0.0) | 13 | -30.4 |
| `mech_light` | | new | | | 3 | -26.2 (0.3) | 18 | -32.2 |
| `mech_heavy` | | new | | | 3 | -22.2 (0.1) | 16 | -26.7 |
| `mosin_bolt_open` | | new | | | 3 | -24.3 (0.2) | 16 | -26.8 |
| `mosin_bolt_close` | | new | | | 3 | -24.3 (0.1) | 18 | -26.8 |
| `round_in` | | new | | | 4 | -27.3 (0.2) | 24 | -29.3 |
| `clip_in` | | new | | | 2 | -25.2 (0.2) | 24 | -27.2 |
| `gun_break_open` | | new | | | 2 | -24.0 (0.1) | 11 | -26.5 |
| `gun_break_close` | | new | | | 2 | -21.0 (0.0) | 13 | -24.1 |
| `hull_out` | | new | | | 2 | -26.2 (0.0) | 18 | -28.1 |
| `hull_in` | | new | | | 3 | -27.2 (0.1) | 20 | -29.1 |
| `drum_out` | | new | | | 1 | -23.2 (0.0) | 18 | -26.3 |
| `drum_in` | | new | | | 2 | -22.2 (0.1) | 19 | -25.3 |
| `pan_out` | | new | | | 1 | -22.1 (0.0) | 17 | -25.8 |
| `pan_in` | | new | | | 1 | -21.2 (0.0) | 17 | -24.9 |
| `gl_turn` | | new | | | 2 | -26.3 (0.0) | 18 | -28.2 |
| `gl_round_in` | | new | | | 3 | -24.1 (0.0) | 20 | -26.6 |
| `shell_hull` | | new | | | 4 | -30.1 (0.1) | 25 | -36.2 |
| `hmg_grab` | | new | | | 1 | -25.1 (0.0) | 19 | -27.0 |
| `hmg_leave` | | new | | | 1 | -26.1 (0.0) | 17 | -28.1 |
| `hmg_case` | | new | | | 5 | -26.0 (0.2) | 20 | -32.1 |
| `hmg_hiss` | | new | | | 2 | -32.4 (0.1) | 18 | -34.3 |
| `hmg_turn_loop` | | new | | | 1 | -24.3 (0.0) | 17 | -28.7 |
| `gl_blast` | | new | | | 3 | -12.7 (0.1) | 15 | -12.7 |
| `life_gas_blast` | | new | | | 2 | -11.1 (0.0) | 17 | -11.1 |
| `rubble_rain` | | new | | | 4 | -20.2 (0.0) | 22 | -24.7 |
| `metal_rain` | | new | | | 3 | -21.3 (0.1) | 24 | -26.5 |
| `step_gravel` | | new | | | 7 | -25.2 (0.2) | 19 | -31.2 |
| `step_mud` | | new | | | 6 | -25.2 (0.3) | 22 | -32.2 |
| `step_tile` | | new | | | 7 | -26.1 (0.3) | 20 | -33.0 |
| `step_leaves` | | new | | | 7 | -25.2 (0.1) | 18 | -31.2 |
| `step_dirt` | | new | | | 6 | -26.1 (0.2) | 17 | -33.0 |
| `step_soft` | | new | | | 6 | -28.1 (0.1) | 16 | -35.0 |
| `gear_walk` | | new | | | 5 | -34.2 (0.2) | 19 | -41.2 |
| `gear_run` | | new | | | 6 | -30.2 (0.1) | 18 | -36.3 |
| `z_breath` | | new | | | 7 | -19.1 (0.1) | 14 | -22.2 |
| `z_far` | | new | | | 8 | -19.1 (0.1) | 18 | -21.0 |
| `z_maimed` | | new | | | 5 | -15.2 (0.3) | 14 | -19.6 |
| `tractor_idle` | | new | | | 1 | -15.2 (0.0) | 12 | -21.2 |
| `tractor_low` | | new | | | 1 | -15.2 (0.0) | 13 | -19.0 |
| `tractor_high` | | new | | | 1 | -14.7 (0.0) | 13 | -17.8 |
| `tractor_start` | | new | | | 1 | -15.7 (0.0) | 17 | -18.2 |
| `tractor_stop` | | new | | | 1 | -18.1 (0.0) | 17 | -21.9 |
| `tractor_door_open` | | new | | | 1 | -21.1 (0.0) | 19 | -24.9 |
| `tractor_door_close` | | new | | | 1 | -18.1 (0.0) | 18 | -21.8 |
| `tractor_horn` | | new | | | 1 | -11.9 (0.0) | 4 | -13.9 |
| `vaz_idle` | | new | | | 1 | -15.2 (0.0) | 12 | -21.2 |
| `vaz_low` | | new | | | 1 | -15.1 (0.0) | 13 | -18.9 |
| `vaz_high` | | new | | | 1 | -14.2 (0.0) | 12 | -17.3 |
| `vaz_start` | | new | | | 1 | -16.6 (0.0) | 17 | -19.1 |
| `vaz_door_open` | | new | | | 1 | -22.2 (0.0) | 20 | -25.9 |
| `vaz_door_close` | | new | | | 1 | -18.1 (0.0) | 13 | -21.8 |
| `vaz_horn` | | new | | | 1 | -12.0 (0.0) | 7 | -13.9 |
| `uaz_idle` | | new | | | 1 | -15.0 (0.0) | 11 | -21.0 |
| `uaz_low` | | new | | | 1 | -15.2 (0.0) | 12 | -18.9 |
| `uaz_high` | | new | | | 1 | -14.0 (0.0) | 9 | -17.1 |
| `uaz_start` | | new | | | 1 | -16.1 (0.0) | 15 | -18.6 |
| `uaz_door_open` | | new | | | 1 | -21.1 (0.0) | 19 | -24.8 |
| `uaz_door_close` | | new | | | 1 | -17.1 (0.0) | 17 | -20.8 |
| `uaz_horn` | | new | | | 1 | -11.9 (0.0) | 4 | -13.9 |
| `gaz_idle` | | new | | | 1 | -15.1 (0.0) | 11 | -21.2 |
| `gaz_low` | | new | | | 1 | -15.1 (0.0) | 13 | -18.8 |
| `gaz_high` | | new | | | 1 | -14.2 (0.0) | 11 | -17.3 |
| `gaz_start` | | new | | | 1 | -15.6 (0.0) | 14 | -18.1 |
| `gaz_stop` | | new | | | 1 | -18.0 (0.0) | 16 | -21.8 |
| `gaz_door_open` | | new | | | 1 | -21.4 (0.0) | 22 | -25.1 |
| `gaz_door_close` | | new | | | 1 | -16.6 (0.0) | 16 | -20.3 |
| `gaz_horn` | | new | | | 1 | -11.5 (0.0) | 6 | -13.4 |
| `truck_rattle_loop` | | new | | | 1 | -18.1 (0.0) | 17 | -24.1 |
| `gravel_roll_loop` | | new | | | 1 | -18.2 (0.0) | 18 | -24.3 |
| `wind_bare_loop` | | new | | | 1 | -17.3 (0.0) | 15 | -21.7 |
| `tree_creak` | | new | | | 6 | -19.1 (0.1) | 16 | -25.1 |
| `metal_knock` | | new | | | 3 | -22.0 (0.0) | 19 | -27.2 |
| `woodpecker` | | new | | | 2 | -19.2 (0.0) | 20 | -25.2 |
| `rooster_far` | | new | | | 2 | -19.1 (0.0) | 14 | -25.2 |
| `house_creak` | | new | | | 6 | -24.0 (0.1) | 16 | -29.2 |
| `house_pipe` | | new | | | 4 | -26.0 (0.0) | 17 | -32.0 |
| `room_tone_loop` | | new | | | 1 | -32.1 (0.0) | 13 | -38.2 |
| `stair_tone_loop` | | new | | | 1 | -29.1 (0.0) | 15 | -33.5 |
| `cellar_tone_loop` | | new | | | 1 | -28.0 (0.0) | 14 | -32.5 |
| `cellar_drop` | | new | | | 5 | -25.4 (0.6) | 20 | -31.5 |
| `rain_roof_loop` | | new | | | 1 | -18.2 (0.0) | 15 | -23.4 |
| `rain_pane_loop` | | new | | | 1 | -22.2 (0.0) | 25 | -26.7 |
| `rain_leaves_loop` | | new | | | 1 | -20.3 (0.0) | 20 | -30.7 |
| `gutter_loop` | | new | | | 1 | -20.2 (0.0) | 22 | -26.2 |
| `train_far` | | new | | | 2 | -17.1 (0.0) | 18 | -17.1 |
| `train_horn` | | new | | | 2 | -17.0 (0.0) | 11 | -17.9 |
| `life_crows_up` | | new | | | 3 | -16.2 (0.0) | 17 | -18.1 |
| `life_crow_wings` | | new | | | 1 | -21.2 (0.0) | 18 | -25.6 |
| `life_meow` | | new | | | 3 | -17.0 (0.2) | 12 | -21.4 |
| `life_bark` | | new | | | 4 | -14.1 (0.2) | 11 | -16.0 |
| `life_whine` | | new | | | 1 | -18.0 (0.0) | 12 | -22.4 |
| `life_swing_loop` | | new | | | 1 | -21.0 (0.0) | 21 | -27.9 |
| `life_well` | | new | | | 1 | -19.2 (0.0) | 18 | -23.6 |
| `life_radio_loop` | | new | | | 1 | -19.0 (0.0) | 13 | -25.0 |
| `life_radio_click` | | new | | | 1 | -29.0 (0.0) | 20 | -32.1 |
| `life_gas_hiss_loop` | | new | | | 1 | -24.5 (0.0) | 14 | -30.6 |
| `life_paper` | | new | | | 1 | -25.3 (0.0) | 24 | -28.4 |
| `life_cloth_flap` | | new | | | 3 | -21.2 (0.0) | 20 | -27.2 |
| `ui_move` | | new | | | 2 | -34.1 (0.1) | 16 | -40.1 |
| `ui_open` | | new | | | 1 | -26.1 (0.0) | 15 | -33.0 |
| `ui_close` | | new | | | 1 | -27.0 (0.0) | 16 | -34.0 |
| `music_accent` | | new | | | 3 | -15.5 (0.0) | 13 | -20.7 |
| `music_danger` | | new | | | 1 | -20.0 (0.0) | 15 | -24.4 |
| `music_done` | | new | | | 1 | -18.0 (0.0) | 13 | -24.0 |

## Checks

- `test_sound.gd`: `test_each_gun_has_its_layers` (the blow, the bolt, the answer of the place, the case; one tail for a burst; no unknown name in the tables). `test_interface.gd`: the steps on tiles, a carpet and leaves, and the load of the player.
- The suites interface (632), weapons (1278), zombies (5704) and details (739) pass. In the suite sound all comparisons with the page pass. Its limits of time failed on a computer with many other programs; GitHub decides.
- The output of 15 guns, the own gun and 100 of the dead at one time has no sample at the hard limit. For this the master volume is 0.7 in place of 0.8, and the near shots of others have 0.8 of their volume.
- `tools/play_sounds.mjs` in the real page (Chrome): all 414 sounds load. Each of the 148 new or changed titles plays alone in a silent place and is heard, no sample is at the limit, and the page tells no fault. In a walk, in the cellar and in a flat in the rain at night the game itself chose the steps on leaves, the load, the drops, the pipes, the rain on the roof and on the pane, the train and the answers of a room, a yard and a field.
- GitHub: all four parts of the check and the build pass.

## Listen

Recorded from the output of the page: АК-74М, АКМ, Mosin, ТОЗ-34, a burst of the ППШ-41, the 12.7 mm gun.

- Shots: [in a yard](audio/2027-01-01-world-sounds/shots-yard.mp3), [in a room](audio/2027-01-01-world-sounds/shots-room.mp3), [in a field](audio/2027-01-01-world-sounds/shots-field.mp3)
- Blasts at 18 m: [rocket, grenade, grenade of 40 mm, bottle of gas](audio/2027-01-01-world-sounds/blasts.mp3)
- Two own shots of the AK and its bolt, with their volumes in the game, without the echo: [before](audio/2027-01-01-world-sounds/ak-before.mp3), [now](audio/2027-01-01-world-sounds/ak-now.mp3)

No screenshots: the change is not visible.

## Limits

- All of this is measured, not heard. A person must listen to it.
- The sounds of the siege, the bosses and the flats are the old ones.
- The files of `data/sfx` are 7.2 MB. The browser decodes them into about 130 MB more memory.
