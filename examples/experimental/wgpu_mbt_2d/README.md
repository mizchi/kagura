# wgpu_mbt_2d

ネイティブの2D描画を、Cのレンダラーの代わりに [`Milky2018/wgpu_mbt`](https://github.com/moonbit-community/wgpu-mbt) で書いた試作です。`mizchi/native_runtime_hooks` は使いません。

- `images.mbt`: 画像の登録、部分更新、2x2のパレット。ウィンドウを作る前から使える
- `plan.mbt`: `@gfx.DrawTrianglesCommand` を1フレーム分の頂点と描画のまとまりに変える
- `renderer.mbt`: まとめた描画をGPUへ送る。ブレンド、サイズ変更、垂直同期の切り替え、読み戻しに対応
- `window_handle.c`: GLFWからウィンドウのハンドルを取り出す。このディレクトリで唯一のC
- `checks.mbt`: `engine/raster` のCPU描画と画素単位で比べる確認。項目はCのレンダラーの `examples/smoke/native_vrt` に合わせている
- `main.mbt`: 隠しウィンドウと、サイズを変えた表示ウィンドウで確認を実行する
- `verify-display.sh` / `verify-display.ps1`: 実行中に画面を撮り、ウィンドウに表示されているかを確かめる

```bash
moon build . --target native
xvfb-run -a -s "-screen 0 640x480x24" bash verify-display.sh
```

## 制限

- Waylandには対応していない。GLFWがX11で動いていれば使える
- 3Dと描画領域の切り抜き（`dst_regions`）は未実装。Cのレンダラーにもない
- 中間画像への描画は移していない。Cのレンダラーには処理があるが、すべてのコマンドを画面に描くので使われていない
- BMPの保存、フォントの読み込み、音声、入力は描画と別の機能なので含めていない
- sRGBしか選べないサーフェスでは、半透明の合成がCPU描画と一致しない。Cのレンダラーと同じ
- `wgpu_mbt` はwgpu-native v29、`native_runtime_hooks` はv27を使うので、同じ実行ファイルには混ぜられない
- `package.json` は、リポジトリの `"type": "module"` の影響で `wgpu_mbt` の `build.js` が動かなくなるのを防ぐために置いている
