# カットシーン

ゲームの途中で操作を限定し、カメラと登場人物を動かして見せるシーンを、コードで書く仕組み。中核は [`core/cutscene`](../../core/cutscene/)、実例は [`character_starter` の台本](../../examples/demos-3d/character_starter/lesson.mbt)（`kagura new --3d` の雛形にも入る）。

playkit の2D のゲームでは、次の3本に入れた。どれも `scene.mbt` に台本だけを置いている。

| ゲーム | いつ | 使っている手順 |
|---|---|---|
| [峠の砦](../../examples/games/tower_defense/scene.mbt) | 最後の波で大将が現れたとき | 敵と城へ順に寄る。戦いは止まり、1回のゲームで1度だけ流れる |
| [遠い港まで](../../examples/games/ship/scene.mbt) | 最後の区画に入ったとき | `during` で敵船が入ってくる。終わると `fact` で説明の画面を開く |
| [地の底の灯](../../examples/games/roguelike/scene.mbt) | 灯に着いたとき | 寄ってから引き、`during` で光を広げる。終わると `fact` で結果の画面を開く |

## 書き方

シーンは手順の並びで、上から順に読む。時間がかかるのは `wait`、`line`、`until` だけで、ほかは始めたらすぐ次へ進む。

```moonbit
fn Game::lesson(self : Game) -> @cutscene.Cutscene[Camera3D] {
  let lesson : @cutscene.Cutscene[Camera3D] = @cutscene.Cutscene::new("lesson")
  lesson
  // 肩越しにコーチを映す。40 tick かけてゲームのカメラから移る
  ..shot(blend=40, (camera, _) => over_shoulder(camera, player, coach))
  ..line("よく来た。相手を紹介しよう。", by="コーチ")
  // 相手へカットし、寄っていく。その間に相手が歩いてくる
  ..shot(over=180, (camera, t) => camera.framing(near(rival, t), head(rival)))
  ..during(120, t => rival.position = start.lerp(mark, t))
  ..wait(140)
  ..cue(() => rival.play("sword", Once))
  ..line("3回当てれば倒せる。", by="コーチ")
  ..fact(() => rival.stand_up())
}
```

| 手順 | 動き | 飛ばしたとき |
|---|---|---|
| `wait(ticks)` | 待つ | 待たない |
| `line(text, by?, ticks?, voice?, draft?)` | 台詞を出す。`ticks` がなければ、送るキーまで待つ。`voice` は録音の名前、`draft` は決まっていない文の印（[台詞と音を差し替える](./stand-ins.md#台詞と音を差し替える)） | 出さない |
| `until(名前, 条件, limit~)` | ゲームの状態を待つ。`limit` を過ぎたら進み、名前を記録する | 待たない |
| `shot((camera, t) => …, blend?, over?)` | カメラを替える。次の `shot` まで続く。`blend=0` はカット | 映さない |
| `during(ticks, t => …)` | 0 から 1 まで毎 tick 呼ぶ。手順は先へ進む | 1 だけ呼ぶ |
| `cue(f)` | 見せるだけのこと（音、動作、粒子） | **しない** |
| `fact(f)` | 終わったあとも残ること（所持品、体力、扉、見たという印） | **必ず 1 回する** |
| `allow(control)` | 許す操作を変える。始まりは `Locked` | — |

時間はすべて 60 Hz の tick で数える。Studio で止めれば一緒に止まり、`kagura play` では毎回同じ結果になる。

## ゲームへの組み込み

ゲームは `Director` と `InputGate` を 1 つずつ持つ。

```moonbit
// update の先頭: シーンを進め、通してよい入力だけを残す
self.director.step(advance=down(key_space), skip=down(key_escape))
let input = self.gate.filter(input, match self.director.control() {
  Locked => Nothing
  Look => Only(keys=look_keys, pointer=true)
  Move => Only(keys=[..walk_keys, ..look_keys], pointer=true)
  Free => Everything
})

// 始めるところ
self.director.play(self.lesson())

// draw: ゲームのカメラを渡し、映すカメラを受け取る
let camera = @devtools3d.view_camera(self.director.view(self.camera(aspect)))
```

画面に出すものは `director.line()`（話し手、全文、現れた文字数）、`bars()`（上下の帯の出具合）、`skipping()`（飛ばすキーを押している割合）から描く。

`director.report()` を `publish_state` に入れると、操作のテストから読める。

```text
expect state cutscene.id == lesson
hold escape 40
until state cutscene.playing == false within 60
```

飛ばさずに見るときは、`hold escape 40` の代わりに `key space` で台詞を送る。

場面をまとめて見るときは、始める操作のあとに `storyboard <フォルダ>` を書く。シーンを最後まで流し、台詞ごと、台詞の無いカットごとに1枚ずつ撮って、1枚のページに並べる。使い方は [仮モデルで組み、あとで差し替える](./stand-ins.md#絵コンテで見比べる)。

### playkit のゲーム

`@kit.Cutscenes` が `Director` と入力の限定と表示をまとめて持つので、次の4か所に書くだけで済む。

```moonbit
let frame = self.cutscenes.step(frame)      // step の先頭: ゲームに残った入力
self.cutscenes.play(self.arrival())         // 始めるところ
let view = self.cutscenes.view(self.view()) // draw: 映す視点
self.cutscenes.draw(canvas)                 // draw の最後: 帯、台詞、飛ばす表示
```

平面のゲームでは `@kit.Camera` を使い、`canvas.through(self.cutscenes.view(self.camera()), …)` の中に地図を描く。寄りは `camera.framing(x, y, zoom=3.0)`、引きは小さい `zoom` で書く。

くわしくは [playkit の説明](../../playkit/README.md#カットシーン)。

`@kit.run` を使わず、自分で `Director` を進めるゲームも、同じ帯と台詞の枠を使える。`canvas.cutscene(director)` で描き、`canvas.present(ctx, title="play")` が返す描画命令を、自分の命令の後ろに足す。マウスやタッチで台詞を送るには、`canvas.held_spot(input)` が `"line"` なら `advance`、`"skip"` なら `skip` を `Director::step` に渡す。実例は [`character_starter` の `Game::words`](../../examples/demos-3d/character_starter/view.mbt)。

## 飛ばしても、最後まで見たときと同じ状態になる

飛ばすと、残りの `fact` と `during` の終点だけを、本来の時刻の順に実行する。カメラはすぐゲームに戻る。待たずに進む `until` と送り待ちの台詞は、待ち時間 0 として数える。だから、次の2つは書き手が避ける。試した場面で起きていれば、`uneven_skips` で見つかる。

- `fact` で、進行中の `during` が動かしている途中の値を読む。
- 同じ値を、`during` と、その途中で実行される `fact` の両方で書く。

ほかのエンジンでは、ここが書き手の責任になっている。Godot の `AnimationPlayer` は、[シークで飛び越えたイベントを実行しない](https://docs.godotengine.org/en/4.1/classes/class_animationplayer.html)。Unity の Timeline は、[途中から再生したときに信号を出すかを `Retroactive` で個別に指定する](https://docs.unity3d.com/Packages/com.unity.timeline@1.8/api/UnityEngine.Timeline.SignalEmitter.html)。Celeste は、[`OnEnd` で `WasSkipped` を見て最終状態を作り直す](https://github-wiki-see.page/m/EverestAPI/Resources/wiki/Creating-Custom-Events)。

`cue` と `fact` の書き間違いは、テストで見つける。`uneven_skips` は、シーンを最後まで見たあと、すべての tick で飛ばして状態を比べる。

```moonbit
let uneven = @cutscene.uneven_skips(
  () => talking(-3.0, 1.2),        // シーンが始まったゲームを作る
  director=game => game.director,
  step=Game::listen,               // 1 tick。台詞を送るキーも押す
  state=game => game.rival.report().stringify(),
)
assert_eq(uneven, [])
```

playkit のゲームでは `@testing.watch(…, game => game.cutscenes)` の1行で済む。台詞の文字が描けることも調べる。

鳴っている音は状態ではないので、別に止める。台詞の声は、送ったときと飛ばしたときに `Director::new(says=…)` へ `""` を渡して止める。`speaks=…` には、その声がまだ聞こえているかを答える関数を渡す。`ticks` を付けた台詞は、聞こえなくなるまで残る。playkit では、シーンの手順が `@kit.play` と `@kit.tone` で鳴らした音を、飛ばしたときに短く絞って止める。ゲームが鳴らした音と、飛ばすときに実行する `fact` の音は止めない。最後まで見たシーンの音は、鳴り終わるまで残す。`Director` を自分で進めるゲームは、`Director::new(skipped=…)` に渡した関数で、シーンが鳴らした音を止める。名前で鳴らした音は `sounds.stop("gate")` で止まる。

`during` に渡す関数は、値を足さずに置く。歩く速さなど、途中だけの値は 1 のときに戻す。

## 操作は「許す範囲」で限定する

`Locked`（台詞送りと飛ばすだけ）、`Look`（見回せる）、`Move`（歩きながら聞く）、`Free` の 4 段階。どのキーがそれに当たるかはゲームが決める。Unreal の Sequencer も、[移動と視点の入力を別々に止められる](https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-engine-sequencer-movie-tool-overview)。

- 通さなかったキーは、離すまでゲームに渡さない。渡すと、台詞送りの Space を押したままシーンが終わった瞬間に、プレイヤーが跳ぶ。
- 移動のキーは例外として指定できる（`InputGate::new(carry=walk_keys)`）。終わった直後から歩き続けられる。
- シーンを始めたキーでは、最初の台詞は送られない。最後の台詞を送ったキーも、ゲームには渡らない。そのため `control()` は、シーンが終わった tick にはまだシーンの値を返す。
- 飛ばすのは長押し（既定 36 tick）。誤操作を避けるため。

## カメラは、描くときに重ねて求める

`director.view(camera)` は、ゲームのカメラを受け取って、映すカメラを返すだけで、何も書き換えない。何度描いても結果は変わらず、狙いや移動方向の計算はゲームのカメラのまま動く。

- `shot` の関数は描くたびに呼ばれるので、動く人物を追える。引数にゲームのカメラが入り、縦横比や描画距離を書き直さなくて済む。
- `Camera3D::blend` は、位置を直線で、向きを方位と仰角に分けて補間する。最短の回転では、振り返る途中で空や地面を向く。
- 位置は直線で動くので、間に壁や人物があると通り抜ける。離れた場所へはカットにする。
- `@kit.Camera` は、倍率を毎 tick 同じ比で変え、位置を「映る範囲の広さ」に比例させて動かす。両方を同じ割合で動かすと、寄る先が画面の中でいったん流れる。両端で同じ場所に映るものは、途中も動かない。
- 透視投影と平行投影の間は補間できないので、カットになる。
- シーンの終わりは、カメラがゲームに戻り終えたとき。戻る途中で操作を返すと、カメラ基準の移動方向が動いている間に変わる。
- 次のシーンが待っていれば、カメラも帯も戻さずに続ける。

## 止まったままにならない

`until` には必ず上限を付ける。間に合わなければ先へ進み、`director.overdue()` に名前が残る。`uneven_skips` は、1 つでも残っていれば失敗する。

## ゲームに任せること

- **世界を止めるか**: 敵や制限時間を止めるかはゲームが決める。`director.is_playing()` を見て、その分の処理を飛ばす。
- **選択肢**: 手順の中では分岐しない。シーンを分け、選んだ結果で次のシーンを `play` する。シーンの中から `play` すれば、間は途切れない。
- **保存**: シーンの途中は保存しない。見たという印は `fact` で付ける。

## 置き場所

| 置くもの | 場所 | 理由 |
|---|---|---|
| `Cutscene`、`Director`、`uneven_skips` | `core/cutscene` | 描画にもホストにも依存しない。playkit は `game` に依存していないので、`game` に置くと使えない |
| `InputGate` | `core/inputstate` | 入力の値だけを扱う |
| `Camera3D::blend`、`framing` | `core/geom/camera3d` | カメラの計算 |
| `Cutscenes` | `playkit` | 画面の文字とテーマ、`Frame` を使う |
| `Camera` | `playkit` | `Canvas` の描画と当たり判定を一緒に動かす。`core/geom/camera2d` は倍率を持たず、キャラクターを追うだけ |

`Director` は映すものの型を引数に取り、`Blend` を実装した型なら使える。いまは `Camera3D`、`@stage.View`、`@kit.Camera` が実装している。

## モデルがまだ無いとき

ブロックや素体を役に当てて先にシーンを組み、できたモデルから差し替えられる。カメラを役の身長と頭の高さから置けば、台本は変わらない。[仮モデルで組み、あとで差し替える](./stand-ins.md) にまとめた。

## やらないこと

- **JSON の台本と、画面で編集するタイムライン。** シーンの正本はコードで、Studio は観察に使う方針に合わせる。
- **コルーチン。** 逐次的に書けるが、残りの手順を外から数えられず、飛ばしたときに何を実行するかを決められない。
- **Blender で作ったカメラの読み込み。** 必要になったら、`shot` の関数の中で glTF のアニメーションを読めばよい。仕組みは変わらない。
