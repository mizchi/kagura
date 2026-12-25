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

ゲームの保存(`services/saves.mbt`)は、ウィンドウを開く起動 hook だけが登録します。ゲームの native テストは上の互換経路を通るので、プレイヤーの保存を読み書きしません。フレームの撮影中も同じです。保存先は [playkit の説明](../playkit/README.md#保存)にあります。

## 描画

レンダラーは [`Milky2018/wgpu_mbt`](https://github.com/moonbit-community/wgpu-mbt)（wgpu-native v29）の上に MoonBit で書いています。
C（`host_stub.c`）に残っているのは、ウィンドウハンドルの取得、`wgpu_mbt` にないバインドグループの組み立て、
MoonBit の配列のアドレスと参照数、ファイルとフォントの読み書き、音声だけです。

| ファイル（`gfx_wgpu_native/`） | 役割 |
|---|---|
| `images.mbt` | 画像の登録と部分更新。ウィンドウを作る前から使える |
| `plan.mbt` | `DrawTrianglesCommand` を 1 フレーム分の頂点と描画のまとまりに変える |
| `packed.mbt` | 1 フレーム分の頂点とインデックス。GPU が読む形で書き、コピーせずに渡す |
| `program.mbt` | コマンドが持つ WGSL シェーダー。頂点配置とバインドの読み取り、パイプラインの作成 |
| `static_geometry.mbt` | 変わらないメッシュの登録。GPU に置いたまま使い回す |
| `target.mbt` | 画面以外の描画先と深度バッファ |
| `renderer.mbt` | まとめた描画をパスに分けて GPU へ送る。サイズ変更、垂直同期、読み戻し |
| `runtime_bridge.mbt` | ウィンドウ、入力、レンダラーを 1 つにまとめ、`hooks_native.mbt` に渡す |
| `screenshot.mbt` | 最後のフレームを BMP で保存する |

- 三角形数の固定上限はなく、GPU の `maxBufferSize` が上限です。超えたフレームは表示せず、理由を出力します。
- 2D の色は頂点属性です。2D のパイプラインはブレンドの種類と描画先の形式ごとに 1 つだけ作ります。
- 2D の結果は CPU ラスタライザ（`engine/raster`）に合わせます。sRGB 値のまま合成するため、
  サーフェスは非 sRGB 形式を優先します。sRGB 形式しか選べない環境では、テクスチャに描いてから
  画面へ写すので、結果は変わりません。未登録のテクスチャ id は白です。
- 各フレームは GPU 内のテクスチャへコピーするだけで、CPU が待つのは `runtime_read_pixels` や
  `save_screenshot` で読んだときだけです。
- WGSL（`@vertex` を含むシェーダー）を持つコマンドは、ブラウザ（`platform_web/host/kagura-gfx.js`）と
  同じ規則で描きます。頂点は 4・8・16 要素、バインド 0 が uniform、続くテクスチャは `src_image_ids` の順です。
  8 と 16 は 3D として扱い、深度を比べ、裏向きの面を描きません。
- 最後のコマンドの `dst` と id 0 が画面です。ほかの `dst` はテクスチャに描き、後のコマンドから
  同じ id で読めます。影やポストエフェクトはこれで動きます。
- `register_static_geometry` で登録したメッシュは一度だけ GPU へ送ります。ゲームが配列を
  手放すと、GPU 側も解放します。登録していないメッシュは毎フレーム送ります。
- 頂点の不整合やシェーダーのエラーがあるコマンドは、描かずに `skipped_draw_command_count()` で数え、
  理由を出力します。
- `dst_regions` の範囲だけに描きます。座標は `dst` のピクセルで、描画先の実寸が違えば比率で合わせます。
  画面全体に描くなら `dst.width` と `dst.height` を渡してください。固定の寸法を渡すと、ウィンドウを
  広げたときに端が欠けます。ブラウザも同じ規則です。
- `clear_enabled=false` のフレームは、直前のフレームの色を残して描き始めます。深度は毎フレーム初期化します。
  最初のフレームと、サイズが変わった直後は残す絵がないので、`clear_color` で塗ります。
  ブラウザも対応していますが、`clear_enabled=false` を初めて使うフレームには残す絵がありません。
- `web_runtime_hooks` の `set_render_target_format`（`Rgba16Float` で HDR）、`set_render_target_msaa`、
  `set_shader_raster_state`（カリング、深度の比較と書き込み）で、描画先とシェーダーの設定を変えられます。
  ブラウザと共通で、ウィンドウを作る前に呼べます。画面自体は常に 8 ビット、MSAA なしです。
- Linux は X11 だけに対応します。Wayland では XWayland 経由で GLFW が X11 を使う必要があります。

## フレーム時間

`just native-bench` は表示待ちを除いた CPU 時間を、記録（`record`）、転送と準備（`prepare`）、
`encode` に分けて出します。macOS では `--no-vsync` でも画面の更新を待つため、`frame` は
描画の重さを表しません。`gpu` にも表示待ちが混ざることがあるので、最小値を出します。
ゲームからは `runtime_frame_timing()` で同じ値を読めます。

Apple M5 での CPU 時間（2026-12-24、頂点を `packed.mbt` に書くようにした前後、4 回ずつ交互、中央値）:

| ケース | 前 | 後 | うち `record` |
|---|---:|---:|---:|
| 登録していないメッシュ、20 万頂点 | 4.87 ms | 1.87 ms | 3.65 → 0.65 ms |
| 登録したメッシュ、20 万頂点 | 0.45 ms | 0.54 ms | 0.04 → 0.03 ms（差なし） |

変わらないメッシュは `register_static_geometry` で登録するのが最も効きます。
1 コマンドの費用は約 1.2 µs です。続けて同じパイプラインやバッファを設定するのを省いても、
差は測れませんでした。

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
just native-vrt                  # 非表示のウィンドウで 2D を CPU ラスタライザと比べ、3D と描画設定の色を確かめる
just native-bench                # フレーム時間。"--no-vsync" で画面の更新を待たない
bash examples/smoke/native_vrt/verify-display.sh   # Linux: 表示したウィンドウと画面そのものも確かめる
```

ディスプレイのない Linux では `xvfb-run -a -s "-screen 0 640x480x24 -noreset"` と Vulkan ドライバ（lavapipe など）が必要です。
CI は Linux、Windows、macOS で表示したウィンドウまで確かめます。
