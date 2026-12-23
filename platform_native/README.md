# Native platform integration

トップレベルの `platform_native/` に配置した native host の統合 module です。
既存の import 名は `mizchi/native_runtime_hooks` を使用します。

`platform/` の `DesktopNativeHooks` に従ってウィンドウ・入力を接続し、
wgpu-native、音声、フォントの hook も起動時に結線します。
`PlatformDriver` や入力の共通型は `mizchi/kagura_platform` が所有します。

ルートと各 example/editor の `moon.work` から参照します。この module の
`moon.work` でも依存をローカル解決できます。native の prebuild は
`../scripts/moon-prebuild-native-link-flags.cjs` を使用します。

`gfx_wgpu_native/` は GPU・GLFW・音声 FFI と backend state を所有します。
`capture/` は engine のキャプチャデータをファイルへ出力する native adapter です。
両方ともこの module の prebuild を共有し、engine からは import しません。

`services/` は GPU 初期化不要の時計・ファイル I/O。native の起動 hook と Web hook の native 互換経路が、ゲーム状態の構築前に登録します。`fetch_bytes` のファイル読み取りもここで登録します。

## 2D 描画

`hooks_native.mbt` は 2D の `DrawTrianglesCommand` を `gfx_wgpu_native/draw_plan.mbt` の
頂点・インデックス・バッチ列に貯め、フレームの最後に 1 回の FFI で渡します。
列の並びは `wgpu_native_stub.c` の `moonbit_payload_vertex` / `moonbit_draw_batch` と
揃えてください。三角形数の固定上限はなく、GPU の `maxBufferSize` が上限です。

- 色は頂点属性です。パイプラインはサーフェス形式とブレンドの組ごとに 1 つだけ作ります。
- 結果は CPU ラスタライザ（`engine/raster`）に合わせます。sRGB 値のまま合成するため、
  サーフェスは非 sRGB 形式を優先します。sRGB 形式しか選べない環境では合成がリニア空間に
  なり、半透明の部分だけ CPU ラスタライザより明るくなります。未登録のテクスチャ id は白です。
- 各フレームは GPU 内のバッファへコピーするだけで、CPU が待つのは `runtime_read_pixels` や
  `save_screenshot` で読んだときだけです。
- 3D コマンド（`vertex_stride_hint` が 4 以外）は未対応です。描かずに
  `skipped_draw_command_count()` で数え、最初の 1 回だけ警告します。
- 出力先は常に画面です。`dst` / `dst_regions`（シザー）/ `clear_enabled=false` は反映しません。

`just native-vrt` が、同じコマンドを native wgpu と CPU ラスタライザで描いて画素を比べます。
ディスプレイのない Linux では `xvfb-run` と Vulkan ドライバ（lavapipe など）が必要です。
