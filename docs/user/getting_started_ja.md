# はじめに

[English](getting_started.md)

## 新しいゲームを作り始める

```bash
moon install ./cmd/kagura
kagura new my-game --web          # 立体のゲームは --template 3d
cd my-game && pnpm install
kagura play                       # ブラウザなしで撮る: output/play.png
kagura dev                        # http://127.0.0.1:8080
```

できるのは遊べる小さなゲームです。`AGENTS.md` を読み、`rules.mbt` と `main.mbt` を書き換えます。
このページの続きは、このリポジトリの中で作業する手順です。

## 前提条件

- [MoonBit](https://www.moonbitlang.com/)
- Node.js 24+
- pnpm
- [just](https://github.com/casey/just)

## インストール

```bash
pnpm install
```

## ブラウザで実行

```bash
just dev flappy_bird
```

ビルドしてローカルサーバーが起動します。`http://localhost:8080` を WebGPU 対応ブラウザで開いてください。ブラウザ版は現在 WebGPU 専用です。

他の example も同様に実行できます:

```bash
just dev survivor
just dev survivor
just dev scene_demo
```

## CLI で smoke テスト

```bash
(cd examples/smoke/runtime_smoke && moon run src --target js)
```

期待されるログ末尾:

```text
runtime_smoke(js): ok (hooked)
```

## Native 実行

> Native ビルドは macOS / Linux に対応しています。Windows は experimental ですが、upstream の `-lm` 問題を回避する build workaround を repo 側で持っています。

```bash
bash scripts/setup-wgpu-native.sh
(cd examples/smoke/runtime_smoke_native && moon run . --target native)

# 可視確認
just run-native native_triangle
```

セットアップスクリプトは GLFW を入れます。wgpu-native は最初の native ビルドで自動的にダウンロードされます。Windows ではスクリプトが DLL も取得し、ビルドとゲームの実行に必要な 2 つの環境変数を表示します。

`runtime_smoke_native` は内部検証向けです。ウィンドウが黒く見えても `runtime_smoke_native: ok (real)` が出れば成功です。

## 新しい example を作る

### ディレクトリ構成

```
examples/<category>/my_game/      # category: games, demos-2d, demos-3d, smoke, experimental
├── moon.mod.json
├── moon.pkg
├── game.mbt          # ゲームロジック（全ターゲット共通）
├── main_js.mbt       # JS エントリポイント
├── main_native.mbt   # Native エントリポイント
└── main_stub.mbt     # その他ターゲット用スタブ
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

> **注意**: wgpu-native、GLFW、音声のリンク設定は `mizchi/native_runtime_hooks` が実行ファイルに渡すので、`link` セクションは不要です。

### main_js.mbt（最小）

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

### 実行

```bash
just dev my_game
```

## 継続的な確認

```bash
just check target=js
just test target=js
pnpm e2e:smoke
```
