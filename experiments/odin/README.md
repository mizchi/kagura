# Odin で書いた core の一部

`core/` の一部を [Odin](https://odin-lang.org/) で書き直した実験。
MoonBit 版と同じ入力を与え、**計算結果がビット単位で一致すること**を正しさの基準にしている。
配布物ではなく、engine や game からは使わない。

## 移植した範囲

| Odin | 元の実装 | 内容 |
|---|---|---|
| `vector/` | `core/geom/vector` の `Vec2` | 2D ベクトル |
| `random/` | `core/random` | 乱数 |
| `timestep/` | `core` の固定時間ステップ | 更新回数と補間係数の計算 |
| `physics2d/` | `core/physics2d` | 広域・詳細の衝突判定、TGS Soft ソルバ、ジョイント、CCD、スリープ |

移植していないもの:

- `core/` の残り（`physics3d`、`math3d`、`collision3d`、`inputstate`、`grid2d` など）
- `physics2d` のうち、外部 module の `mizchi/terrain` に依存する地形の問い合わせ（`query.mbt`）と、
  テストだけが使う古い API（`resolve_velocity2d` など）
- 描画、入力、音声。ゲームは動かない

## 実行

Odin が必要。`PATH` に無ければ環境変数 `ODIN` に実行ファイルのパスを入れる。
wasm のビルドには `wasm-ld` も使う。CI には Odin が無いので、CI では確認していない。

```bash
just odin-test              # 単体テスト
just odin-compare           # MoonBit 版とのビット比較
just odin-compare --bench   # 比較のあと速度も測る（約 1 分）
```

確認した環境は x86_64 Linux の Odin `dev-2026-12-nightly:0cb00f8` だけ。

## ビット比較

`moonbit/` と `native/` は同じシーンを同じ順序で組み立て、30 フレームごとに全 body の位置、
速度、角度、角速度、スリープ状態のハッシュを出力する。`compare.mjs` がこれを突き合わせる。

| 比較 | 結果 |
|---|---|
| Odin native と MoonBit native | 69 / 69 一致 |
| Odin wasm と MoonBit JS | 67 / 67 一致（物理のシーンのみ） |

Odin 版の最適化は `-o:none`、`-o:minimal`、`-o:speed` のどれでも同じ結果になる。

比較が違いを見つけられることは、Odin 版の 38 か所を 1 つずつ書き換えて確かめた。
定数の変更、符号や順序の入れ替え、式の結合順の変更などで、38 件すべてが不一致になった。

### `sin` と `cos`

native と web の組み合わせを分けているのは、`sin` / `cos` の実装が実行環境ごとに違うため。
**MoonBit 版どうしでも、native と JS の結果は一致しない。** 角度を使う `hinge_64`、`tumble_60`、
`relax_60`、`overlap_48` で差が出る。リプレイを native と web の間で共有する場合は注意が必要。

Odin の wasm は、既定では自前の `sin` / `cos` を使う。ここでは JS の `Math` を呼び、
MoonBit JS と揃えている（`vector/vector.odin`）。

## 速度

1 ステップの時間（µs）。5 周のうち最も速い周回の値。

| シーン | MoonBit native | Odin native | MoonBit JS | Odin wasm | native の比 | web の比 |
|---|---|---|---|---|---|---|
| `step_pile_64` | 81.5 | 24.8 | 115.6 | 30.8 | 3.3x | 3.8x |
| `step_pile_256` | 358.4 | 116.6 | 552.3 | 144.8 | 3.1x | 3.8x |
| `step_pile_1024` | 1645.3 | 577.0 | 2475.1 | 676.9 | 2.9x | 3.7x |
| `step_scatter_1024` | 473.7 | 89.4 | 848.6 | 134.8 | 5.3x | 6.3x |
| `step_resting_256` | 207.1 | 61.5 | 309.5 | 83.1 | 3.4x | 3.7x |
| `step_rope_256` | 210.9 | 41.2 | 290.3 | 60.8 | 5.1x | 4.8x |
| `step_hinge_256` | 195.2 | 37.4 | 281.3 | 56.7 | 5.2x | 5.0x |

どのシーンも、Odin の最も遅い周回が MoonBit の最も速い周回より速い。
ただし、読むときは次の点に注意する。

- **言語だけの差ではない。** 下の設計の違いも含む。どちらがどれだけ効いたかは分けていない
- 共有の仮想マシンで測ったので、周回によって最大 2 倍ほど揺れる。他の処理の影響は
  遅くなる向きにしか出ないため、中央値ではなく最速の周回を使っている
- JS は動き始めが遅い。`step_pile_64` の 1 ステップは、最初の約 1000 µs から約 120 µs まで
  速くなる。どの実装も 200 ms 動かしてから測っている

## 設計の違い

計算の式と順序は MoonBit 版と同じ。データの持ち方は変えている。

- **body は配列の中で直接書き換える。** MoonBit 版は不変の構造体なので、ソルバ用の
  `VelocityState2D` に写してから計算し、書き戻している。Odin 版にはこの往復がない
- **表は `Pair_Table` の 1 種類。** MoonBit 版はグリッドのセル、見たペア、接触のキャッシュ、
  body の id にそれぞれハッシュ表を書いている。`Int64` のキーが JS で `BigInt` になるのを避けるためで、
  Odin にはこの制約がない
- **作業用の配列は `World` が持ち、毎フレーム使い回す。** 定常状態の `step` はメモリを割り当てない
  （テストで確認している）
- **`Vec2` は `[2]f64`。** 言語の演算子がそのまま使えるので、ソルバを成分ごとに展開していない

配列の境界チェックは有効にしたまま測っている。

## MoonBit 版と動作が違う箇所

存在しない body を指す距離ジョイントがあるとき、MoonBit 版は**それより後のジョイントに、
別のジョイントの `rest_length` を使う**。`core/physics2d/world.mbt` の `phase_solve_velocities` が、
スキップした分だけずれた番号で `joints_distance` を引くため。Odin 版は長さを拘束ごとに持つので
ずれない。比較のシーンには、この条件を含めていない。

次の動作は MoonBit 版と同じで、直していない。

- `AABBShape2D` の箱は、幅の広い床の中心から離れた場所に置くと回転し始め、床を抜ける。
  箱どうしの接触点を、2 つの中心の中点としているため。`OBBShape2D` と円では起きない
- `step(0)` を呼ぶと、接触している body の位置と速度が次の `step` で NaN になる。
  接触の柔らかさを `dt` で割って求めるため。ポーズ中は `step` を呼ばない
