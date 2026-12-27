# ゲームごとのファクトリー

Kagura はゲームの実装と、そのゲームを作り続ける工程を一緒に生成する。キットの作者は、ゲームのソース、試したい体験、必要な制作工程、成果物の受け入れ条件を定義する。生成後はゲームのリポジトリがそれらを所有する。初見試遊と判断の根拠を残す設計は [factory ハッカソン](https://github.com/mizchi/playground/tree/main/2026-12-01-software-factory-hackathon-recap) の試みを参考にした。

## 護衛のキットを動かす

MoonBit 1.0.0-rc1、Node.js 24 以上、pnpm、WebGPU ブラウザを使う。チェックアウトで `node scripts/prepare-moon-deps.ts`、続けて `moon install ./cmd/kagura` を実行してから次を実行する。

```sh
kagura new guard-trial --web --factory guard
cd guard-trial
pnpm install
pnpm factory
kagura dev
```

このキットは FATHOM の護衛を題材にした独立した短い戦闘。制作ファクトリーは「予告を読んで守ったら反撃の機会を作る」という依頼を `factory/recipe.json` に持つ。差し替えの単位は次の通り。

| パイプライン | 同梱の工程 | ゲームで使う成果物 |
| --- | --- | --- |
| modeling | 各キャラクターの形と色を読み、マスクを検査 | WebGPU で描画するピクセルモデル |
| effects | 色と持続時間を読み、範囲を検査 | 命中・防御時の発光 |
| motion | 踏み込み距離と時間を読む。別工程で移動量をゼロにもできる | 攻撃時の移動 |
| balance | 候補を用意し、基準版とともに MoonBit の戦闘処理で試遊 | 同じ二局面から始められる A/B |
| feedback | エフェクト工程から反撃可能の表示色を受け取る | 敵の予告、かばった結果、反撃可能の表示 |

モーションだけを一度交換する例。永続的に採用するときはレシピの `motion.use` を変更する。工程内の生成器だけを交換する場合はパイプライン定義の `steps` を編集する。

```sh
pnpm factory --use motion=factory/pipelines/reduced-motion.json
```

既定の工程はローカルで実行できる。設計を AI に任せる例は `pnpm factory --use balance=factory/pipelines/balance-ai.json`。認証済みの Codex CLI が依頼と既存値から反撃の候補値を返し、同じ戦闘処理で検査する。初見のプレイヤー役は画面と共通の公開情報から行動と予想を答える。編集役の引用を判断 ID と予想の原文に照合し、要改稿なら理由と記録を設計役に返して一度だけ試し直す。外部モデルや DCC ツールを使う工程では、そのゲームのキットに実行方法を含める。

## 試遊と改稿

`guard` は、守ると反撃で敵を倒せる待ち伏せと、敵に隙があり最初から攻めた方が仲間を守れる場面を比べる。機械検査はこの2局面から両方の初手を解決し、基準版・候補版の観測、選択、結果を ID 付きで保存する。Watch I と Watch II では同じ初手から2手目だけ敵の意図が変わり、反撃可能な状態でも防御を続けるか比べられる。AI 試遊とブラウザは同じ敵の行動順と MoonBit 関数を使う。A/B の割り当ては実行ごとに決まり、対応表はバランス工程の証拠に残る。

護衛キットの `encounter/v1` は、局面の `threat` で初手の意図を指定する。任意の `secondThreat` で2手目を上書きでき、3手目以降は2手目から攻撃と休息を交互に繰り返す。

敵の意図を最初に表示し、反撃可能なら攻撃の見込みダメージと敵 HP をその右に表示する。見込みダメージと実際の攻撃は同じ MoonBit の計算を使う。

人は同じ局面を A/B で遊び、「どの予告で初手を変えたか」を確かめる。**Record playtest** から選んだ版と理由を入力し、操作前後の観測を含む `review-<run>.json` を保存する。次稿の設計役にはこの記録と変更したい判断を渡す。実ゲームの遠征ログまで調べるときは、FATHOM の既存の[体験計測](../../game/experience/README.md)と[バランス実験](../../game/balance/README.md)も使える。

護衛キットでは、予告を同じ文に置き換えた対照試験と固定手順の比較を行った。実モデル3試行の判定、改稿が止まった理由、再実行方法は[設計品質の評価記録](../research/guard-design-quality/README.md)にまとめた。

## 新しいゲームに合わせる

`kagura new my-game --web --factory ./my-kit` は、汎用の Web 開発環境とパイプライン実行器へ、指定したキットのファイルを展開する。たとえば 3D ゲームなら、モデルを読み込む MoonBit ソース、GLB を生成するワーカー、対応する検査をキットにまとめる。必要なパイプラインの名前と個数はゲーム側で決める。

AI に新しいキットの設計を依頼するときは、「対象プレイヤー」「繰り返してほしい判断」「その判断が機能しない反例」を渡す。たとえば「足音を聴いて霧の中の仲間に近づく探索ゲーム。音量だけに従うと行き止まりに着く場面も欲しい」という依頼なら、候補には音源配置・移動・空間音響・試遊の工程が要る。設計役は各成果物をゲームのどこで読み、どう試遊するかまでをキットに含める。

2D の斬撃や爆発には [FX Builder の組み込み手順](../../editor/asset-pipeline/README.md#他のパイプラインに組み込む) を使える。`just fx-builder-kit` で作ったモジュールは、直前の工程か `needs: ["project"]` から編集データを受け取り、ゲーム用レシピをファイルまたは JSON の値で返す。[キットの作例](../../editor/asset-pipeline/example/builder/factory/recipe.json) では `project` 工程を差し替えても、表示側は同じ URL フィールドを読む。

3D キットを作る際には、既存の [Modeling 3D の GLB 出力](../../editor/modeling3d/README.md)、[Effect Studio のタイムライン](../../editor/effect-studio/README.md)、[モーションの生成・取り込み](../motion-pipeline.md)がワーカーの接続先になる。

キットの `kit.json` は同梱ファイルを列挙する。パスはキット基準で、`.template` で終わるファイルはその拡張子を外し、本文の `__PROJECT_NAME__` を生成先のモジュール名に置き換える。その他のファイルはバイナリも含めてそのままコピーする。元の Web 雛形と同名のファイルはキットが指定した実装を使う。

```json
{"version":1,"files":["main.mbt.template","web.ts.template","factory/recipe.json","factory/pipelines/model.json","factory/model.ts"]}
```

たとえばレシピにモデルだけを持つゲームは次のように書く。

```json
{
  "version": 1,
  "brief": "小さな画面でも味方のシルエットを読み分けたい",
  "pipelines": {
    "modeling": {"contract": "sprite/v1", "use": "factory/pipelines/model.json", "validate": "factory/model.ts"}
  }
}
```

パイプライン定義は同じ `contract` を宣言し、順に実行する `steps` と、入力にする他のパイプライン名の配列 `needs` を持つ。`validate` はレシピ側に置くため、生成器を交換してもゲームが必要とする条件は維持される。検査モジュールの `validate(contract, value)` は不適合を例外で知らせる。

```json
{"contract":"sprite/v1","steps":[{"module":"factory/model.ts","export":"generate"}]}
```

- `read` はプロジェクト相対の JSON を読む。`module` は同じプロジェクトの ESM 関数を呼び出す。`command` は実行ファイル名と引数の配列をシェルを介さず起動する。
- ワーカーは `{version, brief, pipeline, contract, inputs, previous, instruction}` を受け取る。`inputs` は依存先の最終値、`previous` は直前の工程の値。戻り値は `{value, evidence?}`。外部コマンドは標準入力・標準出力で同じ JSON を受け渡す。GLB・テクスチャなどを生成するツールは工程専用の `assetDir` に書き、`assetBase + ファイル名` を値に含める。後続工程は `assetRoot` から同じ実行の中間ファイルを読める。検証後に資材を `public/factory-assets/<run>/` へ配置するので、Vite の開発・静的ビルドで参照できる。
- パイプラインに `reviseFrom` を指定すると、後の工程が `needsEdit` と証拠を返したとき、指定した工程番号（1 始まり）から一度だけ改稿できる。実行器は未知の依存、循環、出力契約の不一致を工程開始前に検出する。各工程の値・証拠と終了理由を `.factory-runs/<run>/` に記録する。全工程が通ると `factory-output.json` を一括で置き換える。ゲームのブラウザ側はこのファイルをインポートして成果物を使う。
