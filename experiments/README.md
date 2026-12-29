# Experimental implementations

公開 module の一部ではない研究・比較用実装。

## webgpu

`webgpu/` は旧 `platform_web/gfx_webgpu`。
リポジトリ内の利用側 import がなく、現行の `assets/web/kagura-gfx.js` とは機能が異なる。
削除せず履歴・テストを保つが、現行 platform の実装として配布しない。
`moon test experiments/webgpu --target js` で確認する。

## odin

`odin/` は `core/` の一部（固定時間ステップ、乱数、2D ベクトル、`physics2d`）を Odin で
書き直したもの。MoonBit 版と計算結果がビット単位で一致するかを確かめ、速度を比べる。
詳細は [`odin/README.md`](./odin/README.md)。

## lyren

[`lyren/`](./lyren/README.md) は乱数、固定時間ステップ、入力、経路探索、幾何、2D 物理などを
Lyren から Wasm にコンパイルする実験。`just lyren-dev-jspi` で WebGPU の物理デモと
ECS を使った Survivor を起動する。`just lyren-test` で MoonBit 版との比較と
JSPI・wasm-poll の両方のフレームループを検証する。
