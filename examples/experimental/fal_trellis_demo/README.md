# fal_trellis_demo

画像から GLB を生成し、その結果を Kagura 上で確認する example です。
当初は `fal-ai/trellis-2` 専用でしたが、現在は複数の生成モデルを `--model` で選べます。既定は Tripo H3.5 です。

## 起動

```sh
just dev fal_trellis_demo
```

既定では `./assets/generated/open-chest-tripo.glb` を表示します。

| クエリ | 内容 | 既定 |
|---|---|---|
| `asset` | 表示する GLB（例: `./assets/generated/your-model-tripo.glb`） | `open-chest-tripo.glb` |
| `yaw` | カメラの水平角（度）。撮影で別の面を見るときに使う | `30` |
| `hud` | `0` で HUD を隠す | `1` |
| `clip` | リグ付き GLB で再生する動きの番号 | `0` |
| `time` | その秒数のポーズで止める。撮影用 | なし（再生） |

モデルは最長辺をそろえて地面に置き直します。ベースカラーのテクスチャは、GLB 内の最初の 1 枚を全メッシュに貼ります。
engine の glTF ローダーはテクスチャを読まないので、この処理は demo 側にあります。法線・粗さ・金属のテクスチャは使いません。

## リグ付きモデル

骨の入った GLB を渡すと、その動きを再生します。同梱の 3 体は Tripo H3.5 で生成し、Hyper3D Rigging で骨を付けたものです。

![リグ付きの人間・ドラゴン・ロボット](./assets/previews/rigged.gif)

| `asset` | 動き |
|---|---|
| `./assets/generated/human-tripo-rigged.glb` | `clip=0` 歩行、`clip=1` 待機 |
| `./assets/generated/robot-tripo-rigged.glb` | `clip=0` 歩行、`clip=1` 待機 |
| `./assets/generated/dragon-tripo-rigged.glb` | 羽ばたき（`game/avatar3d` で作成） |

- 頂点の変形は CPU で行います。スキン用シェーダーの骨の上限（64 本）を受けませんが、頂点数に比例して重くなります。
- ゲームで操作するところまで一度に行うには [画像から操作できるキャラクターを作る](../../../docs/tools/character-pipeline.md) を使います。
- リグの付け方とモデル別の結果は [サービス別の整形パターン](../../../docs/research/fal-3d-shaping-patterns.md#リギング) にあります。

## 生成

環境変数 `FAL_KEY` / `FAL_API_KEY` / `FAL_AI` のいずれかにキーを設定してください。生成は fal の課金 API を呼びます。

```sh
just fal-trellis-demo-generate-sample open-chest-reference '--preprocess isolate --faces 50000'
just fal-trellis-demo-generate path/to/image.png '--model meshy --faces 50000'
```

生成物は `assets/generated/<画像名>-<モデル名>.glb` に保存されます。

- `--faces` は目標の三角形数です。守られるかどうかはモデルによるので、結果の GLB で確かめてください。
- `--preprocess isolate` は背景を除いて余白をそろえます。
- `--preset hard-surface` と `--resolution` などの調整項目は `--model trellis` 専用です。

入力画像は、対象が 1 つで、白背景・影なし・斜め上から全体が見えるものが向いています。

## モデルの比較（2026-12-23）

`open-chest-reference.png`（蓋の開いた宝箱）を同じ前処理で 1 回ずつ生成した結果です。
目標は 5 万三角形、Low Poly だけ 4,000。所要時間は待ち行列を含みます。料金は当時の fal の表示価格です。

| `--model` | エンドポイント | 料金 | 時間 | 三角形数 | GLB | Kagura での表示 |
|---|---|---|---|---|---|---|
| `tripo`（既定） | `tripo3d/h3.5/image-to-3d` | $0.40 | 2:07 | 41,878 | 6.5 MB | 良好。正面が +X を向く |
| `meshy` | `meshy/v7.5/image-to-3d` | $1.20 | 1:08 | 50,000 | 4.7 MB | 良好 |
| `rodin` | `fal-ai/hyper3d/rodin/v2.5` | $0.40 | 11:04 | 50,000 | 12.8 MB | 良好 |
| `hunyuan` | `hunyuan-3d/v3.6/image-to-3d` | $1.40 | 6:36 | 208,106 | 12.8 MB | 良好。目標の約 4 倍の面数 |
| `seed3d` | `bytedance/seed3d/v3` | 約 $0.46 | 3:00 | 300,852 | 29.8 MB | 良好。下限が約 30 万面 |
| `lowpoly` | `hyper3d/lowpoly/image-to-3d` | $0.20 | 8:48 | 2,684 | 1.3 MB | 良好。輪郭は粗いが軽い |
| `trellis` | `fal-ai/trellis-2` | $0.30 | 1:15 | 47,190 | 3.0 MB | 蓋などに穴が開く |

すべて Kagura のビューアで、同じ向きから撮影しています（`yaw` は Tripo が 120、Trellis が 210、他は 30）。

| Tripo H3.5 | Meshy 7.5 | Rodin 2.5 | Hunyuan 3.6 |
|---|---|---|---|
| ![Tripo H3.5](./assets/previews/open-chest-tripo.jpg) | ![Meshy 7.5](./assets/previews/open-chest-meshy.jpg) | ![Rodin 2.5](./assets/previews/open-chest-rodin.jpg) | ![Hunyuan 3.6](./assets/previews/open-chest-hunyuan.jpg) |

| Seed3D 3.0 | Hyper3D Low Poly | Trellis 2 |
|---|---|---|
| ![Seed3D 3.0](./assets/previews/open-chest-seed3d.jpg) | ![Hyper3D Low Poly](./assets/previews/open-chest-lowpoly.jpg) | ![Trellis 2](./assets/previews/open-chest-trellis.jpg) |

- Trellis の出力は一部の面が裏返り、`doubleSided` を前提にしています。Kagura の 3D 描画は裏面を描かないため穴に見えます。カリングを切ると穴は塞がりますが、法線も逆なので明るさが合いません。
- 向きはモデルごとに違います。Trellis は同じ画像でも、生成のたびに前後が入れ替わりました。ゲームに置く前に向きを確認してください。
- どのモデルも蓋を独立したノードにはしません。開閉させる場合は [AIで開閉できる宝箱を作る](../../../docs/research/ai-3d-asset-pipeline.md) の方法を使います。
- 各モデル 1 回ずつの結果なので、品質の順位ではなく、組み込み時の注意点として読んでください。
- サービスごとのパラメータと生成後の加工は [サービス別の整形パターン](../../../docs/research/fal-3d-shaping-patterns.md) にまとめています。
