# 画像 → 3D 生成サービス別の整形パターン

2026-12-23 記録。[fal_trellis_demo](../../examples/experimental/fal_trellis_demo/README.md) で比べた 7 サービスについて、Kagura に置ける GLB にするまでの整形（入力画像、生成パラメータ、生成後の加工）をまとめる。

根拠は次の 3 種類で、混ぜずに書く。

- **実測**: 宝箱 1 個を各サービスで生成した GLB と、それを加工して Kagura で描画した結果。Tripo と Hunyuan は設定を変えて 2 回、他は記載がなければ 1 回の結果なので、別の題材では変わりうる。
- **仕様**: fal の公開スキーマに書かれている内容。動作は確かめていない。
- **推奨**: 上の 2 つからの判断。

## 早見表

| サービス | 面数の決め方 | 生成後の加工 | 向く用途（推奨） |
|---|---|---|---|
| Tripo H3.5 | `face_limit` を最初から目標値にする。1 万面でも崩れない | +X 向きを直す。後から削るなら 3 万面まで | 標準の小物 |
| Meshy 7.5 | `should_remesh: true` と `target_polycount` | 1 万面まで削減できる | 軽い小物、急ぎの試作 |
| Rodin 2.5 | `quality_mesh_option` の固定段階から選ぶ | 後からの削減は約 2 万面で止まる | 近くで見せる物 |
| Hunyuan 3.6 | 指定が効かない。`face_strict_mode` でも守られない | 後からの削減は約 8 万面で止まる | テクスチャ重視の置物 |
| Seed3D 3.0 | 下限が約 30 万面 | 必ず削減する。1 万面でも崩れない | 高密度の原本を残したい物 |
| Hyper3D Low Poly | `face_count`（200〜10,000） | ほぼ不要 | 多数並べる小物 |
| Trellis 2 | `decimation_target` を面数として渡す | 裏面を足す。前後の向きも確認する | 他が使えないときの代替 |

![加工後の描画](../../examples/experimental/fal_trellis_demo/assets/previews/shaped-comparison.jpg)

## 共通の手順

1. **入力**: 対象は 1 つ、白背景、影なし、斜め上から全体が見える画像にする。`--preprocess isolate` で背景と余白をそろえる。
2. **生成**: 目標の面数はできるだけ生成時に指定する。UV とテクスチャがその面数に合わせて作られるため。
3. **確認**: 三角形数、向き、穴を GLB と描画で確かめる。指定した面数は保証ではない。
4. **削減**: 頂点の結合 → 面の削減 → テクスチャの縮小、の順に行う。
5. **配置**: 向き、大きさ、接地をそろえる。

削減には glTF Transform 4.5.1 を使った。`--ratio` は「目標の面数 ÷ 元の面数」。

```sh
npx @gltf-transform/cli@4 weld in.glb welded.glb
npx @gltf-transform/cli@4 simplify welded.glb simplified.glb --ratio 0.2 --error 0.01
npx @gltf-transform/cli@4 resize simplified.glb out.glb --width 1024 --height 1024
```

### 削減の結果（実測）

`--error 0.01` で 1 万面を目標にした結果。テクスチャは 1024 px に縮めた。

| サービス | 元 | 削減後 | GLB | Kagura での見え方 |
|---|---|---|---|---|
| Meshy | 50,000 | 10,000 | 4.7 → 0.5 MB | ほぼ変わらない |
| Seed3D | 300,852 | 9,998 | 29.8 → 3.1 MB | ほぼ変わらない |
| Tripo | 41,878 | 10,000 | 6.5 → 1.4 MB | 陰影にむらが出る。2 万面でも少し残り、3 万面では見えない |
| Rodin | 50,000 | 19,570 | 12.8 → 5.0 MB | ほぼ変わらない。許容誤差を 0.05 にしても 18,954 で止まる |
| Hunyuan | 208,106 | 80,982 | 12.8 → 5.6 MB | ほぼ変わらない。許容誤差を 0.1 にしても 80,616 で止まる |
| Trellis | 47,190 | 9,999 | 3.0 → 0.8 MB | 元からある穴が広がる |

Hunyuan と Rodin は面数に対して頂点が多く（Hunyuan は 20.8 万面に 25.4 万頂点）、UV の継ぎ目が細かい。継ぎ目が削減を止めていると見ているが、切り分けてはいない。

### 原点と大きさ（実測）

| サービス | 最長辺 | 原点 | 正面 |
|---|---|---|---|
| Tripo | 1.0 | 中心 | **+X** |
| Meshy | 1.9 | 中心 | +Z |
| Rodin | 1.9 | 中心 | +Z |
| Hunyuan | 0.8 | **底面** | +Z |
| Seed3D | 2.0 | 中心 | +Z |
| Low Poly | 1.9 | 中心 | +Z |
| Trellis | 1.0 | 中心 | **生成のたびに +Z と -Z が入れ替わる** |

実寸ではないので、ゲーム側で必要な大きさに合わせる。デモの `fit_to_ground`（`fit.mbt`）は最長辺をそろえて接地させる。

## サービス別

### Tripo H3.5

```json
{ "face_limit": 10000 }
```

- 正面が +X を向く（実測）。+Z に向けるには Y 軸まわりに -90° 回す。
- **面数は生成時に指定する。** `face_limit: 10000` で作り直すと 8,236 面になり、4 万面から 1 万面に削ったときの陰影のむらは出なかった（実測）。GLB は 5.2 MB で、大半はテクスチャなので 1024 px に縮める。
- **`orientation: "align_image"` は正面を +Z にする設定ではない。** 入力画像の斜めの角度に合わせて、ノードの `matrix` に約 34° の Y 回転が入った（実測）。形状自体は +X 向きのまま。ゲーム用には既定のままにし、自分で -90° 回す。
- `KHR_mesh_quantization` を必須とする GLB が返る。Kagura では読めたが、別のツールに渡すときは対応を確認する。

### Meshy 7.5

```json
{ "should_remesh": true, "target_polycount": 10000, "target_formats": ["glb"] }
```

- `should_remesh` の既定は `false` で、`target_polycount` は再メッシュしたときの目標値（仕様）。両方を渡すと、指定した 5 万面ちょうどになった（実測）。
- `target_formats` を省くと全形式を作る（仕様）。`["glb"]` に絞る。
- 法線・粗さ・金属のテクスチャは `enable_pbr: true` にしたときだけ付く（仕様）。Kagura のデモはベースカラーしか使わないので不要。
- 人型は `pose_mode` と `enable_rigging` でリグまで作れる（仕様、未検証）。

### Rodin 2.5

```json
{ "quality_mesh_option": "20K Triangle", "material": "PBR" }
```

- 面数は 2K / 20K / 50K / 150K … の固定段階だけ（仕様）。後からの削減が約 2 万面で止まるので、最初から小さい段階を選ぶ。
- `material` は `PBR` にする。`Shaded` は陰影を焼き込むので、ゲーム側の光と二重になる（仕様）。焼き込まれた光が残るときは `texture_delight: true`（仕様、未検証）。
- 11 分かかった（実測）。試行錯誤には向かない。

### Hunyuan 3.6

```json
{ "texture_resolution": "2k" }
```

- **面数の指定は効かなかった**（実測）。`face_count: 50000` で 208,106 面、`face_count: 10000` と `face_strict_mode: true` で 274,948 面が返った。仕様では `face_strict_mode` が面数を強制することになっているが、少なくともテクスチャ付きの生成では守られていない。
- 生成後の削減も約 8 万面で止まる。1 万面級が必要なら別のサービスを選ぶ。
- `texture_resolution` の既定は 4k（仕様）。小物なら 2k で足りる。
- `bake_lighting` は既定の `false` のままにする。`true` は入力画像の影をテクスチャに残す（仕様）。

### Seed3D 3.0

```json
{ "geometry_quality": "low", "texture_resolution": "4k" }
```

- 最低の `low` でも約 30 万面、テクスチャは最低 4k で、そのままではゲームに重い。1 万面・1024 px まで削減する（実測: 29.8 → 3.1 MB）。
- 色はくすんで見えた（実測）。
- 背面・側面・上下の画像を別々に渡せる（仕様、未検証）。見えない面を指定したい題材の候補。

### Hyper3D Low Poly

```json
{ "face_count": 4000, "mesh_mode": "Raw", "material": "PBR" }
```

- **`material` の既定 `Shaded` は使わない。** ベースカラーが黒で、色が発光テクスチャに入るため、Kagura では真っ黒になった（実測）。
- `mesh_mode` の既定は四角形（仕様）。三角形にする `Raw` を指定する。
- 4,000 面の指定で 2,684 面だった（実測）。遠目や多数配置には足りるが、輪郭は粗い。

### Trellis 2

```json
{ "decimation_target": 50000, "texture_size": 2048 }
```

- `decimation_target` は仕様では頂点数だが、面数として働いた（実測: 25,000 の指定で 24,423 面）。
- 一部の面が裏返って出力される。Kagura は裏面を描かないので穴になる（実測）。
- **直し方**: 全三角形の裏返しコピーを、法線も反転して足す。穴が塞がり、明るさも合った（実測）。三角形は 2 倍になるので、先に削減する。1 万面に削ってから足すと 19,998 面・1.4 MB。
- 前後の向きが生成のたびに変わる（実測）。置く前に毎回確認する。

裏面を足すスクリプト（`npm i @gltf-transform/core@4 @gltf-transform/extensions@4` が必要）:

```js
// Adds a reversed copy of every triangle, with negated normals.
import {NodeIO} from '@gltf-transform/core';import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
const [,,src,dst]=process.argv;const io=new NodeIO().registerExtensions(ALL_EXTENSIONS);const doc=await io.read(src);
for(const mesh of doc.getRoot().listMeshes())for(const prim of mesh.listPrimitives()){
  const idx=prim.getIndices().getArray();const n=prim.getAttribute('POSITION').getCount();
  for(const name of prim.listSemantics()){const a=prim.getAttribute(name),v=a.getArray(),s=name==='NORMAL'?-1:1;const out=new v.constructor(v.length*2);out.set(v);for(let i=0;i<v.length;i++)out[v.length+i]=v[i]*s;a.setArray(out)}
  const out=new Uint32Array(idx.length*2);out.set(idx);for(let i=0;i<idx.length;i+=3){out[idx.length+i]=idx[i]+n;out[idx.length+i+1]=idx[i+2]+n;out[idx.length+i+2]=idx[i+1]+n}
  prim.getIndices().setArray(out)}
for(const m of doc.getRoot().listMaterials())m.setDoubleSided(false);
await io.write(dst,doc);
```

## リギング

2026-12-23 記録。人間・ドラゴン・ロボットの画像を 7 サービスで 1 回ずつ 3D にし、`hyper3d/rigging` で骨を付けて Kagura で動かした。

![リグ付きの人間・ドラゴン・ロボット](../../examples/experimental/fal_trellis_demo/assets/previews/rigged.gif)

### 手順

この手順は `just character` で自動化した。使い方は [画像から操作できるキャラクターを作る](../tools/character-pipeline.md) にまとめている。

1. **入力画像**: 腕・脚・翼を体から離した姿にする。人型は正面向き、四つ足は 4 本とも見える斜め向き。
2. **生成**: 2 万面を目標にする。
3. **向き**: 正面を +Z、上を +Y にそろえる。リグ側は向きを直さない（仕様）。
4. **削減**: 3 万面以下、テクスチャ 1024 px にする。頂点の変形は面数に比例して重くなる。
5. **リグ**: 次の設定で送る。

```json
{
  "model_url": "...",
  "bone_template": "human",
  "skinning_method": "core",
  "animation_presets": ["human_000089", "human_000090"],
  "in_place": true,
  "geometry_file_format": "glb"
}
```

- **`skinning_method` は `core` にする**（実測）。既定の `shell` は、腰に近い手と胴を一緒に動かし、面が大きく伸びた。歩行の 1 コマで伸びた三角形は次のとおり。

| モデル | `shell` | `core` |
|---|---|---|
| Trellis の人間 | 453 | 0 |
| Meshy の人間 | 200 | 0 |

- `bone_template` は人型なら `human`、翼のある四つ足なら `dragon`。人型は指まで含めて 52 本、ドラゴンは翼・尾・あごを含めて 39 本になった（実測）。骨の名前はモデルが違っても同じなので、1 つの動きを使い回せる。
- 動きのプリセットは `hyper3d/rigging/animations` で一覧できる。人型は 264 種。**ドラゴン用はない**ので、`game/avatar3d` で骨の名前を指定して羽ばたきや歩行を作った。
- 1 頂点に最大 8 本の骨が付く。Kagura は重い 4 本を使い、合計が 1 になるように直す。

### モデル別の結果（実測）

| モデル | 題材 | 生成時間 | 生成時の三角形 | リグ後の三角形 | リグ時間 | 伸びた三角形 |
|---|---|---|---|---|---|---|
| Tripo H3.5 | 人間 | 3:35 | 19,960 | 19,960 | 0:33 | 0 |
| Tripo H3.5 | ドラゴン | 1:58 | 19,452 | 19,452 | 0:24 | — |
| Tripo H3.5 | ロボット | 2:10 | 19,304 | 19,304 | 1:46 | 0 |
| Meshy 7.5 | 人間 | 1:09 | 20,000 | 20,000 | 0:57 | 0 |
| Meshy 7.5 | ドラゴン | 1:41 | 20,000 | 20,000 | 0:57 | — |
| Meshy 7.5 | ロボット | 1:01 | 20,000 | 20,000 | 1:13 | 0 |
| Rodin 2.5 | 人間 | 21:07 | 20,000 | 20,000 | 0:41 | 0 |
| Rodin 2.5 | ドラゴン | 22:31 | 20,000 | 20,000 | 0:28 | — |
| Rodin 2.5 | ロボット | 22:21 | 20,000 | 20,000 | 1:05 | 0 |
| Hunyuan 3.6 | 人間 | 4:36 | 73,670 | 61,467 | 1:46 | 7 |
| Hunyuan 3.6 | ドラゴン | 4:07 | 49,988 | 29,999 | 0:37 | — |
| Hunyuan 3.6 | ロボット | 4:22 | 59,730 | 33,046 | 1:25 | 4 |
| Seed3D 3.0 | 人間 | 2:18 | 300,000 | 30,000 | 1:50 | 0 |
| Seed3D 3.0 | ドラゴン | 3:31 | 300,596 | 29,998 | 1:25 | — |
| Seed3D 3.0 | ロボット | 2:53 | 302,526 | 29,996 | 1:58 | 0 |
| Low Poly | 人間 | 19:28 | 6,196 | 6,196 | 0:28 | 0 |
| Low Poly | ドラゴン | 22:10 | 5,509 | 5,509 | 0:24 | — |
| Low Poly | ロボット | 21:08 | 6,908 | 6,908 | 1:05 | 0 |
| Trellis 2 | 人間 | 0:53 | 19,642 | 19,642 | 0:37 | 0 |
| Trellis 2 | ドラゴン | 1:38 | 19,790 | 19,784 | 1:17 | — |
| Trellis 2 | ロボット | 1:01 | 19,925 | 19,925 | 1:01 | 0 |

生成時間とリグ時間は待ち行列を含む。

「伸びた三角形」は、歩行と待機の 6 コマのうち最も多い数。ドラゴンは動きが GLB に入っていないので数えていない。元の 4 倍を超え、身長の 3% より長くなった三角形を数えた。

![21 体の動きの 1 コマ](../../examples/experimental/fal_trellis_demo/assets/previews/rigged-comparison.jpg)

- **Hunyuan の人間は、生成の時点で頭と足が欠けていた。** ロボットの頭と肩も角ばった。`face_count: 50000` を指定した 1 回だけの結果で、指定が原因かは確かめていない。
- **Tripo の正面は題材で変わった。** 人間とロボットは +X、ドラゴンはほぼ -Z で、さらに 12° ずれていた。ドラゴンは Hunyuan と Seed3D も +X を向いた。向きは 1 体ずつ確認する。
- Rodin と Low Poly は 1 体に 19〜23 分かかった。
- Low Poly は `face_count: 6000` で 5,509〜6,908 面。他の約 3 分の 1 の軽さで歩行も崩れない。ロボットの腕と脚の丸い部品には、面が欠けて見える所がある。
- 斜めにずれたモデルは、左右対称になる角度を計算して直した。
- 翼を大きく下げると、付け根の面が伸びて見える。

## どのサービスでも残る作業

- **色**: `engine/gltf` のローダーはテクスチャを読まない。デモのようにベースカラーを自分で登録する。
- **ノードの `matrix`**: `kagura_engine` 0.8.0 までの `engine/gltf` は `matrix` を無視するので、`matrix` で回転を持つ GLB（Tripo の `align_image` など）は回転が抜けて表示される。修正は [#89](https://github.com/mizchi/kagura/pull/89)。
- **可動部品**: 蓋などを独立したノードで返すサービスはなかった。動かす物は [AIで開閉できる宝箱を作る](./ai-3d-asset-pipeline.md) の方法を使う。
- **当たり判定**: 生成メッシュをそのまま使わず、箱などの単純な形を別に用意する（推奨）。

## まだ試していないこと

- 上で「未検証」とした設定。
- 植物、薄い布や紐の題材。
- `meshy/rigging` など、Hyper3D 以外のリグ。
- 複数方向の画像を渡す生成。
