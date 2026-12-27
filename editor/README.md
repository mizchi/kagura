# Kagura のアセット制作

ゲームを起動して停止・観察する用途は [Kagura Studio](studio/README.md#実行中のゲームを調べる) を参照。このページは素材を画面で作る・確認する場合の案内。

ゲームのシーン、モデル、モーションを画面で確認する入口は [Kagura Studio](studio/README.md)。リポジトリ直下で初回に `just studio-install`、以降は `just studio-dev` で起動する。コマンドから素材を合成して別のツールに渡すときは [アセットパイプライン](asset-pipeline/README.md) を使う。

## 作りたいものから選ぶ

| 作業 | 入力と成果物 | 実装・操作手順 |
| --- | --- | --- |
| モデルを手で編集する | Studio の Modeling ペーンでメッシュを選択・変形し、GLB を書き出す | [Studio Modeling](studio/modeling/README.md) |
| コードでモデルを作り、Blender や VLM で評価する | `ModelDocument` と評価方針から複数視点の画像を作り、GLB の再読込差分を確認する。椅子・棚・生物は共通エディタの作例 | [modeling3d](modeling3d/README.md) · [評価の手順](../docs/tools/vlm-modeling-runbook.md) |
| 生成済みモデルを確認する | Studio で GLB・glTF・OBJ を開く。モデルビューアは Models ペーンの描画実装。画像から GLB を生成する実験はモデル生成側にある | [Models ペーン](../docs/editor/model-assets.md) · [画像からの生成例](../examples/experimental/fal_trellis_demo/README.md) |
| キャラクターのモーションを作る | 生成した FBX の骨格トラックをゲームのリグに移し、Studio の Motions ペーンでクリップや命中時刻を確認する | [生成とリターゲット](../docs/motion-pipeline.md) · [再生とコマ送り](../docs/editor/motion-viewer.md) |
| 斬撃・爆発などの 2D 演出を作る | `just fx-builder` で形やタイミングを重ねて確認し、編集データ・ゲーム用レシピ・透過 PNG シートを保存する | [FX Builder](asset-pipeline/README.md#fx-builder) |
| ヒット・ガード・カード配置の 2D 演出を組み込む | イベントの位置、経過時間とレシピから枠・火花・連番を描く。生成したレシピとゲームが同じ描画処理を使う | [素材の合成](asset-pipeline/README.md) · [fx2d のプリセット](../engine/fx2d/presets.mbt) |
| 3D 粒子の発生を編集する | 発生位置・速度・寿命をトラックに設定し、タイムラインでプレビューする | [Effect Studio](effect-studio/README.md) |
| 着地音と砂埃を合わせる | モーション計測レポートの着地マーカー、PCM 音源、2D レシピを接続し、音付きプレビューと同期の計測結果を出す | [入力グラフ](asset-pipeline/example/landing/pipeline.json) · [再生・計測手順](asset-pipeline/README.md) |
| 参考動画の演出を比較する | 出来事と観測範囲を決め、明るさ・発光開始・持続を測る。同じ入力でレシピを差し替え、再録画して比較する | [映像からの抽出](../docs/research/reference-style/README.md) · [エフェクトの A/B](../docs/research/reference-style/factory/README.md) · [ヒットストップと打撃音の作例](../docs/research/aftershift/README.md) |

## 既存の素材を組み替える例

[カードの発光](asset-pipeline/example/pipeline.json) では、同じ PNG 連番を再利用して入力カーブだけを替える。[着地演出](asset-pipeline/example/landing/pipeline.json) では、同じ着地マーカーと砂埃を保って音源だけを替えられる。新しい生成ツールをつなぐときは、まず [実装済みの入力ポートと素材型](asset-pipeline/README.md) を確認する。`.kasset` が扱うモーション情報は時刻付きマーカーで、骨格アニメーションにはモーションビューアの `.kgrmotion` を使う。

画像変換や描画の実装を変更する場所は [asset-pipeline](asset-pipeline/) と [engine/fx2d](../engine/fx2d/)。測定条件と A/B の結果は [reference-style](../docs/research/reference-style/)、ゲーム固有の入力や発火条件は [各ゲーム](../examples/README.md) にある。
