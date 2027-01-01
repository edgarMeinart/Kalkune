# The guns have a body, and the place has a voice

2027-01-01. Pull request: PRLINK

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
- Each title has one loudness in LUFS for all its takes, and a limiter holds the peaks. The highest peak of a decoded file is PEAK dBFS.

The sources are recordings with CC0 and CC BY from Freesound and The Free Firearm Sound Library (CC0). `data/sfx/LICENSE_world.txt` has the author of each file, and the page "Credits" of the menu shows them.

## Loudness before and after

"In the game" = the loudness of the file and its volume in `mix.json`: what the player hears at the full-volume distance. The number in brackets is the difference between the loudest and the quietest take. Crest = the peak above the mean level.

TABLE

## Checks

CHECKS

No screenshots: the change is not visible.

## Limits

- All of this is measured, not heard. A person must listen to it.
- The sounds of the siege, the bosses and the flats are the old ones.
- The files of `data/sfx` are SIZE MB. The browser decodes them into about 130 MB more memory.
