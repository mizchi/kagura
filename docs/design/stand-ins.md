# 仮モデルで組み、あとで差し替える

モデルがまだ無いうちに、仮のモデルを置いてシーンと遊びを作り、モデルができた役から1つずつ差し替える仕組み。差し替えはデータの1行で済み、シーンのコードは変えない。中核は [`game/avatar3d`](../../game/avatar3d/) の `Role`、実例は [`character_starter`](../../examples/demos-3d/character_starter/)（`kagura new --3d` の雛形にも入る）。

映画の準備で使うプリビズに当たる。簡単なモデルでカメラ、動き、長さを先に決め、そこから必要なものを割り出し、仕上がったものから置き換えていく（[プリビズから仕上げまでの段階](https://www.unrealengine.com/explainers/virtual-production/what-is-virtual-production?lang=en-US)）。

| 映画の段階 | ここでやること |
|---|---|
| プリビズ。粗いモデルで構図と長さを決める | ブロックと素体を役に当て、シーンを組む |
| テックビズ。撮影に必要なものを割り出す | `stand_ins` と `missing` で、要るモデル、大きさ、動きの一覧を得る |
| 仕上げ。できたものから置き換える | 配役を1行変える。仮と本番が混ざっていても動く |

## 進め方

1. **役を決める。** `assets/characters/index.json` の `cast` に、役の名前と大きさを書く。モデルは無くてよい。
2. **シーンを組む。** コードは役を名前で扱う。カメラは、役の身長と頭の高さから置く。
3. **足りないものを見る。** `kagura play . "wait 600" --observe state` で、仮のままの役と、足りない動きがわかる。
4. **差し替える。** `just character knight "--image knight.png --role rival --game ../my-game/public"`。手元のモデルなら、`characters` に足して、役の `character` を書き換える。門や宝箱は[道具を差し替える](#道具を差し替える)を参照。
5. **確かめる。** 同じテストと `kagura play` の操作を、そのまま使う。[絵コンテ](#絵コンテで見比べる)で、差し替えの前後を並べて見る。

## 配役

```json
{
  "version": 1,
  "characters": [
    {"id": "mannequin", "model": "./assets/characters/mannequin.glb", "height": 1.8, "motions": {}, "stand_in": true}
  ],
  "cast": {
    "player": {"character": "mannequin", "height": 1.8, "color": "#73bfff"},
    "rival": {"character": "mannequin", "height": 2.0, "color": "#ff7366"},
    "dragon": {"height": 3.0, "width": 4.0, "depth": 5.0}
  }
}
```

仮のものは2種類ある。

| 仮のもの | 使うとき | できること |
|---|---|---|
| ブロック（`character` を書かない役） | 道具、人型でないもの、大きさしか決まっていないもの | 歩く、向く、当たる。前には顔の目印が付く。動きは無い |
| 素体（`"stand_in": true` のモデル） | 人型 | 19種の共通モーションを再生する |

- `height` は、役を演じるモデルの身長になる。差し替えたモデルも、この高さに合わせて拡大・縮小する。省くと、モデルの `height` を使う。
- `width` と `depth` はブロックの大きさ。`width` を省くと `height` の 0.35 倍、`depth` を省くと `width` と同じになる。
- `color` は仮のモデルにだけ付く。役を見分けるためのもので、本番のモデルは自分の色のまま映る。
- 自動生成したモデルのように、使ってはいるが作り直すつもりのものにも `"stand_in": true` を付けておける。

モデルを読み込むまでの間と、読み込めなかったときは、ブロックが代わりに立つ。

## 道具を差し替える

門や宝箱のように骨の無いモデルも、人物と同じ手順で役に付く。シーンのコードは変えない。

```json
"characters": [
  {"id": "oak-gate", "model": "./assets/characters/oak-gate.glb", "height": 2.8, "motions": {}}
],
"cast": {
  "gate": {"character": "oak-gate", "height": 2.8, "width": 3.6, "depth": 0.5}
}
```

`just character` に `--kind prop` を付けると、三角形とテクスチャを減らして、この2か所を書く。骨は付けない。`--glb` で手元のモデルを渡すと、有料のサービスは使わない。

```sh
just character oak-gate "--glb oak-gate.glb --kind prop --role gate --game ../my-game/public"
```

| 項目 | 決まり |
|---|---|
| 動き | GLB に入っているアニメーションを名前で再生する。`avatar.play("open", playback=Hold)` で扉が開き、開いたまま止まる。扉や蓋は、別のノードにして回す |
| 動きが無いとき | `play` が `false` を返し、`missing` に名前が出る。ブロックのうちから `play("open")` を呼んでおけば、モデルに要る動きがわかる |
| 共通モーション | 使わない。人の体の動きなので、道具に `talk` を求めると `missing` に出る |
| 大きさ | 高さを役の `height` に合わせ、幅と奥行きはモデルの比率のまま。`--role` を付けて登録すると、ブロックの寸法と並べて表示する。合わないときは、役の `height` かモデルを直す |
| 当たり | ゲームが持つ。モデルを読み取って作ることはしないので、役の `width` と `depth` から決めておけば、差し替えても変わらない |
| 向き | 正面は +Z。ブロックでは目印の付いた面。違う向きのモデルは `--yaw` で回す |
| 色 | 材質ごとの色と、テクスチャ1枚。2枚目からのテクスチャは読まず、その部分は材質の色だけになる |

役の位置は、ブロックでもモデルでも、足元の中央。モデルが原点から離れて作られていても、`scene gate position` は同じ値を返す。

姿勢が変わらない間は、頂点を計算し直さない。閉じた門も、開いたままの門も同じ。

## 差し替えてもシーンが崩れないようにする

コードが特定のモデルの寸法を数字で持つと、差し替えたときに顔が画面から外れる。次の値を使って書く。

| 使わない | 使う |
|---|---|
| 目の高さ `1.4` | `avatar.head()`。骨 `Head` の高さ。無いモデルでは身長の 0.85 倍 |
| カメラまでの距離 `2.3` | 距離に `avatar.height() / 1.8` を掛ける |
| モデルに入っている動きの名前 | 共通モーションの名前。モデルに無い動きは `play` が `false` を返し、それまでの動きを続ける。止めるときは `stop` を呼ぶ |

`character_starter` の `lesson_wbtest.mbt` は、身長 1〜4 の役で同じシーンを流し、話している相手の顔が画面の帯の内側に入り、ほかの人に隠れないことを調べる。高さを数字で書いていたときは、相手を 1 にすると失敗した。

## 残っている仮のもの

`character_starter` の状態には次の2つが出る。

- `stand_ins`: まだ仮のモデルが演じている役。
- 役ごとの `missing`: 求められたのに、いまのモデルが持っていない動き。ブロックなら、本番のモデルに必要な動きの一覧になる。書き間違えた名前もここに出る。`idle`（立っている間の動き）はどのブロックにも出るが、道具には要らず、骨の無いモデルに替えると消える。

公開前の確認では、次の行をテストに加える。1つでも残っていれば失敗する。

```bash
kagura play . "expect state stand_ins == []" --save playtests/finished.json
```

## 絵コンテで見比べる

操作スクリプトの `storyboard` の行は、次に始まるシーンを最後まで流し、場面ごとに1枚ずつ撮って1枚のページに並べる。ブラウザは要らない。

```bash
# 仮のモデルのまま
kagura play . "hold left 40" "hold up 20" "key f" "storyboard storyboards/before"

# 役を差し替えたあと。前に撮ったものを横に並べる
kagura play . "hold left 40" "hold up 20" "key f" "storyboard storyboards/after beside storyboards/before"
```

指定したフォルダに、次のものを書く。

| ファイル | 内容 |
|---|---|
| `index.html` | 絵、カットの番号、始まりからの秒数、話し手、台詞を並べたページ。絵も中に入っているので、このファイルだけを人に渡せる |
| `01.png`、`02.png` … | 1枚ずつの絵 |
| `storyboard.json` | それぞれの絵が何を写しているか。あとで `beside` に指定したときに読む |

- 撮るのは、台詞ごとに1枚と、台詞の無いカットごとに1枚。カメラが着き、台詞が出そろい、人物の動きが終わった時点を選ぶ。
- 台詞は出そろったらすぐに Enter で送る。秒数はそのときの長さなので、読む時間は入らない。
- `beside` を付けると、シーン、カット、その中の順番が同じものを左右に並べる。台詞を直しても場所が同じなら並び、増えた場面と無くなった場面には印が付く。絵が同じなら、そう表示する。
- `beside` に同じフォルダを書くと、前回のものと比べてから置き換える。
- シーンの途中で止まったときは書かず、前回のものを残す。
- ページの先頭に、前と今のそれぞれで仮のままの役を書く。状態の `stand_ins` から読む。
- ゲームに要るのは、進行役の様子が読めること。playkit の `Cutscenes` か `canvas.cutscene` で描いていれば、ほかにすることは無い。自分で描くゲームは、`director.report()` を状態の `cutscene` に入れる。

写らないものがあれば、注意が出る。CPU が描けるのは、2D、playkit の `stage`、`@draw3d` の基本の陰影（`shader3d_lit*`）で、PBR、影、GPU で動かす骨、インスタンス描画は写らない。playkit のゲームなら、`--browser` を付けると WebGPU の絵で作れる。

## ほかのエンジンの方法

- Unreal の Sequencer では、シーンが生成するアクターのクラスを、[トラックを残したまま別のクラスに変えられる](https://dev.epicgames.com/documentation/en-us/unreal-engine/spawn-temporary-actors-in-unreal-engine-cinematics)。
- 同じく Sequencer の動的な割り当てでは、[編集中は仮のものを表示し、実行時に本物を割り当てる](https://dev.epicgames.com/documentation/en-us/unreal-engine/dynamic-binding-in-sequencer)。

どちらも、シーンが役を指し、だれが演じるかは別に決める。ここでも同じ分け方をした。違いは、割り当てを画面ではなくデータに書くことと、仮のまま残っているものを数えられること。

## 置き場所

| もの | 場所 | 理由 |
|---|---|---|
| 配役の読み取り、ブロック、`missing` | `game/avatar3d` | キャラクターの一覧を読む場所と同じ |
| 骨の無いモデルのノードを、骨として読む | `engine/gltf` の `jointed_model_from_gltf` | 動かす側は、骨の有無で分かれずに済む |
| `--role`、`--kind prop` | `scripts/character-pipeline.ts` | モデルを作って登録するコマンド |
| どの時点を撮るか | `core/cutscene` の `Director::report` | 台本の進み方を知っている |
| シーンを流して撮る順番、ページ | `core/playtest` と `cmd/playtest` | `kagura play` の操作と同じ |
| 役と役者の対応、読み込みの順 | ゲーム（`load.mbt`） | 役ごとに持つ状態が、ゲームによって違う |

## まだ無いもの

必要になった順に足す。

- **仮の台詞と仮の音。** 台詞にも仮の印を付け、`stand_ins` と同じように数える。声を入れると、待ち時間は声の長さで決まる。
- **背景。** 床や建物は、まだコードの箱で置いている。
