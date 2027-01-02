# MoonBit project commands

target := "js"

# Where Homebrew keeps GLFW, for native builds. Other systems find it themselves.
glfw_env := if os() == "macos" { 'CPATH="$(brew --prefix glfw)/include:${CPATH:-}" LIBRARY_PATH="$(brew --prefix)/lib:${LIBRARY_PATH:-}"' } else { "" }

default: check test

# Browse the module catalog or search by task, package or example.
[positional-arguments]
modules *words:
    @node scripts/module-catalog.ts "$@"

modules-test:
    node --test scripts/module-catalog.test.ts

session-e2e:
    pnpm exec playwright test -c e2e/runtime-session/playwright.config.ts

# MoonBit CLI policy, with a small Node process/filesystem host.
[positional-arguments]
[no-cd]
kagura *args:
    @node "{{justfile_directory()}}/cmd/kagura/main.ts" "$@"

cli-build:
    node cmd/kagura/build.ts

cli-check:
    moon check cmd/kagura/commands cmd/diagnostics cmd/inspect3d cmd/playtest --target js --deny-warn
    moon check cmd/kagura cmd/kagura/commands cmd/diagnostics cmd/inspect3d --target native --deny-warn
    node cmd/kagura/build.ts --check
    just typecheck

# The hand-written TypeScript that tsconfig.json includes.
typecheck:
    pnpm exec tsc -p .

cli-test: cli-build
    moon test cmd/kagura/commands cmd/diagnostics cmd/inspect3d cmd/playtest core/playtest --target js
    node --test scripts/kagura-cli.test.ts scripts/kagura-scaffold.test.ts scripts/kagura-scene3d.test.ts scripts/kagura-play.test.ts scripts/kagura-diagnostics.test.ts scripts/profile-web.test.ts scripts/web-demo-package.test.ts

cli-install: cli-build
    moon install ./cmd/kagura

[positional-arguments]
cli-e2e *args:
    pnpm exec playwright test -c cmd/kagura/playwright.config.ts "$@"

# ESM distribution is generated solely from platform_web/web_core.
web-runtime-build:
    node scripts/build-web-runtime.ts

# Exact reproducibility with the current MoonBit toolchain.
web-runtime-check:
    node scripts/build-web-runtime.ts --check

web-runtime-test: web-runtime-build
    moon test platform_web/input platform_web/render platform_web/playback platform_web/diagnostics platform_web/ui_sync platform_web/fetch game/inventory game/inventory_web core/anim3d/playback core/statistics --target js
    node --test platform_web/host/kagura-runtime.test.mjs platform_web/host/kagura-controls.test.mjs platform_web/host/kagura-gamepad.test.mjs platform_web/host/kagura-ui-sync.test.mjs platform_web/host/kagura-profile.test.mjs platform_web/host/kagura-gfx.test.mjs scripts/web-runtime-assets.test.ts

# EMBER ASCENT: scene components, drag-and-drop cards and a 30-floor deckbuilding run.
card-game-dev:
    PORT=5196 node scripts/dev-server.ts card_game

# UI-owned drag events, modal focus and keyboard/controller navigation.
ui-dnd-test:
    moon -C engine/ui check . --target js --deny-warn
    moon -C engine/ui test . --target js
    moon -C engine/ui check . --target native --deny-warn
    moon -C engine/ui test . --target native

card-game-test: ui-dnd-test
    moon -C engine check scene --target js --deny-warn
    moon -C engine test scene --target js
    moon -C engine check scene --target native --deny-warn
    moon -C engine test scene --target native
    moon -C engine test scene --target js --release --filter '*release*'
    moon -C engine test scene --target native --release --filter '*release*'
    moon -C examples/games/card_game check --target js --deny-warn
    moon -C examples/games/card_game test lib --target js
    moon -C examples/games/card_game test lib --target native
    moon -C examples/games/card_game check --target native --deny-warn
    moon -C examples/games/card_game build --target js --release
    node --test examples/games/card_game/agent/agent.test.mjs examples/games/card_game/agent/cli.test.mjs
    moon -C engine test raster --target js
    moon -C engine test raster --target native
    node --test scripts/web-demo-pages.test.ts scripts/web-demo-package.test.ts platform_web/host/kagura-presentation.test.mjs

card-game-e2e:
    pnpm exec playwright test -c examples/games/card_game/playwright.config.mjs

# Semantic state + legal choices: Jev plays without a browser or renderer.
card-game-agent *args:
    node scripts/card-game-agent.ts {{args}}

card-game-agent-test:
    moon -C examples/games/card_game check --target js --deny-warn
    moon -C examples/games/card_game check --target native --deny-warn
    moon -C examples/games/card_game test lib --target js --filter '*agent*'
    moon -C examples/games/card_game test lib --target native --filter '*agent*'
    moon -C examples/games/card_game build agent_host --target js --release
    node --test examples/games/card_game/agent/agent.test.mjs examples/games/card_game/agent/cli.test.mjs

# Inspect captures before accepting an intended UI change.
card-game-vrt:
    node scripts/ui-matrix.ts card_game

card-game-vrt-update:
    node scripts/ui-matrix.ts card_game --update

# Shared platform lifecycle, adapter conformance, and distribution boundaries.
platform-test:
    moon test platform platform_web --target {{target}}
    node --test scripts/platform-layout.test.ts scripts/moon-boundary-utils.test.ts scripts/moon-release-utils.test.ts

# FATHOM: turn-based six-hero dungeon expedition.
dungeon-rpg-dev port="5198": dungeon-rpg-master-build
    node scripts/prepare-moon-deps.ts examples/games/dungeon_rpg
    node cmd/kagura/main.ts dev dungeon_rpg --port {{port}}

dungeon-rpg-test: dungeon-rpg-master-build
    node --test examples/games/dungeon_rpg/tests/presentation.test.mjs
    node scripts/prepare-moon-deps.ts examples/games/dungeon_rpg
    moon -C examples/games/dungeon_rpg test -p mizchi/dungeon_rpg -p mizchi/dungeon_rpg/sim --target js
    moon -C examples/games/dungeon_rpg test sim --target native

dungeon-rpg-e2e: dungeon-rpg-master-build
    node scripts/prepare-moon-deps.ts examples/games/dungeon_rpg
    moon -C examples/games/dungeon_rpg build agent_host --target js --release
    pnpm exec playwright test -c examples/games/dungeon_rpg/playwright.config.mjs

# Jev consumes observed state + legal actions; --watch displays the same run.
dungeon-rpg-agent *args:
    node scripts/dungeon-rpg-agent.ts {{args}}

dungeon-rpg-agent-test: dungeon-rpg-master-build
    node scripts/prepare-moon-deps.ts examples/games/dungeon_rpg
    moon -C examples/games/dungeon_rpg check --target js --deny-warn
    moon -C examples/games/dungeon_rpg check --target native --deny-warn
    moon -C examples/games/dungeon_rpg test sim --target js
    moon -C examples/games/dungeon_rpg test sim --target native
    moon -C examples/games/dungeon_rpg build agent_host --target js --release
    node --test examples/games/dungeon_rpg/agent/agent.test.mjs examples/games/dungeon_rpg/agent/cli.test.mjs

# Canonical JSON also supplies the native game's compiled defaults.
dungeon-rpg-master-build:
    node examples/games/dungeon_rpg/scripts/generate-master-data.mjs

master-data-test: dungeon-rpg-agent-test
    node examples/games/dungeon_rpg/scripts/generate-master-data.mjs --check
    node --test game/master-data/contract.test.mjs editor/studio/tests/project.test.mjs examples/games/dungeon_rpg/tests/master-data.test.mjs
    pnpm -C editor/studio exec tsc -p tsconfig.contracts.json

master-data-e2e: dungeon-rpg-master-build
    node scripts/prepare-moon-deps.ts editor/studio examples/games/dungeon_rpg
    moon -C editor/studio build --target js --release
    node editor/studio/scripts/build-plugins.mjs
    node editor/studio/scripts/build-examples.mjs dungeon_rpg
    cd editor/studio && pnpm exec playwright test e2e/master-data.spec.mjs e2e/master-data-generic.spec.mjs

# Start Studio's dev server before running the component gates.
master-data-ui url="http://127.0.0.1:5190/e2e/fixtures/master-data.html?game=fathom":
    #!/usr/bin/env bash
    set -euo pipefail
    export NODE_OPTIONS="--import $(pwd)/scripts/master-data-browser.ts"
    pnpm exec vlmkit check integrity '{{url}}'
    pnpm exec vlmkit check copy '{{url}}' --manifest editor/studio/e2e/fixtures/master-data-copy.txt
    pnpm exec vlmkit scan scroll '{{url}}'
    pnpm exec vlmkit scan handlers '{{url}}'
    pnpm exec vlmkit check interactions '{{url}}'
    pnpm exec vlmkit check breakpoints '{{url}}' --sweep
    pnpm exec vlmkit check responsive '{{url}}'

# Rebuild the pixel art study from the included originals, then check it offline.
pixel-art-test:
    node docs/research/pixel-art/render.mjs
    node docs/research/pixel-art/compass.mjs
    node docs/research/pixel-art/verify.mjs output/pixel-art/views
    pnpm exec vlmkit check integrity docs/research/pixel-art/index.html
    pnpm exec vlmkit check copy docs/research/pixel-art/index.html --manifest docs/research/pixel-art/copy.txt
    pnpm exec vlmkit scan scroll docs/research/pixel-art/index.html
    pnpm exec vlmkit scan handlers docs/research/pixel-art/index.html
    pnpm exec vlmkit check interactions docs/research/pixel-art/index.html

# Shared player-experience experiments; normal game defaults stay unchanged.
[positional-arguments]
experience-run *args:
    node scripts/experience.ts "$@"

[positional-arguments]
experience-report trace *args:
    node scripts/experience.ts --trace "$@"

experience-test: dungeon-rpg-agent-test
    node --test game/experience/*.test.mjs scripts/experience/*.test.ts
    pnpm -C editor/studio exec tsc -p tsconfig.contracts.json

experience-e2e:
    moon -C editor/studio build --target js --release
    node editor/studio/scripts/build-plugins.mjs
    cd editor/studio && pnpm exec playwright test e2e/experience.spec.mjs

experience-ui url="http://127.0.0.1:5190/e2e/fixtures/experience.html":
    #!/usr/bin/env bash
    set -euo pipefail
    export NODE_OPTIONS="--import $(pwd)/scripts/experience-browser.ts"
    pnpm exec vlmkit check integrity '{{url}}'
    pnpm exec vlmkit check copy '{{url}}' --manifest editor/studio/e2e/fixtures/experience-copy.txt
    pnpm exec vlmkit scan scroll '{{url}}'
    pnpm exec vlmkit scan handlers '{{url}}'
    pnpm exec vlmkit check interactions '{{url}}'
    pnpm exec vlmkit check breakpoints '{{url}}' --sweep
    pnpm exec vlmkit check responsive '{{url}}'

balance-tune game="dungeon_rpg" *args:
    node scripts/balance-tune.ts --game {{game}} {{args}}

balance-tune-test: dungeon-rpg-master-build
    node scripts/prepare-moon-deps.ts game/balance examples/games/dungeon_rpg examples/games/card_game
    moon -C game/balance test src --target js
    moon -C game/balance test src --target native
    moon -C game/balance build host --target js --release --deny-warn
    moon -C examples/games/dungeon_rpg test sim --target js
    moon -C examples/games/dungeon_rpg test sim --target native
    moon -C examples/games/dungeon_rpg build agent_host --target js --release --deny-warn
    moon -C examples/games/card_game test lib --target js --filter '*tuned combat*'
    moon -C examples/games/card_game test lib --target native --filter '*tuned combat*'
    moon -C examples/games/card_game build agent_host --target js --release --deny-warn
    node --test scripts/balance/*.test.ts examples/games/dungeon_rpg/agent/agent.test.mjs examples/games/dungeon_rpg/agent/cli.test.mjs examples/games/card_game/agent/agent.test.mjs examples/games/card_game/agent/cli.test.mjs

# FATHOM UI gates (start dungeon-rpg-dev first).
dungeon-rpg-ui url="http://localhost:5198":
    #!/usr/bin/env bash
    set -euo pipefail
    export NODE_OPTIONS="--import $(pwd)/examples/games/dungeon_rpg/tests/vlmkit-browser.mjs"
    pnpm exec vlmkit check integrity {{url}}
    pnpm exec vlmkit check copy {{url}} --manifest examples/games/dungeon_rpg/e2e/copy.txt
    pnpm exec vlmkit scan scroll {{url}}
    pnpm exec vlmkit scan handlers {{url}}
    pnpm exec vlmkit check interactions {{url}}
    pnpm exec vlmkit check breakpoints {{url}} --sweep
    pnpm exec vlmkit check responsive {{url}}
    pnpm exec vlmkit check animation {{url}}

# AFTERSHIFT: belt-scrolling action with lane evasion and guard breaking.
belt-action-dev port="5195":
    node scripts/prepare-moon-deps.ts examples/games/belt_action
    node cmd/kagura/main.ts dev belt_action --port {{port}}

belt-action-test:
    node scripts/prepare-moon-deps.ts examples/games/belt_action
    moon -C examples/games/belt_action test -p mizchi/belt_action -p mizchi/belt_action/sim --target js
    moon -C examples/games/belt_action test sim --target native

belt-action-e2e:
    node scripts/prepare-moon-deps.ts examples/games/belt_action
    pnpm exec playwright test -c examples/games/belt_action/playwright.config.mjs

# VESPER: third-person melee, lock-on camera and boss encounters.
vesper-test:
    moon -C examples/games/vesper check . sim flow --target js --deny-warn
    moon -C examples/games/vesper test . sim flow --target js
    moon -C examples/games/vesper test sim flow --target native
    node scripts/scene-flow-examples.ts vesper --check

vesper-e2e:
    pnpm exec playwright test -c examples/games/vesper/playwright.config.mjs

# EMBERWING: dragon rail shooter with instanced kawaiko flocks.
emberwing-dev:
    node cmd/kagura/main.ts dev emberwing --port 5194

emberwing-test:
    moon -C examples/games/emberwing test sim --target js
    moon -C examples/games/emberwing test sim --target native

emberwing-e2e:
    pnpm exec playwright test -c examples/games/emberwing/playwright.config.mjs

emberwing-bench:
    node examples/games/emberwing/scripts/benchmark.mjs

# CPU comparison of the former game loop and reusable 256-instance batches.
draw3d-batch-bench:
    moon -C engine bench draw3d/instance_batch_bench.mbt --target js

emberwing-model:
    moon -C editor/studio build modeling/bridge --target js --release
    node examples/games/emberwing/scripts/export-kawaiko.mjs

# ASHEN REALMS: a low-poly action RPG with configurable builds.
hunter-dev:
    node scripts/dev-server.ts hacknslash_3d

# Rebuild the original sound bank and a WAV audition reel (requires ffmpeg).
hunter-audio:
    node examples/games/hacknslash_3d/scripts/design-audio.mjs

# Node-only HY Motion queue client. plan is offline; submit --execute generates.
[positional-arguments]
motion-generate *args:
    node --env-file-if-exists=.env scripts/motion/generation/cli.ts "$@"

# Rebuild game clips from checked-in skeleton/rotation sources, with no API call.
hunter-motions-build:
    node examples/games/hacknslash_3d/scripts/build-motions.mjs
    moonfmt -w examples/games/hacknslash_3d/app/enemy_motion_generated.mbt
    moonfmt -w examples/games/hacknslash_3d/app/hunter_motion_generated.mbt
    node examples/games/hacknslash_3d/scripts/export-motion-assets.mjs

# Player motor and the shared physics yard regression tests.
arena-physics-test:
    moon -C core test physics3d --target {{target}}
    moon -C game test character3d --target {{target}}
    moon -C examples/games/arena3d test . --target {{target}}

# Reusable game components can be verified without building a particular game.
action-components-test:
    moon test game/action_timing game/hitstop core/anim3d/spring engine/fx3d --target js
    moon test game/action_timing game/hitstop core/anim3d/spring engine/fx3d --target native

game-components-test: web-runtime-build action-components-test
    moon test game/loadout game/tutorial --target js
    moon test platform_web/input platform_web/render platform_web/playback platform_web/diagnostics platform_web/ui_sync platform_web/fetch game/inventory game/inventory_web core/anim3d/playback core/statistics --target js
    moon test -p mizchi/web_runtime_hooks --target js
    moon test -p mizchi/kagura_ui --target js
    moon -C core/geom test camera3d --target js
    moon test game/gameplay2d core/terrain3d benchmarks/landscape --target js
    moon -C engine/audio test . --target js
    moon test core/procedural3d engine/draw3d engine/scene3d engine/shadow3d engine/render_pipeline3d --target js
    node --test platform_web/host/kagura-ui-sync.test.mjs platform_web/host/kagura-runtime.test.mjs
    node --test scripts/bench-gate-utils.test.ts scripts/bench-paired-utils.test.ts
    node --test scripts/motion/generation/generation.test.ts scripts/motion/retarget.test.ts
    node --test platform_web/host/kagura-controls.test.mjs platform_web/host/kagura-gamepad.test.mjs platform_web/host/kagura-audio.test.mjs platform_web/host/kagura-presentation.test.mjs platform_web/host/kagura-gfx.test.mjs platform_web/host/kagura-profile.test.mjs scripts/profile-web.test.ts scripts/hacknslash_3d_gpu_perf_utils.test.ts scripts/web-runtime-assets.test.ts scripts/web-demo-pages.test.ts

hunter-test: game-components-test
    moon -C examples/games/hacknslash_3d check --target js --deny-warn
    moon -C examples/games/hacknslash_3d test game app --target js
    node --test examples/games/hacknslash_3d/web/*.test.mjs examples/games/hacknslash_3d/scripts/motions.test.mjs

hunter-e2e:
    pnpm exec playwright test --config examples/games/hacknslash_3d/playwright.config.mjs

# Compare per-frame CPU costs, then capture a separate Chrome CPU call graph.
[positional-arguments]
hunter-cpu-profile *args:
    node scripts/hacknslash_3d_cpu_perf.ts "$@"

# Compare terrain, highlands, live boundary preloading, the horizon and caves.
[positional-arguments]
hunter-map-profile *args:
    node scripts/hacknslash_3d_map_perf.ts "$@"

# Any Kagura game URL; no game-specific input or query parameters are assumed.
[positional-arguments]
profile-web *args:
    node cmd/kagura/main.ts profile "$@"

# Engine-owned browser capture: only the game surface, without page chrome.
[positional-arguments]
capture-web *args:
    node cmd/kagura/main.ts capture "$@"

hunter-capture:
    node scripts/capture-web.ts --url 'http://localhost:8080/?snapshot=playing&frames=0&mute=1' --output output/ashen-hunt.png

# IRON YARD: modeling-playground mech TPS on Kagura's renderer and MoonBit simulation.
iron-yard-dev:
    node examples/games/iron_yard/scripts/dev.mjs

iron-yard-build:
    node scripts/prepare-moon-deps.ts examples/games/iron_yard
    node engine/draw3d/scripts/embed-wgsl.mjs
    node examples/games/iron_yard/scripts/convert-assets.mjs
    moon -C examples/games/iron_yard build --target js --release
    pnpm exec vite build --config examples/games/iron_yard/vite.config.mjs

iron-yard-test:
    node scripts/prepare-moon-deps.ts examples/games/iron_yard
    node engine/draw3d/scripts/embed-wgsl.mjs
    moon -C examples/games/iron_yard check --target js --deny-warn
    moon -C examples/games/iron_yard test sim app --target js
    node examples/games/iron_yard/scripts/convert-assets.mjs
    moon -C examples/games/iron_yard build --target js --release
    node --test examples/games/iron_yard/tests/*.test.mjs

iron-yard-e2e: iron-yard-build
    pnpm exec playwright test --config examples/games/iron_yard/playwright.config.mjs

# Apple Silicon + installed Chrome: exercise the actual Metal backend at Retina resolution.
iron-yard-e2e-metal: iron-yard-build
    IRON_YARD_GPU=metal pnpm exec playwright test --config examples/games/iron_yard/playwright.config.mjs

iron-yard-ci: iron-yard-test iron-yard-e2e

# Build the game-owned editor module referenced by iron-yard.kgrprj.
iron-yard-editor-build: iron-yard-build
    cd editor/studio && pnpm exec vite build --config ../../examples/games/iron_yard/editor/ui/vite.config.mjs

# Build/validate tiny scalar and SIMD Wasm kernels, then compare in Chrome.
iron-yard-simd:
    node examples/games/iron_yard/experiments/simd/bench.mjs

# Encode Iron Yard's converted batches with meshoptimizer; report size, decode time, error.
iron-yard-meshopt:
    node examples/games/iron_yard/experiments/meshopt/bench.mjs

# Price Wasm SIMD and relaxed SIMD against the scalar 3D contact solve.
# Needs `wabt` from npm (not a repo dependency): npm install --no-save wabt
physics-simd:
    node core/experiments/simd/bench.mjs

# Profile running game URLs in an isolated native Chrome/Metal instance.
# Example: just iron-yard-profile kagura=http://127.0.0.1:5192/ three=http://127.0.0.1:5194/game.html
[positional-arguments]
iron-yard-profile *args:
    node examples/games/iron_yard/scripts/profile.mjs "$@"

iron-yard-gfx-test:
    node --test platform_web/host/kagura-gfx.test.mjs
    moon -C platform_web/runtime_hooks test --target js
    moon -C engine test draw3d shadow3d postfx --target js
    moon -C engine/audio test . --target js

# Luna-based integrated authoring workspace (independent MoonBit module).
studio-install:
    pnpm install --frozen-lockfile
    node scripts/prepare-moon-deps.ts editor/studio
    cd editor/studio && moon check --target js
    cd editor/studio && pnpm install --frozen-lockfile

studio-dev:
    cd editor/studio && pnpm dev

# Package other examples for Studio; optional names rebuild only those projects.
[positional-arguments]
studio-examples-build *names:
    @node editor/studio/scripts/build-examples.mjs "$@"

studio-check:
    node scripts/prepare-moon-deps.ts editor/studio
    cd editor/studio && pnpm exec tsc -p tsconfig.contracts.json
    cd editor/studio && moon check --target js --deny-warn
    cd editor/studio && moon test --target js

# Mesh authoring: MoonBit transactions, geometry export and Blender-style input.
studio-modeling-test:
    moon -C editor/studio build modeling/bridge --target js --release
    moon -C editor/studio test modeling/core --target js
    moon -C editor/studio test modeling/core --target native
    cd editor/studio && node --test tests/modeling.test.mjs tests/modeling-startup.test.mjs tests/modeling-expressions.test.mjs

studio-modeling-e2e:
    moon -C editor/studio build --target js --release
    cd editor/studio && pnpm exec playwright test e2e/modeling.spec.mjs

studio-plugin-test:
    cd editor/studio && moon build --target js --release
    cd editor/studio && node scripts/build-plugins.mjs
    cd editor/studio && node --test tests/plugins.test.mjs tests/plugin-adapters.test.mjs tests/plugin-publication.test.mjs

# Portable models and clips for the generic Studio motion viewer.
hunter-motion-assets:
    node examples/games/hacknslash_3d/scripts/export-motion-assets.mjs

studio-motion-test: hunter-motion-assets
    node --test editor/studio/tests/motions.test.mjs editor/studio/tests/motion-scene.test.mjs
    cd editor/studio && pnpm exec tsc -p tsconfig.contracts.json

studio-model-test:
    moon -C editor/model-viewer test . --target js
    node --test editor/studio/tests/model-assets.test.mjs

studio-model-build:
    node editor/studio/scripts/build-model-viewer.mjs

studio-build:
    cd editor/studio && pnpm build

studio-e2e:
    cd editor/studio && moon build --target js --release
    cd editor/studio && node scripts/build-plugins.mjs
    cd editor/studio && node scripts/build-games.mjs
    cd editor/studio && pnpm exec playwright test

[positional-arguments]
studio-headless *args:
    @cd editor/studio && moon build --target js --release headless 1>&2
    @node editor/studio/headless/cli.mjs "$@"

studio-headless-test:
    cd editor/studio && moon build --target js --release
    moon -C examples/games/iron_yard build headless --target js --release
    moon -C examples/games/hacknslash_3d build scene_api --target js --release
    moon -C examples/games/arena3d build scenes --target js --release
    moon -C examples/games/flappy_bird build scenes --target js --release
    cd editor/studio && node scripts/build-plugins.mjs
    cd editor/studio && node --test tests/*.test.mjs

# Local-only Worker + R2. See editor/studio/worker/.dev.vars.example.
studio-worker-dev: studio-build
    cd editor/studio && WRANGLER_SEND_METRICS=false pnpm exec wrangler dev --local --config worker/wrangler.jsonc --port 8787

studio-worker-check: studio-build
    cd editor/studio && WRANGLER_SEND_METRICS=false pnpm exec wrangler deploy --dry-run --config worker/wrangler.jsonc --outdir .wrangler/dry-run

studio-storage-test:
    cd editor/studio && moon build --target js --release headless
    cd editor/studio && node --test tests/storage.test.mjs tests/worker-storage.test.mjs

studio-ci: studio-check studio-build
    cd editor/studio && node --test tests/*.test.mjs
    cd editor/studio && STUDIO_PREVIEW=1 pnpm exec playwright test
    cd editor/studio && WRANGLER_SEND_METRICS=false pnpm exec wrangler deploy --dry-run --config worker/wrangler.jsonc --outdir .wrangler/dry-run

# The root workspace, then every example and standalone module.
fmt:
    moon fmt
    node scripts/format-projects.ts

# CI runs this for the modules outside the root workspace (the `format` job).
fmt-check:
    moon fmt --check
    node scripts/format-projects.ts --check

check: check-workspace check-examples check-extra-modules

# Resolve registry dependencies and migrate legacy downloaded manifests.
[positional-arguments]
moon-deps *directories:
    node scripts/prepare-moon-deps.ts "$@"

# The workspace itself, without the example projects.
check-workspace:
    node scripts/check-moon-modules.ts workspace {{target}}

# Every example/editor-example project that supports {{target}}.
#
# `shard` is "index/total", 1-based; the default runs all of them. CI passes a
# real shard so the projects divide across runners -- which project belongs to
# which shard is decided by scripts/example-projects.ts, not here, so every
# runner derives the same split.
check-examples shard="1/1":
    node scripts/check-moon-modules.ts examples {{target}} {{shard}}


# Independent editor modules, the Wasm guest and vendored native bindings.
check-extra-modules:
    node scripts/check-moon-modules.ts standalone

# Requires the sibling mizchi/crater checkout; preserve its source interfaces.
check-external-examples:
    node scripts/check-moon-modules.ts external

modeling3d-check:
    for dir in editor/modeling3d/examples/*/; do { [ -f "$dir/moon.mod.json" ] || [ -f "$dir/moon.mod" ]; } && (cd "$dir" && moon check --deny-warn --target {{target}}); done

effect-studio-check:
    for dir in editor/effect-studio/examples/*/; do { [ -f "$dir/moon.mod.json" ] || [ -f "$dir/moon.mod" ]; } && (cd "$dir" && moon check --deny-warn --target {{target}}); done

test: test-workspace test-examples

# The workspace itself plus the JS-side unit tests, without the example projects.
test-workspace: moon-deps
    if [ "{{target}}" = "js" ]; then just web-runtime-build; fi
    if [ "{{target}}" = "native" ]; then CPATH="$(brew --prefix glfw)/include:${CPATH:-}" LIBRARY_PATH="$(brew --prefix)/lib:${LIBRARY_PATH:-}" moon test --target native || { echo "::error title=moon test failed::root moon test --target native"; exit 1; }; else moon test --target {{target}} || { echo "::error title=moon test failed::root moon test --target {{target}}"; exit 1; }; fi
    if [ "{{target}}" = "js" ] && ls platform_web/host/*.test.mjs >/dev/null 2>&1; then node --test platform_web/host/*.test.mjs || { echo "::error title=node test failed::platform_web/host/*.test.mjs"; exit 1; }; fi

# Every example/editor-example project whose tests can link on {{target}}.
#
# Far fewer projects than `check-examples` on native: anything that opens a
# window is check-only there. See `shard` on `check-examples`.
test-examples shard="1/1":
    dirs=$(node scripts/example-projects.ts --target {{target}} --mode test --shard {{shard}}) || { echo "::error title=example listing failed::scripts/example-projects.ts"; exit 1; }; for dir in $dirs; do echo "test $dir"; node scripts/prepare-moon-deps.ts "$dir" && (cd "$dir" && if [ "{{target}}" = "native" ]; then CPATH="$(brew --prefix glfw)/include:${CPATH:-}" LIBRARY_PATH="$(brew --prefix)/lib:${LIBRARY_PATH:-}" moon test --target native; else moon test --target {{target}}; fi) || { echo "::error file=$dir/moon.mod,title=example test failed::$dir"; exit 1; }; done

modeling3d-test:
    for dir in editor/modeling3d/examples/*/; do { [ -f "$dir/moon.mod.json" ] || [ -f "$dir/moon.mod" ]; } && (cd "$dir" && if [ "{{target}}" = "native" ]; then CPATH="$(brew --prefix glfw)/include:${CPATH:-}" LIBRARY_PATH="$(brew --prefix)/lib:${LIBRARY_PATH:-}" moon test --target native; else moon test --target {{target}}; fi); done

effect-studio-test:
    for dir in editor/effect-studio/examples/*/; do { [ -f "$dir/moon.mod.json" ] || [ -f "$dir/moon.mod" ]; } && if [ "{{target}}" = "native" ]; then echo "skip $dir (effect-studio native validation is check-only for now)"; else (cd "$dir" && moon test --target {{target}}); fi; done

modeling3d-scripts-check:
    node --test editor/modeling3d/scripts/*.test.mjs
    for script in editor/modeling3d/scripts/*.mjs; do node --check "$script"; done
    if ls editor/modeling3d/scripts/*.py >/dev/null 2>&1; then python3 -m py_compile editor/modeling3d/scripts/*.py; fi

modeling3d-ci:
    just modeling3d-scripts-check
    just target=js modeling3d-check
    just target=js modeling3d-test
    just target=native modeling3d-check

effect-studio-ci:
    just target=js effect-studio-check
    just target=js effect-studio-test
    just target=native effect-studio-check

effect-studio-e2e:
    pnpm exec playwright test e2e/effect_studio.spec.ts

fx-builder-build:
    node scripts/build-fx-builder.ts

# Portable factory module and a minimal kagura new --factory kit.
fx-builder-kit:
    node scripts/build-fx-builder.ts --kit

# Read effect.fx.json on stdin and write an fx2d.Recipe on stdout.
fx-builder-compile:
    @moon run editor/asset-pipeline/builder/cli --target js --quiet

fx-builder port="5197": fx-builder-build
    @echo "http://127.0.0.1:{{port}}/"
    python3 -m http.server {{port}} --bind 127.0.0.1 --directory output/fx-builder

fx-builder-test: fx-builder-kit
    moon test editor/asset-pipeline/builder --target js
    python3 -m unittest discover -s editor/asset-pipeline
    node --test editor/asset-pipeline/builder/pipeline.test.ts
    pnpm exec playwright test -c editor/asset-pipeline/builder/playwright.config.ts

hacknslash3d-effects-e2e:
    pnpm exec playwright test e2e/hacknslash_3d_effects.spec.ts

# Update release versions and generated artifacts; --dry-run and --check are read-only.
[positional-arguments]
version new_version *args:
    node scripts/bump-version.ts "$@"

# Publish public libraries, runtime adapters and CLI to mooncakes.
# `just publish-status` validates packaging without uploading.
publish:
    bash scripts/publish.sh

# Read-only: show per-module NEW / UNCHANGED / CHANGED status, upload nothing.
publish-status:
    bash scripts/publish.sh --status

coverage:
    bash scripts/check-coverage.sh {{target}}

bench:
    moon bench --target {{target}}
    for dir in examples/*/*/ editor/modeling3d/examples/*/ editor/effect-studio/examples/*/; do { [ -f "$dir/moon.mod.json" ] || [ -f "$dir/moon.mod" ]; } && (cd "$dir" && moon bench --target {{target}}); done

# Alternate complete workspace runs; preserve samples and report overlapping bands.
[positional-arguments]
bench-paired *args:
    node scripts/bench-paired.ts --target {{target}} "$@"

# Fast iteration only; final comparisons must use bench-paired's workspace regime.
bench-landscape:
    moon -C benchmarks test landscape --target {{target}}
    moon -C benchmarks bench landscape --target {{target}}

# LLM 3D 交差判定ベンチ（benchmarks/spatial3d）。正解生成器の検証
spatial3d-test:
    node --test benchmarks/spatial3d/*.test.mjs

# 回答ファイルを採点する: just spatial3d-score "benchmarks/spatial3d/results/v1/*.responses.jsonl"
spatial3d-score files="benchmarks/spatial3d/results/v2/*.responses.jsonl":
    node benchmarks/spatial3d/score.mjs {{files}}

# LLM n 次元ルービックキューブベンチ（benchmarks/hypercube）。ルールと正解データの検証
hypercube-test:
    node --test benchmarks/hypercube/*.test.mjs

# 回答ファイルを採点する
hypercube-score files="benchmarks/hypercube/results/v1/*.answers.txt":
    node benchmarks/hypercube/score.mjs {{files}}

# Odin port of part of core (experiments/odin). Needs `odin`, or its path in $ODIN.
odin-test:
    mkdir -p output/odin
    "${ODIN:-odin}" test experiments/odin/tests -vet -strict-style -out:output/odin/tests

# Bit-for-bit comparison with the MoonBit version; `just odin-compare --bench` also times both.
[positional-arguments]
odin-compare *args:
    node experiments/odin/compare.mjs "$@"

# Build the Lyren port, then compare the Wasm exports with Kagura.
lyren-wasm:
    node experiments/lyren/build.mjs

lyren-poll: lyren-wasm
    node experiments/lyren/build.mjs --poll
    node experiments/lyren/poll.test.mjs

lyren-jspi: lyren-wasm
    node experiments/lyren/build.mjs --jspi
    node --test experiments/lyren/jspi.test.mjs

lyren-test: lyren-jspi lyren-poll
    node experiments/lyren/compare.mjs
    node --test experiments/lyren/wasm.test.mjs experiments/lyren/web/draw.test.ts experiments/lyren/web/game.test.ts

# Compare identical Wasm workloads, with Blood when its Kagura package is available.
lyren-bench:
    node experiments/lyren/build.mjs --bench
    node experiments/lyren/bench/run.ts

# Sample the Lyren 2D solver with Wasm function names after warm-up.
lyren-profile:
    node experiments/lyren/build.mjs --profile
    node experiments/lyren/bench/profile.ts

# The browser loads only the selected frame loop.
lyren-web: lyren-jspi lyren-poll
    pnpm exec vite build experiments/lyren/web --base ./ --assetsInlineLimit 0 --outDir ../../../output/lyren/web --emptyOutDir

# Produce a JSPI-only distribution without generating the poll runtime.
lyren-web-jspi: lyren-jspi
    pnpm exec vite build experiments/lyren/web --mode jspi --base ./ --assetsInlineLimit 0 --outDir ../../../output/lyren/jspi-web --emptyOutDir

lyren-dev port="4182": lyren-web
    pnpm exec vite preview --outDir output/lyren/web --host 127.0.0.1 --port {{port}} --strictPort

lyren-dev-jspi port="4183": lyren-web-jspi
    pnpm exec vite preview --outDir output/lyren/jspi-web --host 127.0.0.1 --port {{port}} --strictPort

lyren-e2e: lyren-web-jspi lyren-web
    node --test experiments/lyren/web/browser.test.ts

bench-gate extra="":
    node scripts/bench-gate.ts {{target}} {{extra}}

# Records the median of 3 runs. One run is one sample, and some benchmarks are
# wider than the gate's own threshold -- see scripts/bench-gate.ts.
bench-update extra="--runs 3":
    node scripts/bench-gate.ts {{target}} --update {{extra}}

test-update:
    moon test --update --target {{target}}

e2e-install:
    pnpm install
    pnpm e2e:install

e2e:
    pnpm e2e

e2e-smoke:
    pnpm e2e:smoke

e2e-vrt:
    pnpm exec playwright test e2e/vrt.spec.ts

e2e-vrt-update:
    pnpm exec playwright test e2e/vrt.spec.ts --update-snapshots

# Deterministic UI integrity gate over a published UI snapshot.
# Produce the snapshot from `globalThis.__kaguraUISnapshot` (js) or the native
# capture's context_path, then:
#   just ui-check output/ui-snapshot.json
#   just ui-check output/ui-snapshot.json "--image output/frames/ui_demo/ui_demo.png"
ui-check snapshot extra="":
    node scripts/ui-integrity-gate.ts {{snapshot}} {{extra}}

# 3D scene snapshot gate (`just render <example>` writes <example>.scene3d.json):
#   just scene3d-check output/frames/arena3d/arena3d.scene3d.json "--allow outside_view@arena/physics"
scene3d-check snapshot extra="":
    node cmd/kagura/main.ts scene3d check {{snapshot}} {{extra}}

# Expand snapshot strings (vlmkit stress i18n for canvas UI) and re-run integrity.
# Default profile is German-style +35% word inflation. Pass
# --profiles all  for fullwidth / RTL / emoji / digit overflow + missing glyphs.
ui-i18n-stress snapshot extra="":
    node scripts/ui-i18n.ts {{snapshot}} {{extra}}

# Replay keyboard/gamepad/pointer input and verify real focus movement and pixels.
ui-interactions example extra="":
    node scripts/ui-interactions.ts {{example}} {{extra}}

# Capture every transition tick, gate intermediate layout and assert settling.
ui-flipbook example transition extra="":
    node scripts/ui-flipbook.ts {{example}} {{transition}} {{extra}}

# Ensure verification-only initial-state factories are absent from release artifacts.
check-capture-release target="js":
    node scripts/check-capture-release.ts {{target}}

# Capture a declared UI state using the native executable.
# Default backend is cpu (portable 2D rasterizer). Pass --backend gpu for wgpu.
#   just ui-capture ui_demo
#   just ui-capture ui_demo idle standard "--backend gpu"
ui-capture example state="idle" viewport="standard" extra="":
    node scripts/ui-capture-native.ts {{example}} {{state}} {{viewport}} {{extra}}

# Verify rich canvas metadata through vlmkit's image-only integrity gate.
ui-vlmkit-check snapshot image out_dir="output/ui-vlmkit-integrity":
    node scripts/ui-vlmkit-integrity.ts {{snapshot}} {{image}} {{out_dir}}

# Game-declared input states x viewports; baseline updates are explicit.
#   just ui-matrix ui_demo
#   just ui-matrix --all
#   just ui-matrix --all "--backend native"  # skips examples without native support
#   just ui-matrix hacknslash_3d "--backend gpu"  # 3D wgpu; not JS CI
ui-matrix example extra="":
    node scripts/ui-matrix.ts {{example}} {{extra}}

# Theme + i18n follow-ups over output/ui-matrix/*.standard cells.
# i18n gates ui_demo and is advisory for scene games (label rect = glyph box).
ui-matrix-gates extra="--all":
    node scripts/ui-matrix-gates.ts {{extra}}

# Convert a UI snapshot into a vlmkit --elements-json payload, so a pixel diff
# names the UI node that changed instead of a bare region.
ui-elements snapshot out="output/vlmkit-elements.json":
    mkdir -p "$(dirname {{out}})"
    node scripts/ui-snapshot-to-vlmkit-elements.ts {{snapshot}} -o {{out}}

# Vet a sprite / icon before it enters a UI slot (browser-free PNG math).
ui-asset-check asset extra="":
    pnpm exec vlmkit check asset {{asset}} {{extra}}

# Check a frame against the example's declared theme tokens.
ui-theme-check image theme="examples/demos-2d/ui_demo/editor/theme.json":
    node scripts/ui-theme.ts {{image}} {{theme}}

# Run `vlmkit check asset` for every entry in the example's editor/assets.json.
ui-assets example extra="":
    node scripts/ui-assets.ts {{example}} {{extra}}

# Render one frame of an example directly: no browser, no GPU, no Playwright.
# The engine's headless path runs the example's own update/draw and rasterizes
# the command stream on the CPU, so this works on Linux CI where the canvas
# capture is transparent and the Dawn readback never completes.
#   just render ui_demo "--frames 3"
#   just render ui_demo "--state hover --cursor 100,74"
render example extra="":
    node scripts/render-frame.ts {{example}} {{extra}}

# Browser-free visual regression gate. Renders every entry in
# `scripts/frame-vrt-manifest.ts` through the CPU rasterizer and compares it
# to a committed baseline. Unlike `e2e-vrt` this actually gates: the frames are
# pure arithmetic, so they are byte-identical run to run.
#   just frame-vrt              # check everything
#   just frame-vrt ui_demo      # just one example's entries
frame-vrt extra="":
    node scripts/frame-vrt.ts {{extra}}

# Play every saved playtest: examples/*/*/playtests/*.json. No browser, no GPU.
# Save one with `just kagura play <example> "..." --save <file>`.
play-tests:
    #!/usr/bin/env bash
    set -uo pipefail
    failed=0
    for file in examples/*/*/playtests/*.json; do
      echo "== $file"
      node cmd/kagura/main.ts play --file "$file" || failed=1
    done
    exit $failed

# Re-pin the frame baselines after an intended visual change. Read the diff
# first -- `just frame-vrt` prints which UI node moved.
frame-vrt-update extra="":
    node scripts/frame-vrt.ts --update {{extra}}

# Visual review loop: render a frame, run the deterministic gates over it, then
# ask a VLM only about what a gate cannot measure (hierarchy, balance,
# perceptual contrast beyond the WCAG crop). `--dry-run` builds the request
# without calling the API. `--compare <png>` attributes the change since a
# baseline frame to UI nodes.
#   just vlm-ui-review ui_demo "--frames 3 --dry-run"
#   OPENROUTER_API_KEY=... just vlm-ui-review ui_demo "--frames 3"
vlm-ui-review example extra="":
    node scripts/vlm-ui-review.ts {{example}} {{extra}}

# Hold the example bundle and serve POST /review jobs. Defaults to --dry-run.
#   just vlm-ui-daemon-start ui_demo
#   OPENROUTER_API_KEY=... just vlm-ui-daemon-start ui_demo "--execute"
vlm-ui-daemon-start example extra="":
    node scripts/vlm-ui-daemon.ts {{example}} {{extra}}

native-vrt:
    cd examples/smoke/native_vrt && {{glfw_env}} moon run . --target native

# Frame times of the native renderer ("--no-vsync" to not wait for the display).
native-bench extra="":
    cd examples/smoke/native_vrt && {{glfw_env}} moon run . --target native --release -- --bench {{extra}}

native-vrt-update:
    #!/usr/bin/env bash
    set -euo pipefail
    cd examples/smoke/native_vrt
    # A marker left behind would make the next `just native-vrt` overwrite the baselines.
    trap 'rm -f .update_baselines' EXIT
    touch .update_baselines
    moon run . --target native

# Capture a frame + its context natively, the portable path: the web canvas
# capture is transparent headless and the Linux Dawn readback never completes.
# Stages the capture config the example reads, then runs it on the native
# backend. cpu is the 2D rasterizer and fails on 3D commands; gpu is the real
# wgpu pipeline and draws both.
#   just capture ui_demo
#   just capture <example> output/capture "--backend gpu"
# Feed the artifacts to `just ui-check` / `vlmkit diff png`.
capture example out_dir="output/capture" extra="":
    #!/usr/bin/env bash
    set -euo pipefail
    dir=""
    for candidate in examples/*/{{example}} editor/modeling3d/examples/{{example}} editor/effect-studio/examples/{{example}}; do
      if [ -f "$candidate/moon.mod" ] || [ -f "$candidate/moon.mod.json" ]; then dir="$candidate"; break; fi
    done
    if [ -z "$dir" ]; then echo "example not found: {{example}}"; exit 1; fi
    mkdir -p "{{out_dir}}"
    out="$(cd "{{out_dir}}" && pwd)"
    node scripts/stage-capture-config.ts --example-dir "$dir" --out-dir "$out" {{extra}}
    # Real GPU pixels need the native hooks, which the game itself cannot import.
    case " {{extra}} " in
      *" gpu "*) node scripts/run-native.ts "$(basename "$dir")" ;;
      *) (cd "$dir" && moon run . --target native) ;;
    esac
    rm -f "$dir/kagura_native_capture_config.txt"

hacknslash3d-gpu-perf port="8282" samples="120" warmup="30" extra="--headed":
    node scripts/hacknslash_3d_gpu_perf.ts --serve --port {{port}} --samples {{samples}} --warmup {{warmup}} {{extra}}

info:
    moon info

dev name:
    node scripts/dev-server.ts {{name}}

# Picture (or GLB) -> rigged model -> playable character in arena3d. Calls paid
# fal APIs; a re-run continues where the last one stopped.
#   just character knight "--image knight.png"
#   just character wyvern "--image wyvern.png --kind dragon"
# Guide: docs/tools/character-pipeline.md
character name="" options="":
    node scripts/character-pipeline.ts {{name}} {{options}}

# YouTube or local video -> motion of a character made by `just character`.
#   just motion stroll "--url https://www.youtube.com/watch?v=... --from 1 --to 6 --character knight --as walk"
# Guide: docs/tools/motion-capture.md
[positional-arguments]
motion *args:
    @node scripts/motion-pipeline.ts "$@"

fal-trellis-demo-generate image="" extra="":
    test -n "{{image}}"
    node examples/experimental/fal_trellis_demo/scripts/fal_trellis_asset.mjs --image {{image}} {{extra}}

fal-trellis-demo-generate-sample sample="proxy-chest" extra="":
    image="examples/experimental/fal_trellis_demo/assets/fal_samples/{{sample}}.png"; test -f "$image"
    node examples/experimental/fal_trellis_demo/scripts/fal_trellis_asset.mjs --image "$image" {{extra}}

fal-trellis-demo-check:
    moon -C examples/experimental/fal_trellis_demo test --target js
    moon -C examples/experimental/fal_trellis_demo check --target js
    node --test examples/experimental/fal_trellis_demo/scripts/fal_trellis_asset_utils.test.mjs
    node --check examples/experimental/fal_trellis_demo/scripts/fal_trellis_asset.mjs examples/experimental/fal_trellis_demo/scripts/fal_trellis_asset_utils.mjs
    python3 -m py_compile examples/experimental/fal_trellis_demo/scripts/fal_trellis_preprocess.py

vlm-handoff example="model_authoring" profile="roundtrip_diff_bundle" provider="openrouter" port="8113" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --edit-profile {{profile}} --provider {{provider}} --serve --port {{port}} {{extra}}

vlm-handoff-interactive example="model_authoring" profile="roundtrip_diff_bundle" provider="openrouter" port="8113" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --edit-profile {{profile}} --provider {{provider}} --serve --port {{port}} --interactive {{extra}}

vlm-live-review example="model_authoring" provider="openrouter" port="8113" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --live-review --provider {{provider}} --serve --port {{port}} {{extra}}

vlm-live-review-interactive example="model_authoring" provider="openrouter" port="8113" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --live-review --provider {{provider}} --serve --port {{port}} --interactive {{extra}}

vlm-live-review-native example="model_authoring" provider="openrouter" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --live-review --renderer native --provider {{provider}} {{extra}}

vlm-daemon-start example="frog_authoring" provider="openrouter" port="8113" daemon_port="9123" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --live-review --provider {{provider}} --url http://127.0.0.1:{{port}}/ --daemon --daemon-port {{daemon_port}} {{extra}}

vlm-daemon-start-checkpoint example="frog_authoring" provider="openrouter" port="8113" daemon_port="9123" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --live-review --provider {{provider}} --url http://127.0.0.1:{{port}}/ --daemon --daemon-port {{daemon_port}} --execute {{extra}}

vlm-daemon-run daemon_port="9123" cycle="1" out_dir="output/playwright/daemon-run" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-daemon-client.mjs --port {{daemon_port}} --run --cycle {{cycle}} --out-dir {{out_dir}} {{extra}}

vlm-daemon-run-checkpoint daemon_port="9123" cycle="1" out_dir="output/playwright/daemon-checkpoint" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-daemon-client.mjs --port {{daemon_port}} --run --cycle {{cycle}} --out-dir {{out_dir}} {{extra}}

vlm-daemon-stop daemon_port="9123":
    node editor/modeling3d/scripts/model-authoring-vlm-daemon-client.mjs --port {{daemon_port}} --shutdown

vlm-perf-live-review example="frog_authoring" provider="openrouter" iterations="8" warmup="1" port="8230" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-perf.mjs --example {{example}} --provider {{provider}} --iterations {{iterations}} --warmup {{warmup}} --port {{port}} {{extra}}

vlm-perf-live-review-persistent example="frog_authoring" provider="openrouter" iterations="8" warmup="1" port="8230" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-perf.mjs --example {{example}} --provider {{provider}} --renderer web --session-mode both --iterations {{iterations}} --warmup {{warmup}} --port {{port}} {{extra}}

vlm-perf-live-review-daemon example="frog_authoring" provider="openrouter" iterations="8" warmup="1" port="8230" extra="":
    node editor/modeling3d/scripts/model-authoring-vlm-perf.mjs --example {{example}} --provider {{provider}} --renderer web --session-mode daemon --iterations {{iterations}} --warmup {{warmup}} --port {{port}} {{extra}}

vlm-renderer-parity example="frog_authoring" provider="openrouter" port="8210" silhouette_threshold="0.2" visual_threshold="20" extra="":
    node editor/modeling3d/scripts/model-authoring-renderer-parity.mjs --example {{example}} --provider {{provider}} --port {{port}} --silhouette-threshold {{silhouette_threshold}} --visual-threshold {{visual_threshold}} {{extra}}

vlm-close-loop example="model_authoring" profile="" glb="" provider="openrouter" port="8113" extra="":
    if [ -n "{{profile}}" ]; then node editor/modeling3d/scripts/model-authoring-vlm-close-loop.mjs --example {{example}} --edit-profile {{profile}} --provider {{provider}} --port {{port}} {{extra}}; \
    else test -n "{{glb}}" && node editor/modeling3d/scripts/model-authoring-vlm-close-loop.mjs --example {{example}} --import-glb {{glb}} --provider {{provider}} --port {{port}} {{extra}}; fi

vlm-reimport example="model_authoring" glb="" provider="openrouter" port="8113" extra="":
    test -n "{{glb}}"
    node editor/modeling3d/scripts/model-authoring-vlm-handoff.mjs --example {{example}} --import-glb {{glb}} --provider {{provider}} --serve --port {{port}} {{extra}}

vlm-feedback bundle="" parsed="":
    test -n "{{bundle}}" && test -n "{{parsed}}"
    node editor/modeling3d/scripts/model-authoring-vlm-local-feedback.mjs --bundle {{bundle}} --parsed {{parsed}}

vlm-apply target="" patch="" extra="":
    test -n "{{target}}" && test -n "{{patch}}"
    node editor/modeling3d/scripts/model-authoring-vlm-apply-patch.mjs --target {{target}} --patch {{patch}} {{extra}}

run-native name:
    node scripts/run-native.ts {{name}}

pages:
    bash scripts/build-pages.sh

pages-test url="http://127.0.0.1:8082/kagura/":
    KAGURA_PAGES_URL="{{url}}" pnpm exec playwright test -c playwright.pages.config.ts

pages-gallery-test:
    node --test scripts/example-catalog.test.ts scripts/pages-game-gallery.test.ts scripts/web-demo-pages.test.ts scripts/web-demo-package.test.ts

# Check gallery links, ways back and Studio links in the _site built by `just pages`.
pages-gallery-e2e:
    pnpm exec playwright test -c playwright.pages.config.ts --trace off e2e/pages-gallery.spec.ts

# Refresh checked-in screenshots from a running Pages build, then run `just pages` again.
pages-thumbnails url="http://127.0.0.1:8082/kagura/":
    KAGURA_PAGES_URL="{{url}}" KAGURA_UPDATE_THUMBNAILS=1 pnpm exec playwright test -c playwright.pages.config.ts e2e/pages-thumbnails.spec.ts

check-release:
    node --test scripts/*.test.ts
    node scripts/check-moon-release.ts
    node scripts/check-moon-boundaries.ts
    node scripts/prepare-moon-release.ts --dry-run
    moon check --deny-warn --target js
    moon check --deny-warn --target native

release-stage out_dir=".moon-release":
    node scripts/prepare-moon-release.ts --out {{out_dir}}

release-manifests out_dir=".moon-release":
    just release-stage {{out_dir}}

clean:
    moon clean
    for dir in examples/*/*/ editor/modeling3d/examples/*/ editor/effect-studio/examples/*/; do [ -d "$dir" ] && (cd "$dir" && moon clean); done

balance name="playtest":
    cd examples/games/hacknslash_3d && moon run balance --target js 2>&1 | tee /dev/stderr | sed -n '/^=== CSV ===/,$ p' | tail -n +2 > data/hackslash/{{name}}.csv
    @echo "Saved: examples/games/hacknslash_3d/data/hackslash/{{name}}.csv"

balance-autoplay-record out_dir="examples/games/hacknslash_3d/data/hackslash/autoplay_experiments":
    node examples/games/hacknslash_3d/scripts/balance_autoplay_record.mjs --out-dir {{out_dir}}

balance-hypothesis-record out_dir="examples/games/hacknslash_3d/data/hackslash/autoplay_hypothesis_experiments" extra="":
    node examples/games/hacknslash_3d/scripts/balance_hypothesis_record.mjs --out-dir {{out_dir}} {{extra}}

# What the Atomics frame-clock handshake costs per frame, and how far above
# 60Hz it holds up. Reporting only -- wake latency has scheduler outliers, so a
# gate would flake. Run it when assets/web/kagura-wasm-worker.js changes.
bench-frame-clock extra="":
    node scripts/bench-frame-clock.ts {{extra}}

# Build the wasm1 guest that links moonbitlang/async and run it both ways:
# single-threaded under assets/web/kagura-wasm-host.js, and in a worker with a
# main-thread frame clock via assets/web/kagura-wasm-driver.js. `just test` covers
# this too, via `node --test platform_web/host/*.test.mjs`.
wasm-host-smoke:
    cd examples/smoke/wasm_async_smoke && moon build --target wasm
    node --test platform_web/host/kagura-wasm-host.test.mjs platform_web/host/kagura-wasm-driver.test.mjs

# WASM game host tasks
wasm-wire-generate:
    node scripts/generate-guest-wire.ts

wasm-wire-check:
    node scripts/generate-guest-wire.ts --check

wasm-build-moonbit:
    cd examples/experimental/wasm_game/guest/moonbit && moon build --target wasm
    mkdir -p examples/experimental/wasm_game/host/public
    cp examples/experimental/wasm_game/guest/moonbit/_build/wasm/debug/build/wasm_game_guest.wasm examples/experimental/wasm_game/host/public/game.wasm

wasm-build-rust:
    cd examples/experimental/wasm_game/guest/rust && RUSTC="$(rustup which --toolchain stable rustc)" "$(rustup which --toolchain stable cargo)" build --target wasm32-unknown-unknown --release
    mkdir -p examples/experimental/wasm_game/host/public
    cp examples/experimental/wasm_game/guest/rust/target/wasm32-unknown-unknown/release/kagura_wasm_guest_rust.wasm examples/experimental/wasm_game/host/public/game.wasm

wasm-build-zig:
    mkdir -p examples/experimental/wasm_game/guest/zig/zig-out/lib
    zig build-exe examples/experimental/wasm_game/guest/zig/src/main.zig -target wasm32-freestanding -O ReleaseSmall -fno-entry --export-memory -rdynamic -ofmt=wasm -femit-bin=examples/experimental/wasm_game/guest/zig/zig-out/lib/kagura_wasm_guest_zig.wasm
    mkdir -p examples/experimental/wasm_game/host/public
    cp examples/experimental/wasm_game/guest/zig/zig-out/lib/kagura_wasm_guest_zig.wasm examples/experimental/wasm_game/host/public/game.wasm

wasm-host-install:
    cd examples/experimental/wasm_game/host && pnpm install --frozen-lockfile

wasm-host-check: web-runtime-build
    just wasm-host-install
    cd examples/experimental/wasm_game/host && pnpm exec tsc --noEmit
    cd examples/experimental/wasm_game/host && pnpm build

wasm-wit-validate:
    wasm-tools component wit examples/experimental/wasm_game/wit/kagura-app-v0.wit > /dev/null

wasm-verify:
    just wasm-wire-check
    just wasm-wit-validate
    just wasm-build-moonbit
    just wasm-build-rust
    just wasm-build-zig
    just wasm-test all
    just wasm-test-abi all
    just wasm-host-check

wasm-test guest="all":
    node examples/experimental/wasm_game/test-wasm.mjs {{guest}}

wasm-test-abi guest="all":
    node examples/experimental/wasm_game/test-wasm-abi.mjs {{guest}}

wasm-dev guest="moonbit": (wasm-build guest)
    cd examples/experimental/wasm_game/host && pnpm dev

[private]
wasm-build guest:
    @if [ "{{guest}}" = "moonbit" ]; then just wasm-build-moonbit; elif [ "{{guest}}" = "rust" ]; then just wasm-build-rust; elif [ "{{guest}}" = "zig" ]; then just wasm-build-zig; else echo "Unknown guest: {{guest}}"; exit 1; fi

# Shared game scene profiles, scene transitions, and project loading contracts.
scene-flow-test: web-runtime-build
    moon -C game check scene_flow scene_data --target js --deny-warn
    moon -C game check scene_flow scene_data --target native --deny-warn
    moon -C game test scene_flow scene_data --target js
    moon -C game test scene_flow scene_data --target native
    node --test game/scene_flow/inspect.test.mjs
    pnpm -C editor/studio exec tsc -p tsconfig.contracts.json

# Build the exact MoonBit declarations also imported by each game's runtime.
[positional-arguments]
scene-flow-examples-build *args:
    node scripts/scene-flow-examples.ts "$@"

scene-flow-examples-check:
    node scripts/scene-flow-examples.ts --check
    node --test scripts/scene-flow-examples.test.ts

scene-flow-examples-test: scene-flow-test scene-flow-examples-check
    node scripts/test-scene-flow-examples.ts

scene-flow-check file="game/scene_flow/example.json":
    node scripts/scene-flow.ts {{quote(file)}}

scene-flow-mermaid file="game/scene_flow/example.json":
    node scripts/scene-flow.ts --mermaid {{quote(file)}}

scene-flow-e2e:
    cd editor/studio && pnpm exec playwright test e2e/scene-flow.spec.mjs

# Start Studio's dev server first.
scene-flow-ui url="http://127.0.0.1:5190/e2e/fixtures/scene-flow.html":
    pnpm exec vlmkit check integrity '{{url}}'
    pnpm exec vlmkit check copy '{{url}}' --manifest editor/studio/e2e/fixtures/scene-flow-copy.txt
    pnpm exec vlmkit scan scroll '{{url}}'
    pnpm exec vlmkit scan handlers '{{url}}'
    pnpm exec vlmkit check interactions '{{url}}'

studio-scene-test:
    moon -C examples/games/arena3d build scenes --target js --release
    moon -C examples/games/flappy_bird build scenes --target js --release
    moon -C editor/studio build --target js --release
    moon -C game test scene_flow --target js
    moon -C game test scene_data --target js
    moon -C engine test scene2d --target js
    moon -C examples/games/arena3d test . --target js
    moon -C examples/games/flappy_bird test . --target js
    node --test editor/studio/tests/moonbit-scene.test.mjs editor/studio/tests/scene-profile.test.mjs editor/studio/tests/project-scenes.test.mjs editor/studio/tests/extension-host.test.mjs editor/studio/tests/scene2d.test.mjs

# Game-owned live state: JS/native headless simulation and debugger/WebMCP contracts.
studio-runtime-test:
    moon -C examples/games/flappy_bird test . --target js
    moon -C examples/games/flappy_bird test . --target native
    node --test editor/studio/tests/runtime-debug.test.mjs editor/studio/tests/extension-host.test.mjs

# Declarative views share hierarchy with the existing 2D/3D renderers.
studio-declarative-test:
    moon -C engine test scene --target {{target}}
    moon -C engine test scene3d --target {{target}}
    moon -C examples/games/flappy_bird test . --target {{target}}
    moon -C examples/games/arena3d test . --target {{target}}
    node --test editor/studio/tests/scene-hierarchy.test.mjs editor/studio/tests/runtime-debug.test.mjs

# Code declarations -> hierarchy subjects -> game-owned Inspector / AI edits.
studio-inspection-test:
    moon -C engine test inspection --target {{target}}
    moon -C engine test scene --target {{target}}
    moon -C engine test scene3d --target {{target}}
    moon -C examples/games/flappy_bird test . --target {{target}}
    node --test editor/studio/tests/inspection.test.mjs editor/studio/tests/scene-hierarchy.test.mjs editor/studio/tests/runtime-debug.test.mjs

# Fails when code for inspection remains in the unminified release artifact.
studio-inspection-release-check:
    node scripts/check-inspection-release.ts {{target}}
