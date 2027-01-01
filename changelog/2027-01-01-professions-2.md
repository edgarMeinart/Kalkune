# The professions, part 2: clothes, ways, and the commander

Date: 2027-01-01. Issue: [#311](https://github.com/edgarMeinart/Kalkune/issues/311), part B.

## What changes for the player

- **Clothes.** A track walker wears an orange vest, an electrician a coil of cable and a belt with tools, a poacher a cloak of rags, a feldsher a grey coat. The others see it from far away.
- **Ways.** What everybody can do in the quiet mode, a profession does in another way:

| Profession | Everybody | He |
| --- | --- | --- |
| Track walker | A bottle that breaks once | A tin of nuts: it rattles again after 4 s |
| Electrician | A white torch | A red torch: the dead see it from half as far, and it lights 6 m |
| Poacher | A shovel that is heard at 3 m | A wrapped shovel: nobody hears the silent kill |
| Feldsher | A tag on a place | A bandage over a wounded fighter of a squad: all players see him for 20 s, also through walls |

- **The commander of the horde.** One bang of a signalman in a free sector tells him: few people are here. An attack is then more likely. A second bang within 10 s tells him: many people. He prefers another sector. The map shows what
  he believes. He takes a new belief at most each 5 min. If his attack finds nobody twice in 20 min, he says so on the radio and does not hear the detonators of that sector.

| Track walker | Electrician |
| --- | --- |
| ![](img/2027-01-01-professions-2/walker.webp) | ![](img/2027-01-01-professions-2/electrician.webp) |
| Poacher | Feldsher |
| ![](img/2027-01-01-professions-2/poacher.webp) | ![](img/2027-01-01-professions-2/feldsher.webp) |
| The tin of nuts | The record book |
| ![](img/2027-01-01-professions-2/tin.webp) | ![](img/2027-01-01-professions-2/book.webp) |

## Faults that are gone

- The charges of the tool lay over the hint for a new player. They stand beside the grenades now.
- The title of the electrician broke in the middle of the word, and the stamp lay over the text of the book.
- A detonator in high grass was not in view. A small picture shows what stands within 12 m.

## How it works

The server has the rules (README of `kalkune-16-server`, "The professions"); new events are `belief` and `rattle`. With an older server the clothes show, and the rest stays as it was. See "The professions" in `docs/modules.md`.
