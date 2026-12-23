# Native platform integration

トップレベルの `platform_native/` に配置した native host の統合 module です。
既存の import 名は `mizchi/native_runtime_hooks` を使用します。

`platform/` の `DesktopNativeHooks` に従ってウィンドウ・入力を接続し、
wgpu-native、音声、フォントの hook も起動時に結線します。
`PlatformDriver` や入力の共通型は `mizchi/kagura_platform` が所有します。

ルートと各 example/editor の `moon.work` から参照します。この module の
`moon.work` でも依存をローカル解決できます。native の prebuild は
`../scripts/moon-prebuild-native-link-flags.cjs` を使用します。

`gfx_wgpu_native/` は GPU・GLFW・音声の接続と、ウィンドウごとの状態を所有します。
`capture/` は engine のキャプチャデータをファイルへ出力する native adapter です。
両方ともこの module の prebuild を共有し、engine からは import しません。

`services/` は GPU 初期化不要の時計・ファイル I/O。native の起動 hook と Web hook の native 互換経路が、ゲーム状態の構築前に登録します。`fetch_bytes` のファイル読み取りもここで登録します。

## 2D 描画

レンダラーは [`Milky2018/wgpu_mbt`](https://github.com/moonbit-community/wgpu-mbt)（wgpu-native v29）の上に MoonBit で書いています。
C（`host_stub.c`）に残っているのは、ウィンドウハンドルの取得、ファイルとフォントの読み書き、音声だけです。

| ファイル（`gfx_wgpu_native/`） | 役割 |
|---|---|
| `images.mbt` | 画像の登録と部分更新。ウィンドウを作る前から使える |
| `plan.mbt` | `DrawTrianglesCommand` を 1 フレーム分の頂点と描画のまとまりに変える |
| `renderer.mbt` | まとめた描画を GPU へ送る。サイズ変更、垂直同期、読み戻し |
| `runtime_bridge.mbt` | ウィンドウ、入力、レンダラーを 1 つにまとめ、`hooks_native.mbt` に渡す |
| `screenshot.mbt` | 最後のフレームを BMP で保存する |

- 三角形数の固定上限はなく、GPU の `maxBufferSize` が上限です。超えたフレームは表示せず、理由を出力します。
- 色は頂点属性です。パイプラインはブレンドの種類ごとに 1 つだけ作ります。
- 結果は CPU ラスタライザ（`engine/raster`）に合わせます。sRGB 値のまま合成するため、
  サーフェスは非 sRGB 形式を優先します。sRGB 形式しか選べない環境では合成がリニア空間に
  なり、半透明の部分だけ CPU ラスタライザより明るくなります。未登録のテクスチャ id は白です。
- 各フレームは GPU 内のバッファへコピーするだけで、CPU が待つのは `runtime_read_pixels` や
  `save_screenshot` で読んだときだけです。
- 3D コマンド（`vertex_stride_hint` が 4 以外）は未対応です。描かずに
  `skipped_draw_command_count()` で数え、最初の 1 回だけ警告します。
- 出力先は常に画面です。`dst` / `dst_regions`（シザー）/ `clear_enabled=false` は反映しません。
- Linux は X11 だけに対応します。Wayland では XWayland 経由で GLFW が X11 を使う必要があります。

## ライブラリの取得とリンク

`wgpu_mbt` の prebuild が、最初の native ビルドで wgpu-native の静的ライブラリをダウンロードし、
チェックサムを確かめてリンクします。GLFW と音声のリンク設定はこの module の prebuild が渡すので、
実行ファイル側の `moon.pkg` に `link` は要りません。別の wgpu-native を一緒にリンクしないでください。

Windows の静的ライブラリは Vulkan SDK がないとリンクできないため、DLL を使います。
`scripts/setup-wgpu-native.sh` が DLL を取得し、必要な `MBT_WGPU_LINK_MODE` と `MBT_WGPU_NATIVE_LIB` を
表示します。`MBT_WGPU_NATIVE_LIB` はゲームの実行時にも必要です。

`wgpu_mbt` の `build.js` は CommonJS ですが、`package.json` を持ちません。上位のディレクトリに
`"type": "module"` があると動かないので、この module の prebuild が `.mooncakes` の中に
`{"type":"commonjs"}` を置いてから動かします。

## 確認

```bash
just native-vrt                  # 非表示のウィンドウで CPU ラスタライザと画素を比べる
just native-bench                # フレーム時間。"--no-vsync" で画面の更新を待たない
bash examples/smoke/native_vrt/verify-display.sh   # Linux: 表示したウィンドウと画面そのものも確かめる
```

ディスプレイのない Linux では `xvfb-run` と Vulkan ドライバ（lavapipe など）が必要です。
CI は Linux、Windows、macOS で表示したウィンドウまで確かめます。
