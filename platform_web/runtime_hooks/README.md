# 描画の設定

描画先の画像とシェーダーの設定を、ブラウザと native に同じ呼び出しで渡す。レンダラーの起動前でもよい。

```moonbit
// 明るさが 1.0 を超える色を残し、輪郭を滑らかにする描画先。
@hooks.set_render_target_format(900, Rgba16Float)
@hooks.set_render_target_msaa(900, true)
// 裏面を描かず、深度が同じ面も描くシェーダー。省いた項目は既定のまま。
@hooks.set_shader_raster_state(105, cull=CullBack, depth_compare=LessEqual)
```

画面そのもの（id 0 と最後のコマンドの描画先）には効かない。

`dst_regions` は native や CPU ラスタライザと同じ規則で切り抜く。画面全体に描くなら `dst.width` と
`dst.height` を渡す。範囲の計算は `kagura_platform` の `regions` を native と共有する。

`clear_enabled=false` のフレームは、直前のフレームの色から描き始める。canvas は毎フレーム新しくなるので、
GPU 内にコピーを残す。コピーは初めて `clear_enabled=false` を使ったフレームから始まり、使わないゲームの
負荷は増えない。そのフレーム自身と、サイズが変わった直後は残す絵がないので `clear_color` で塗る。

wasm のホストには、`gfx_begin` の末尾に `clear_enabled`、`gfx_draw_begin` の末尾に `dst` の幅と高さ、
切り抜きの左・上・右・下が渡る。引数を読まないホストは、今までどおり全体に描く。

# カーソルの座標

ブラウザの `InputSnapshot.cursor_x` / `cursor_y` は Canvas の CSS ピクセルで届く。ページが Canvas を縮めて表示すると、ゲームの座標とずれる。

```moonbit
// ゲームの座標に直したカーソル位置。native では値をそのまま返す。
let (x, y) = @hooks.cursor_in_viewport(input, width=640.0, height=480.0)
// ページ上の Canvas の大きさ。native では None。
let size = @hooks.canvas_css_size()
```

# Webポインター入力

JS用の`WebPointerInput`はCanvasごとにマウス・タッチ・ペンの入力を保持し、共通UIの`UIPointerFrame`へ変換する。

JS以外のバックエンドでも型とメソッドは同じで、`poll`は`None`を返す。入力を`InputSnapshot`へフォールバックする処理を共通に書ける。

```moonbit
let pointer = @hooks.WebPointerInput::new(selector="#app")
// CSS上のCanvasサイズからゲームの論理座標へ変換する。
let frame = pointer.poll(width=game_width, height=game_height)
// Some(frame)ならUIModalLayer.handle_pointerやUIDragController.handle_pointerへ。
// Canvasのないヘッドレス実行ではNoneなのでInputSnapshotにフォールバックできる。
pointer.dispose()
```

押下・解放・取消はキューで保持し、フレーム間に完了した短いタップも押下→解放の順に消費する。移動は最新の小数座標を使い、補間しない。最初のポインターを解放まで所有し、別の指へ操作を移さない。ペンはTouch IDとして扱う。

Pointer CaptureでCanvasの外まで追跡し、`pointercancel`・Capture喪失・Esc・右クリック・ウィンドウのフォーカス喪失・非表示化で取消を通知する。非表示化とフォーカス喪失では未消費のクリックも破棄する。Canvasにフォーカスがある間はTab、Space、方向キーのブラウザ既定動作を抑止する。

同じCanvasへの再登録は入力とイベントリスナーを共有する。別のCanvasは独立する。`dispose()`は共有ハンドルを無効化してリスナーとCaptureを解放し、同じCanvasへ改めて登録できる。`@hooks.uninstall()`／`shutdown()`でも全バッファを解放する。

UIの入力スコープやゲームの合法手はこのホスト層へ持ち込まない。マウスとタッチを同じUI契約へ渡し、モーダル制御と実際の操作判定は共通UI／アプリ側が担当する。
