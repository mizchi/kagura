# mizchi/kagura_engine/fx3d

ワールド座標から残光や火花を組み立て、同じシェーダーでまとめて加算描画する。エフェクトの時刻や発生条件はゲームが管理する。速度や寿命を持つ粒子を継続的に更新するときは [particle3d](../particle3d/) を使う。

## 使い方

初期化時に `@gfx.new_shader_handle(id, @fx3d.shader_wgsl)` でシェーダーを作る。描画時はビューごとに `Batch` を作り、各エフェクトを追加する。色は RGB の `Vec3` で指定する。

```moonbit
let fx = @fx3d.Batch::new(camera.view_matrix())
fx.glow(center, 0.25, color)
fx.ribbon(16, color, fn(u) {
  { a: inner_edge(u), b: outer_edge(u), intensity: 1 - u }
})
fx.append_draw_command(commands, dst, shader, width, height, camera.view_projection_matrix())
```

- `ribbon` は 0 から 1 まで端点を含めてサンプルし、各時刻の 2 点を両面の帯でつなぐ。上の例では 17 組の点を使う。[VESPER の残光](../../examples/games/vesper/afterimage.mbt) は手首と剣の姿勢を過去にさかのぼって計算する。
- `glow` はカメラに正対する光、`streak` は方向のある光の筋、`sprite` は 2 本の半軸を指定する板ポリゴン。`burst` は進行度 0 以上 1 未満の間に閃光と火花を描く。[ハクスラの描画例](../../examples/games/hacknslash_3d/app/embers.mbt) では独自の減衰を使う。
- 既定の上限は 8192 頂点。板 1 枚に 4 頂点、帯には `2 × (分割数 + 1)` 頂点を使う。残りに収まらない板や帯は追加しない。空のバッチは描画コマンドを発行しない。
- 描画コマンドは頂点とインデックスの配列を参照する。`append_draw_command` はバッチごとに最後に 1 回だけ呼ぶ。
