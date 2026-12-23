# scene3d

シーングラフ、メッシュアセット、カリング、GPUスキニングの描画を提供する。
公開APIは `pkg.generated.mbti` を参照。

## 姿勢を一度だけ生成して共有する

`BakedSkinningClip` はスキニング行列の有限キャッシュ。
`new(skeleton, animation_clip, frame_count)` はアニメーションクリップをサンプルし、
`from_pose_sampler(skeleton, frame_count, sampler)` は手続き的に作った姿勢を取り込む。
両方とも同じ階層変換・逆バインド行列の処理とキャッシュを使う。

```moonbit
// アセット初期化時だけ実行。samplerはボーン数と同じ長さのローカル姿勢を返す。
let poses = @scene3d.BakedSkinningClip::from_pose_sampler(skeleton, 48, sample_rest_pose)
// 再生中はキャッシュの参照だけ。同じindexの個体はインスタンス描画を共有できる。
let matrices = poses.matrices(index)
```

手続き的なsamplerは0から順に、`max(frame_count, 1)` 回だけ呼び出される。
作業用の姿勢配列を使い回してよい。次の呼び出しより前に行列へ変換する。
アニメーションクリップの場合は最低2サンプルとし、開始・終了時刻の両方を含む。

`frame_index(phase)` は0〜1の位相を最も近い共有姿勢へ量子化する。
`matrices(index)` は範囲外のindexを端へクランプし、保存済みの行列配列を返す。
この配列は読み取り専用として扱い、個体ごとに変更しない。

敵の警戒状態、立ち上がりの時間、骨格固有の座り・伏せの角度はゲームやアセット側が所有する。
ASHEN REALMSでは二足・ゾンビ・狼の待機姿勢をこのAPIで生成している。

## シーンをデータとして確かめる

`SceneRoot::snapshot(camera~)` はワールド座標の位置・回転・向き付きの箱を持つ
`Scene3DSnapshot` を返す。`check()` が NaN・非単位回転・scale 0・視野外・
subject 同士の重なりを返し、`distance(a, b)` / `overlaps()` / `raycast(origin, dir)` が
配置を問い合わせる。ゲームのテストで直接使える。

```moonbit
let snap = root.snapshot(camera~)
assert_eq(snap.check().length(), 0)
assert_true(snap.distance("world/player", "world/door").distance > 0.5)
```

描画のたびに `publish_scene3d_snapshot_lazy(fn() { root.snapshot(camera~) })` を呼ぶと、
`just render` と `kagura scene3d` がファイルとして読める（JS のみ。読まれたときだけ作る）。
カメラを渡した snapshot は `pick(x, y)`（画像上の点にあるメッシュを近い順に返す）と `outline(path)`（箱の辺の投影）にも答え、Studio の 3D 選択はこれを使う。

`SceneRoot` を使わず描画コマンドを自分で組み立てるゲームは、描いた行列とメッシュを `DrawnScene` に記録して `publish()` を呼ぶと、同じ snapshot を公開できる。
