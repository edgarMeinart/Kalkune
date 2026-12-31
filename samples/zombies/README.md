# Infected · Kalkūnes iela 16

Open [index.html](index.html) from a checkout or an extracted copy of the gallery. The viewer runs offline. **Open AVIF** opens the selected animation in a new tab and keeps your place in the gallery. If a web server hosts the gallery, **Save AVIF** downloads the file. Select a portrait or use the arrow keys to change characters. **Four views** shows a still sheet. Click a view or press 1–4 to enlarge it. The same angle stays selected as you change characters. Click again or press Escape to return. Devices set to reduce motion start on the still sheet. **Motion** returns to the animation.

![All 28 appearances in the order listed below, from the worker to the swamp witch](portraits.webp)

Each 1080 × 1350 AVIF loops at 30 frames per second. The camera makes a full turn around the moving character, then cuts to an attack. Some studies add a leap, sprint or close-up. The files are silent. Each link below opens the animation or its still sheet separately.

The studies use the original skinned models and animation clips in a Blender scene. Some actions play in slow motion. In the [local siege](https://github.com/artworklv/Kalkune/blob/feat/zombie-specialists/docs/zombie-specialists.md) the engine supplies travel, lighting, sounds and effects. See the [gameplay comparisons](https://github.com/artworklv/Kalkune/blob/feat/zombie-specialists/changelog/2026-12-30-zombie-specialists.md) and [render instructions](https://github.com/edgarMeinart/kalkune-16/blob/feat/zombie-realism-specialists/zreport/gallery.md). The gallery loads no game code and makes no connection to a game server.

[Model and movement credits](https://github.com/edgarMeinart/kalkune-16/blob/feat/zombie-realism-specialists/web/public/LICENSE_zombies.txt) include the MakeHuman and MPFB system assets and the Quaternius motion libraries. The gallery uses the game’s [Fira font](../../game/hud/font/OFL.txt).

## Ordinary appearances

| Appearance | Action clips | Duration | Four views |
|---|---|---:|---|
| [The worker](avg_worker.avif) | Walk1 → Bite | 6.90 s | [Open sheet](plates/avg_worker.webp) |
| [The jacket](avg_jacket.avif) | Walk2 → AttackR | 6.90 s | [Open sheet](plates/avg_jacket.webp) |
| [The undershirt](avg_vest.avif) | Walk3 → AttackL | 6.90 s | [Open sheet](plates/avg_vest.webp) |
| [The mourner](avg_suit.avif) | Walk1 → AttackBoth | 6.90 s | [Open sheet](plates/avg_suit.webp) |
| [The amputee](avg_maimed.avif) | Walk2 → AttackR | 6.90 s | [Open sheet](plates/avg_maimed.webp) |
| [The crawler](avg_crawler.avif) | Crawl → CrawlAttack | 6.90 s | [Open sheet](plates/avg_crawler.webp) |
| [Bare ribs](thin_ribs.avif) | Run1 → AttackR | 6.90 s | [Open sheet](plates/thin_ribs.webp) |
| [Slack jaw](thin_jaw.avif) | Run2 → AttackL | 6.90 s | [Open sheet](plates/thin_jaw.webp) |
| [The lurker](thin_lurker.avif) | Run2 → Leap → AttackBoth | 8.37 s | [Open sheet](plates/thin_lurker.webp) |
| [The blouse](fem_blouse.avif) | Walk3 → AttackL | 6.90 s | [Open sheet](plates/fem_blouse.webp) |
| [The athlete](fem_sport.avif) | Run2 → AttackR | 6.90 s | [Open sheet](plates/fem_sport.webp) |
| [The screamer](fem_scream.avif) | Walk3 → Scream | 7.37 s | [Open sheet](plates/fem_scream.webp) |
| [Burst seams](fat_shirt.avif) | BellyWalk → AttackR | 6.90 s | [Open sheet](plates/fat_shirt.webp) |
| [The swollen](fat_bare.avif) | BellyWalk → AttackBoth | 6.90 s | [Open sheet](plates/fat_bare.webp) |

## Bosses

| Appearance | Action clips | Duration | Four views |
|---|---|---:|---|
| [The Brute](brute.avif) | BruteWalk → Roar → Slam | 9.87 s | [Open sheet](plates/brute.webp) |
| [The Siren](siren.avif) | SirenRun → Scream | 7.37 s | [Open sheet](plates/siren.webp) |
| [The Glutton](glutton.avif) | BellyWalk → Spit | 6.93 s | [Open sheet](plates/glutton.webp) |

## Local specialists

| Appearance | Action clips | Duration | Four views |
|---|---|---:|---|
| [The sprinter](sprinter.avif) | Run1 → Run2 → AttackR | 8.23 s | [Open sheet](plates/sprinter.webp) |
| [The jumper](jumper.avif) | Run2 → Leap → AttackBoth | 9.17 s | [Open sheet](plates/jumper.webp) |
| [Bog frog](frog.avif) | Run1 → Leap → Bite | 8.67 s | [Open sheet](plates/frog.webp) |
| [The spewer](vomit.avif) | BellyWalk → Spit | 6.93 s | [Open sheet](plates/vomit.webp) |
| [Fume carrier](gas.avif) | BellyWalk → Spit | 6.93 s | [Open sheet](plates/gas.webp) |
| [Sharkhead](sharkhead.avif) | Run1 → Run2 → Bite | 8.23 s | [Open sheet](plates/sharkhead.webp) |
| [Chainsaw head](chainsawhead.avif) | Walk2 → Bite | 6.90 s | [Open sheet](plates/chainsawhead.webp) |
| [Pinhead giant](pinhead.avif) | BruteWalk → Roar → Charge → Slam | 11.20 s | [Open sheet](plates/pinhead.webp) |
| [Succubus](succubus.avif) | Run2 → Bite | 6.90 s | [Open sheet](plates/succubus.webp) |
| [Incubus](incubus.avif) | Walk3 → Scream | 7.37 s | [Open sheet](plates/incubus.webp) |
| [Swamp witch](witch.avif) | Walk1 → Scream | 7.37 s | [Open sheet](plates/witch.webp) |

The [shot list](cameras.json) records the first frame of each shot, playback speed, contact frame where applicable, file sizes and SHA-256 digests. Frame numbers start at zero. The 64 shots contain 6,318 frames and the 28 animations occupy 99.95 MB.

In the client checkout, run `bun tools/zombie_gallery.mjs` to check the files, digests and shot boundaries. With the Chrome lease described in `AGENTS.md`, add `--browser` to check offline navigation, reduced motion and samples of every animated track in Chromium.
