# wgpu_mbt_2d

ネイティブの2D描画を、Cのレンダラーの代わりに [`Milky2018/wgpu_mbt`](https://github.com/moonbit-community/wgpu-mbt) で書いた試作です。`mizchi/native_runtime_hooks` は使いません。

- `renderer.mbt`: `@gfx.DrawTrianglesCommand` を描画する。テクスチャ、ブレンド、サイズ変更に対応
- `window_handle.c`: GLFWからウィンドウのハンドルを取り出す。このディレクトリで唯一のC
- `main.mbt`: 3つの場面を2つのサイズで描き、`engine/raster` のCPU描画と画素単位で比べる
- `verify-display.sh` / `verify-display.ps1`: 実行中に画面を撮り、ウィンドウに表示されているかを確かめる

```bash
moon build . --target native
xvfb-run -a -s "-screen 0 640x480x24" bash verify-display.sh
```

## 制限

- Waylandには対応していない。GLFWがX11で動いていれば使える
- 3D、画像の部分更新、描画領域の切り抜き（`dst_regions`）、sRGBしか選べないサーフェスでの色の補正は未実装
- `wgpu_mbt` はwgpu-native v29、`native_runtime_hooks` はv27を使うので、同じ実行ファイルには混ぜられない
- `package.json` は、リポジトリの `"type": "module"` の影響で `wgpu_mbt` の `build.js` が動かなくなるのを防ぐために置いている
