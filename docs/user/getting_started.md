# Getting Started

[日本語](getting_started_ja.md)

## Starting a New Game

```bash
moon install ./cmd/kagura
kagura new my-game --web          # or --template 3d
cd my-game && pnpm install
kagura play                       # a picture without a browser: output/play.png
kagura dev                        # http://127.0.0.1:8080
```

The project is a small finished game. Read its `AGENTS.md`, then replace `rules.mbt`
and `main.mbt`. The rest of this page is about working inside this repository.

## Prerequisites

- [MoonBit](https://www.moonbitlang.com/)
- Node.js 24+
- pnpm
- [just](https://github.com/casey/just)

## Install

```bash
pnpm install
```

## Run in Browser

```bash
just dev flappy_bird
```

Builds and starts a local server. Open `http://localhost:8080` in a WebGPU-capable browser. Browser demos currently require WebGPU.

Other examples work the same way:

```bash
just dev survivor
just dev survivor
just dev scene_demo
```

## CLI Smoke Test

```bash
(cd examples/smoke/runtime_smoke && moon run src --target js)
```

Expected output:

```text
runtime_smoke(js): ok (hooked)
```

## Native Run

> Native builds support macOS and Linux. Windows is still experimental, but the repo includes a build workaround for the upstream `-lm` linker issue.

```bash
bash scripts/setup-wgpu-native.sh
(cd examples/smoke/runtime_smoke_native && moon run . --target native)

# Visual sanity check
just run-native native_triangle
```

The setup script installs GLFW. wgpu-native is downloaded on the first native build. On Windows the script also downloads its DLL and prints the two environment variables that builds and games need.

`runtime_smoke_native` is for internal verification. A black window is expected; success is `runtime_smoke_native: ok (real)`.

## Creating a New Example

### Directory Structure

```
examples/<category>/my_game/      # category: games, demos-2d, demos-3d, smoke, experimental
├── moon.mod.json
├── moon.pkg
├── game.mbt          # Game logic (shared across targets)
├── main_js.mbt       # JS entry point
├── main_native.mbt   # Native entry point
└── main_stub.mbt     # Stub for other targets
```

### moon.mod.json

```json
{
  "name": "mizchi/my_game",
  "version": "0.1.0",
  "deps": {
    "mizchi/kagura_core": { "path": "../../../core" },
    "mizchi/kagura_engine": { "path": "../../../engine" },
    "mizchi/kagura_game": { "path": "../../../game" },
    "mizchi/signals": "0.6.3",
    "mizchi/web_runtime_hooks": { "path": "../../../platform_web/runtime_hooks" },
    "mizchi/native_runtime_hooks": { "path": "../../../platform_native" }
  }
}
```

### moon.pkg

```
import {
  "mizchi/signals" @signals,
  "mizchi/kagura_engine/scene" @scene,
  "mizchi/kagura_core" @core,
  "mizchi/kagura_core/inputstate" @inpututil,
  "mizchi/kagura_engine" @engine,
  "mizchi/kagura_engine/gfx" @gfx,
  "mizchi/web_runtime_hooks" @web_hooks,
  "mizchi/native_runtime_hooks" @native_hooks,
}

options(
  "is-main": true,
  targets: {
    "main_js.mbt": ["js"],
    "main_native.mbt": ["native"],
    "main_stub.mbt": ["wasm", "wasm-gc", "llvm"],
  },
)
```

> **Note**: `mizchi/native_runtime_hooks` passes the link flags for wgpu-native, GLFW and audio to the executable, so no `link` section is needed.

### main_js.mbt (minimal)

```moonbit
fn main {
  @web_hooks.install("#app")
  let game = Game::new()
  @scene.run(
    view=fn() { game.view() },
    update=fn(input) { game.update(input) },
    width=320, height=240,
    title="my_game", canvas="#app",
  )
}
```

### main_stub.mbt

```moonbit
fn main {
  ()
}
```

### Run

```bash
just dev my_game
```

## Ongoing Verification

```bash
just check target=js
just test target=js
pnpm e2e:smoke
```
