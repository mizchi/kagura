# カットシーンの設計

> 状態: 設計（未実装）。2026-12-25。下の API は試作で動かしたもの。中核のテストは js と native、`examples/demos-3d/character_starter` に入れたシーンは js（`kagura play` と WebGPU の画面）で確かめた。

ゲームの途中で操作を限定し、カメラと登場人物を動かして見せるシーンを、コードで書けるようにする。

## いま足りないもの

| 必要なこと | いまの状態 |
|---|---|
| 操作の限定 | 入力を選んで通す仕組みがない。ゲームごとに `if` で囲むしかない |
| カメラ | `FPSCamera` / `OrbitCamera` / `SmoothCamera` はあるが、別のカメラへ切り替えて戻す仕組みと、2 つの `Camera3D` の補間がない |
| 進行 | playkit の `Reel` は品目を順に見せるだけ。`Timeline` は 1 本の再生時間、`SceneManager` は画面全体の切り替え |
| 飛ばす | 途中でやめたときに、最後まで見た場合と同じ状態にする決まりがない |

## 書き方

シーンは手順の並びで、上から順に読む。時間がかかるのは `wait`、`line`、`until` だけで、ほかは始めたらすぐ次へ進む。

```moonbit
fn Game::lesson(self : Game) -> @cutscene.Cutscene[Camera3D] {
  let scene : @cutscene.Cutscene[Camera3D] = @cutscene.Cutscene::new("lesson")
  scene
  // 肩越しにコーチを映す。30 tick かけてゲームのカメラから移る
  ..shot(blend=30, (cam, _) => cam.framing(beside(self.coach), head(self.coach), fov=0.6))
  ..line("よく来た。相手を紹介しよう。", by="コーチ")
  // 相手へカットし、150 tick かけて寄る。その間に相手が歩いてくる
  ..shot(over=150, (cam, t) => cam.framing(near(rival, t), head(rival)))
  ..during(120, t => rival.position = start.lerp(mark, t))
  ..wait(120)
  ..cue(() => rival.play("roll", Once))
  ..line("3回当てれば倒せる。", by="コーチ")
  ..fact(() => rival.health = 3)
}
```

| 手順 | 動き | 飛ばしたとき |
|---|---|---|
| `wait(ticks)` | 待つ | 待たない |
| `line(text, by?, ticks?)` | 台詞を出す。`ticks` がなければ、決定キーまで待つ | 出さない |
| `until(name, 条件, limit~)` | ゲームの状態を待つ。`limit` を過ぎたら進み、名前を記録する | 待たない |
| `shot((cam, t) => …, blend?, over?)` | カメラを替える。次の `shot` まで続く。`blend=0` はカット | 映さない |
| `during(ticks, t => …)` | 0 から 1 まで毎 tick 呼ぶ。手順は先へ進む | 1 だけ呼ぶ |
| `cue(f)` | 見せるだけのこと（音、動作、粒子） | **しない** |
| `fact(f)` | 終わったあとも残ること（所持品、体力、扉、見たという印） | **必ず 1 回する** |
| `allow(control)` | 許す操作を変える | — |

`beside`、`near`、`head` は、人物の位置から目の位置を求めるゲーム側の関数。

時間はすべて 60 Hz の tick で数える。Studio で止めれば一緒に止まり、`kagura play` では毎回同じ結果になる。

## ゲームへの組み込み

直すのは 3 か所。

```moonbit
// 1. update の先頭: シーンを進め、通してよい入力だけを残す
self.director.step(advance=down(key_space), skip=down(key_escape))
let input = self.gate.filter(input, match self.director.control() {
  Free | Move => Everything
  Look => Only(keys=['Q', 'E'], pointer=true)
  Locked => Nothing
})

// 2. 始めるところ
self.director.play(self.lesson())

// 3. draw: ゲームのカメラを渡し、映すカメラを受け取る
let camera = @devtools3d.view_camera(self.director.view(self.camera(aspect)))
```

状態は `director.report()` を `state` に入れて公開する。操作のテストは今ある行だけで書ける。

```text
expect state cutscene.id == lesson
until state cutscene.playing == false within 900
hold escape 40
```

## 決めたこと

### 飛ばしても、最後まで見たときと同じ状態になる

`cue` と `fact` を書き分け、飛ばしたときは残りの `fact` と `during` の終点だけを、本来の時刻の順に実行する。カメラはすぐゲームに戻る。

ほかのエンジンでは、ここが書き手の責任になっている。Godot の `AnimationPlayer` は、[シークで飛び越えたイベントを実行しない](https://docs.godotengine.org/en/4.1/classes/class_animationplayer.html)。Unity の Timeline は、[途中から再生したときに信号を出すかを `Retroactive` で個別に指定する](https://docs.unity3d.com/Packages/com.unity.timeline@1.8/api/UnityEngine.Timeline.SignalEmitter.html)。Celeste は、[`OnEnd` で `WasSkipped` を見て最終状態を作り直す](https://github-wiki-see.page/m/EverestAPI/Resources/wiki/Creating-Custom-Events)。

書き間違いはテストで見つける。すべての tick で飛ばして、終わりの状態を比べればよい。試作では 199 通りがすべて一致し、`fact` を 1 つ `cue` に書き換えると 169 通りで不一致になった。この検査は、シーンを足すときに 1 行で書ける関数として用意する。

### 操作は「許す範囲」で限定する

`Locked`（台詞送りと飛ばすだけ）、`Look`（見回せる）、`Move`（歩きながら聞く）、`Free` の 4 段階。どのキーがそれに当たるかはゲームが決める。Unreal の Sequencer も、[移動と視点の入力を別々に止められる](https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-engine-sequencer-movie-tool-overview)。

- 押したままのキーは、離すまでゲームに渡さない。試作でこれを外すと、台詞送りの Space を押したままシーンが終わった瞬間に、プレイヤーが約 1 m 跳んだ。
- 移動のキーは例外として指定できる（`InputGate::new(carry=[…])`）。終わった直後から歩き続けられる。
- 始めたときに押していたキーでは、最初の台詞は送られない。
- 飛ばすのは長押し（既定 36 tick）。誤操作を避けるため。

### カメラは、描くときに重ねて求める

`director.view(camera)` は、ゲームのカメラを受け取って、映すカメラを返すだけで、何も書き換えない。何度描いても結果は変わらず、狙いや移動方向の計算はゲームのカメラのまま動く。

- `shot` の関数は毎回呼ばれるので、動く人物を追える。引数にゲームのカメラが入り、縦横比や描画距離を書き直さなくて済む。
- 補間は、位置は直線、向きは方位と仰角を別々に行う。最短の回転で補間すると、振り返る途中で地面を向く。試作のテストで見つかった。
- 遠近法と平行投影の間は補間できないので、カットにする。
- シーンの終わりは、カメラがゲームに戻り終えたとき。戻る途中で操作を返すと、カメラ基準の移動方向が動いている間に変わる。
- 次のシーンが待っていれば、カメラも帯も戻さずに続ける。

### 止まったままにならない

`until` には必ず上限を付ける。間に合わなければ先へ進み、`director.overdue()` に名前が残る。テストでは空であることを確かめる。

### ゲームに任せること

- **世界を止めるか**: 敵や制限時間を止めるかはゲームが決める。`director.is_playing()` を見て、その分の処理を飛ばす。
- **選択肢**: 手順の中では分岐しない。シーンを分け、選んだ結果で次のシーンを `play` する。続けて再生されるので、間は途切れない。
- **保存**: シーンの途中は保存しない。見たという印は `fact` で付ける。

## 置き場所

| 置くもの | 場所 | 理由 |
|---|---|---|
| `Cutscene`、`Director` | `core/cutscene` | 描画にもホストにも依存しない。playkit は `game` に依存していないので、`game` に置くと使えない |
| `InputGate` | `core/inputstate` | 入力の値だけを扱う |
| `Camera3D::blend`、`framing` | `core/geom/camera3d` | カメラの計算 |
| 帯、台詞、飛ばす表示 | `playkit` | 文字とテーマを持っている |

`Director` は映すものの型を引数に取り、`blend` を持つ型なら使える。3D は `Camera3D`、playkit の立体は `@stage.View`。

## やらないこと

- **JSON の台本と、画面で編集するタイムライン。** シーンの正本はコードで、Studio は観察に使う方針に合わせる。
- **コルーチン。** 逐次的に書けるが、残りの手順を外から数えられず、飛ばしたときに何を実行するかを決められない。
- **Blender で作ったカメラの読み込み。** 必要になったら、`shot` の関数の中で glTF のアニメーションを読めばよい。仕組みは変わらない。

## 実装の順番

1. `core/cutscene`、`InputGate`、`Camera3D::blend` とテスト。試作は約 560 行で、公開する API の名前とコメントを整えて入れる。
2. `character_starter` に短いシーンを 1 つ入れ、操作のテストを付ける。`kagura new --3d` の雛形にも入る。
3. playkit の表示（帯、台詞、飛ばす表示）と `@stage.View` の対応、`AGENTS.md` の早見表。
4. 2D の視点。いまの `Canvas` には平行移動（`shifted`）しかないので、寄り引きには拡大縮小を足す必要がある。

1 と 2 で 3D のゲームから使える。まだ試していないのは、3 と 4、シーンの途中で `Look` や `Move` に切り替えること、シーン中の音を途中で止める処理。
