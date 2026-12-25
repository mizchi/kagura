# kagura

Kagura is a MoonBit game engine and a meta-factory for generating games. Each game can ship with its own implementation environment and production pipelines for modeling, effects, motion, balance and player feedback. The engine's design is inspired by Ebiten.

[日本語](README_ja.md)

[Module catalog (Japanese)](docs/user/module_catalog_ja.md) · Find packages by task, import path or example with `just modules`, e.g. `just modules particle3d`.

[Playground](https://mizchi.github.io/kagura/) · [Play ASHEN REALMS](https://mizchi.github.io/kagura/hacknslash_3d/) — a low-poly action RPG with hunter, mage, archer and summoner builds.

[Kagura Studio](editor/studio/README.md) inspects a running game: pause and step it, browse the object tree your code generates, and look around with a camera separate from the player's. It is a work in progress. Features and workflows are incomplete and may change. For modeling, motion, effects, and asset handoff, see the [asset authoring guide (Japanese)](editor/README.md).

## Features

- **Contract-first architecture** -- API contracts are defined before implementations, keeping the codebase modular and replaceable
- **Ebiten-inspired design** -- Fixed timestep updates, draw command batching, offscreen compositing, and backend abstraction
- **Cross-platform** -- Desktop via wgpu-native, browser via WebGPU
- **Pure MoonBit** -- No CGo, no FFI beyond the graphics backend boundary

## Architecture

```
moon.work
|-- core/                    Calculations: geometry, physics, terrain, input state
|-- platform/                Shared window/input/surface contracts
|-- platform_web/            Browser adapters and runtime_hooks/
|-- platform_native/         Native hooks, gfx_wgpu_native/, capture/
|-- engine/                  Rendering, assets, application/runtime, scene, HUD
|-- game/                    Rules, progression, ECS, inventory, input bindings
`-- editor/                  Authoring and inspection tools
```

### Platform Support

| Target | Backend | Status |
|--------|---------|--------|
| Web (all OS) | WebGPU | Supported |
| Native macOS | wgpu-native + Metal + GLFW | Supported |
| Native Linux | wgpu-native + Vulkan + GLFW | Supported (CI: check + test + rendering checks) |
| Native Windows | wgpu-native + D3D12/Vulkan + GLFW | Partial (CI: check + test + rendering checks; validation on real hardware pending) |
| WASM Guest | Shared-memory binary protocol | Supported (MoonBit / Rust / Zig) |

> JS builds (browser) work on any OS. Native builds support macOS and Linux. Windows native build uses a repo-side workaround for the upstream `-lm` issue, but runtime validation is still limited.

## Quick Start

### Prerequisites

- [MoonBit](https://www.moonbitlang.com/)
- Node.js 24+
- pnpm
- [just](https://github.com/casey/just)

### Run in Browser

```bash
pnpm install
just dev flappy_bird
```

Builds and serves at `http://localhost:8080`. Browser demos currently require WebGPU (Chrome 113+, Edge 113+).

### Generate a game and its factory

With MoonBit 1.0.0-rc1 and Node.js 24+, create a playable guard encounter and its five production pipelines from this checkout.

```sh
node scripts/prepare-moon-deps.mjs
moon install ./cmd/kagura
kagura new guard-trial --web --factory guard
cd guard-trial
pnpm install
pnpm factory
kagura dev
```

Try both variants in the ambush and opening encounters. To replace the motion pipeline, run
`pnpm factory --use motion=factory/pipelines/reduced-motion.json`. A project can select its own
pipeline graph, workers, artifact contracts and game sources with `--factory ./my-kit`.
[Game-specific factories](docs/design/game-factory.md)

### Development CLI

Install the CLI from this checkout, then scaffold a standalone Web game:

```sh
moon install ./cmd/kagura
kagura new my-game --web
cd my-game
pnpm install
kagura play "shot output/play.png"   # a picture, without a browser
kagura dev
kagura build
```

`kagura new --web` uses the current empty directory. The template is a small
finished game on [playkit](playkit/README.md): replace its rules and pictures. Its
`AGENTS.md` explains the workflow, the API, and which package does what, for people
and for coding agents. `--template 3d` starts from a 3D game with physics. The project
depends on the published Kagura packages, without local path dependencies;
`--link <checkout>` builds against the source of a checkout instead.

Use `--3d` instead of `--web` for a 3D game with a playable mannequin and shared
motions ([contents and requirements](cmd/kagura/README.md#3d-の雛形)).

Starting with 0.6.0, the CLI shares the root `mizchi/kagura` module and release
version. Install it with `moon install mizchi/kagura/cmd/kagura@0.8.0`.

`kagura play "click start" "hold right 40" "shot play.png"` plays a game without a
browser or a GPU, in two or three seconds, and reports what changed on the screen and
in its state. `kagura mcp` offers the same to AI agents over MCP. A script can be
saved and run as a test, and `--browser` plays it in Chromium.
[Play a game from the command line](cmd/kagura/README.md#ゲームを操作して確かめる) (Japanese)

For examples and Studio in this checkout:

```sh
pnpm kagura dev hacknslash_3d --port 8080
pnpm kagura build hacknslash_3d --out-dir output/game
pnpm kagura studio
```

Run `just studio-install` once before launching Studio. `just kagura ...` also
works; inside a game directory the project argument can be omitted. Builds are
self-contained static sites. See [Kagura CLI](cmd/kagura/README.md) for options.

`kagura capture [url] --output game.png` captures the game surface, and
`kagura profile [url] --out-dir output/profile` writes frame statistics and a
Chrome CPU profile. Both work with external Kagura projects; install
`@playwright/test` in the calling project. See [browser tool setup](cmd/kagura/README.md#画面キャプチャと負荷計測).

### Publish the playground

Run `just studio-install` once to install the Studio build dependencies.
`just pages` builds release bundles, Studio, and relative assets into `_site/`. Pushing
`main` publishes them to GitHub Pages through `.github/workflows/deploy.yml`.
The repository's Pages source must be **GitHub Actions**.

After deployment, `just pages-test https://mizchi.github.io/kagura/` checks the
public gallery, Ember Ascent's map, card dragging and popup controls on desktop and mobile,
Studio modeling, save selection and summoner gameplay with Playwright. It also
accepts a locally served `_site/` URL, including a project subdirectory.

[Play Ember Ascent](https://mizchi.github.io/kagura/card_game/) starts the roguelike deckbuilder
with branching stages, events, shops, relics and unique enemies.

[Open kawaiko in Studio](https://mizchi.github.io/kagura/studio/?mode=modeling&model=kawaiko)
initializes the modeling workspace directly from a shareable URL.

### Native

```bash
bash scripts/setup-wgpu-native.sh

# Run with just (adds the native renderer; sets CPATH/LIBRARY_PATH on macOS)
just run-native flappy_bird

# Non-visual smoke test (window can appear black)
(cd examples/smoke/runtime_smoke_native && moon run . --target native)

# Visual sanity check
just run-native native_triangle
```

`runtime_smoke_native` is intended for internal verification. A black window is expected; success is `runtime_smoke_native: ok (real)`.

## Examples

| Example              | Description                        |
|----------------------|------------------------------------|
| `runtime_smoke`      | Minimal JS smoke test              |
| `runtime_smoke_native` | Minimal native smoke test (non-visual) |
| `native_triangle`    | Native backend triangle demo       |
| `flappy_bird`        | 2D game loop with input handling   |
| `survivor`           | Multi-entity game with weapons/UI  |
| [FATHOM](examples/games/dungeon_rpg/README.md) | Six-hero, turn-based dungeon RPG; `just dungeon-rpg-dev` |
| `arena3d`            | 3D arena prototype (experimental)  |

[Balance experiments](game/balance/README.md) compare pressure, recovery, pacing and action feedback across games using `differentiable_ecs`. Run `just balance-tune dungeon_rpg` or `just balance-tune card_game`; candidates are validated on unused seeds and marked for experience review.

Each example is an independent MoonBit module. Run with:

```bash
(cd examples/<name> && moon run src --target <js|native>)
```

## Documentation

### For Users

- [Getting Started](docs/user/getting_started.md)
- [Tutorials](docs/user/tutorials.md)
- [API Guide](docs/user/api_guide.md)
- [Reusable Game Components](assets/web/README.md)
- [Rendering Performance and Profiling](docs/performance.md)

### For Contributors

- [Contributing Guide](CONTRIBUTING.md)
- [Architecture](docs/architecture/architecture.md)
- [Module Boundaries](docs/architecture/module_boundaries.md)
- [Roadmap](docs/roadmap/roadmap.md)

## Verification

```bash
just fmt
just check target=js
just test target=js
just check target=native
just test target=native
just check-release
pnpm e2e:smoke
```

## Updating release versions

```bash
just version 0.7.1 --dry-run  # Preview affected modules and manifests
just version 0.7.1           # Update versions and regenerate Web runtime / CLI
just version 0.7.1 --check   # Fail if any manifest version/reference differs
just check-release
just publish-status         # Inspect packaged modules without uploading
```

The publication catalog in `scripts/release-policy.mjs` is shared with
`just publish`. It includes the reusable libraries, platform runtime hooks and
CLI. The updater changes their versions and internal dependency references in
source manifests, examples, editors and Web scaffolding, preserving external
dependencies and consumer project versions. Both `moon.mod` and `moon.mod.json`
are supported. Use a stable `X.Y.Z` version; downgrades are rejected.

Version updates regenerate the browser distribution before embedding it in the
CLI. If a build fails, fix the error and repeat the same command to finish
regeneration. The updater does not commit, tag, push or publish. Review the diff
and validation results before running `just publish`.

Publication stages every module outside the checkout, checks the staged
workspace and verifies each archive has its manifest, MoonBit sources and
prebuild support. Modules are published in dependency order; an upload failure
stops the release. `just publish-status` performs the same packaging checks.

## Dependencies

- [mizchi/image](https://mooncakes.io/docs/#/mizchi/image/) -- Image codec (PNG/BMP/JPEG)
- [mizchi/font](https://mooncakes.io/docs/#/mizchi/font/) -- Font rendering and shaping
- [mizchi/layout](https://mooncakes.io/docs/#/mizchi/layout/) -- Layout engine
- [mizchi/audio](https://mooncakes.io/docs/#/mizchi/audio/) -- Audio system
- [mizchi/svg](https://mooncakes.io/docs/#/mizchi/svg/) -- SVG rendering

## License

Apache-2.0
