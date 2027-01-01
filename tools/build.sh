#!/usr/bin/env bash
# The web build: build/web. Needs `tools/models.mjs pull`. `--debug` as the first word: the engine tells the faults of the scripts
# (SCRIPT ERROR in the console), for a look at a change; the release build is silent about them.
set -euo pipefail
cd "$(dirname "$0")/.."
how=release
if [[ "${1:-}" == --debug ]]; then how=debug; shift; fi
rm -rf build/web && mkdir -p build/web
(cd web && bun install --frozen-lockfile && bun run build)
godot --headless --path game --import
godot --headless --path game --export-$how Web ../build/web/index.html
perl -pi -e "s/__VERSION__/$(git rev-parse --short HEAD)/" build/web/loader.js      # for the reports of the page (web/src/faults.js)
test -s build/web/index.pck
tools/engine.mjs build/web/index.js
mkdir build/web/models
tar -C models --exclude=data.tar.gz -cf - . | tar -C build/web/models -xf -
cp data/ui/guide.webp data/ui/evening.webp data/ui/wars.webp build/web/models/ui/
cp data/ui/front.webp data/ui/front.woff2 data/ui/share.png build/web/
tools/credits.mjs models data/sfx build/web/models/ui/credits.json
tools/textures.mjs build/web/models
tools/later.mjs build/web/models      # what the first picture does not wait for
cp data/sfx/*.ogg build/web/models/sfx/      # those that a script of ours makes
tools/sounds.mjs build/web/models/sfx
# The texts of the shaders for a short first visit, from this same build and never from another one: the directory is new. The build
# of the live page fails without them. On a computer of a developer it needs a browser, so only with `--programs <profile>`.
if [[ "${1:-}" == --programs ]]; then
	tools/programs.mjs ${2:+--profile "$2"}
elif [[ -n "${GITHUB_ACTIONS:-}" ]]; then      # (CI is also set in some shells of agents, who need a lease for a browser)
	tools/programs.mjs || { echo "build.sh: programs.bin was not made, so the first visit would be 10 s longer: the build stops" >&2; exit 1; }
else
	echo "build.sh: without programs.bin (tools/build.sh --programs <profile>): the first visit is longer, all else is the same"
fi
tools/hashes.mjs build/web      # the last step: a visit after a release loads only what changed
