# playkit

ゲームを作り始めるための土台です。`mizchi/kagura_playkit` として配布し、`kagura new --web` の雛形と `examples/games` の10本が使います。
1手ぶんの `step` と1画面ぶんの `draw` を書けば、入力・日本語の文字・音・効果・開始と結果の画面・立体の表示・画面のテストがそろいます。
エンジンの各パッケージの上に置き、ほかのライブラリからは依存しません。

ゲームは `Game` を実装し、`run` に渡します。

```mbt nocheck
priv struct Counter { mut count : Int }

impl @kit.Game for Counter with fn step(self, frame) {
  if frame.click == "add" { self.count += 1 }
}

impl @kit.Game for Counter with fn draw(self, canvas) {
  canvas.text(20.0, 20.0, "\{self.count} 回")
  canvas.button("add", 20.0, 60.0, 160.0, 44.0, "足す", hotkey=Space)
}

fn main { @kit.run({ count: 0 }, title="数える") }
```

| ファイル | 内容 |
| --- | --- |
| `run.mbt` | 60 Hz の固定刻み。入力の取りこぼし防止、クリック・ホットキー・Tab と Enter の処理 |
| `canvas.mbt` | 1画面ぶんの描画と、押せる場所の一覧。論理 960×540。`run` の `width` / `height` で変えられる |
| `shapes.mbt` | 矩形・線・矢印・円・多角形(凹みも可)・星・タイル・文字 |
| `camera.mbt` | 地図のどこを、何倍で映すか。画面より広い地図と、カットシーンの寄り引き |
| `pixels.mbt` | 文字の並びで描く、自作の多色のドット絵 |
| `widgets.mbt` | ボタンと押せる範囲。描いた矩形がそのまま当たり判定になる |
| `board.mbt` | マスの盤の表示位置。マスと画面座標の変換、盤全体の当たり判定 |
| `theme.mbt` / `themes.mbt` | 画面の配色と、パネル・窓・ボタンの縁。用意したテーマの一覧 |
| `colors.mbt` | 盤面の絵と、その上に重ねる文字に使う明るい色 |
| `screens.mbt` | 開始画面、結果画面、見出しつきの窓、「今やること」の1行、説明の吹き出し |
| `notice.mbt` | 「今やること」の代わりにしばらく出す1行。断った理由や知らせ |
| `sheets.mbt` | ゲームの `assets/` に置いた画像。`Sheet` を `run` の `sheets` に渡し、`Canvas::image` で一部を描く |
| `glyphs.mbt` | 日本語の 16 px ビットマップ文字と折り返し |
| `input.mbt` | `Frame`。クリックした部品と、押せないのに押された部品の id、ドラッグの終点、キーとその繰り返し |
| `numbers.mbt` | 「12.5」「1:05」の表記、部品の id に入れた番号の読み取り、値の間を取る・少しずつ近づける計算 |
| `fx.mbt` / `sound.mbt` | 浮き文字・破片・画面の揺れ、短い合成音(M で消音) |
| `sounds.mbt` | 名前で鳴らす音と台詞の声。ファイルができるまでは合成音で代わりをする |
| `trails.mbt` | 弾の軌跡のように、起きたあと少しの間だけ残る表示 |
| `cutscenes.mbt` | ゲームの途中に入れるシーン。操作の限定、帯、日本語の台詞、飛ばす操作 |
| `reel.mbt` | 1手で起きたことを順番に見せる列。規則は先に全部進め、画面があとから追う |
| `check.mbt` | 1画面の点検。読めない文字、画面からはみ出した文字、重なった文字、ボタンより長い見出し |
| `script.mbt` | `kagura play` と同じ操作の列を、ゲームの中で実行する。解釈は [`kagura_core/playtest`](../core/playtest/) |
| `rehearsal.mbt` | テストの中で同じ操作の列を使って遊び、同じ操作を繰り返す `kagura play` の命令を作る |
| `icons/` | 名前つきの絵。`@icons.ghost` のように使う |
| `stage/` | 立体の表示。箱・玉・柱・床を置くと、光と影がつく。画面の点と床の上の点を互いに変換できる |
| `testing/` | ゲームの画面のテスト。描いて読めない文字を探す、押せるものだけを押す、時間を進める、カットシーンを最後まで見て、どこで飛ばしても同じになるか調べる |

ゲームの規則に使うものは、ライブラリ側にあります。

| パッケージ | 内容 |
| --- | --- |
| [`kagura_core/random`](../core/random/) | 同じ種から同じ列を返す乱数 |
| [`kagura_core/grid2d`](../core/grid2d/) | マスの盤、隣のマス、直線、行ける範囲と最短の道 |
| [`kagura_game/scene_flow`](../game/scene_flow/README.md) | 画面の流れの宣言と `SceneState` |

## 約束

- `draw` は状態を変えません。クリックの判定にも呼ばれます。
- ボタンとマスは描きながら宣言します。`step` には、押された部品の id が `frame.click` で届きます。
- `canvas.modal()` より前のボタンは押せなくなります。窓を重ねるときに使います。
- 文字の大きさは整数倍にします。1倍で全角 16 px、半角 8 px です。
- パネルや窓の中の文字は、テーマの色(`ui.ink`、`ui.gold` など)で書きます。盤面の絵と、盤面に重ねる文字は、`colors.mbt` の明るい色(`@kit.gold` など)を使います。明るいテーマでは同じ名前でも濃さが違います。
- 一覧に載せるゲームは、画面の流れを `flow/definition.mbt` に宣言し、いまの画面を `@scene_flow.SceneState` で持ちます。宣言に無い切り替えをすると止まります。変えたら `node scripts/scene-flow-examples.ts <ゲーム>` で `editor/scene-flow.json` を作り直します。

## テーマ

配色と縁は `Theme` にまとめてあり、`Game::theme` で返します。返さなければ `standard` になります。ゲームごとに `theme.mbt` を置き、1つ選びます。

```mbt nocheck
let ui : @kit.Theme = @kit.wood

impl @kit.Game for Farm with fn theme(_self) { ui }
```

| テーマ | 見た目 | 使っているゲーム |
| --- | --- | --- |
| `standard` | 紺の地に細い線 | なし |
| `stone` | 立体の石の縁、四隅の鋲 | tower_defense |
| `starlight` | 大きな角丸、紫の細い二重線 | incremental |
| `wood` | 明るい紙の地に太い木の枠 | farm |
| `leather` | 茶色の革と縫い目の破線 | pack_duel |
| `hazard` | 角を落とした灰色の板、警告の縞 | factory |
| `royal` | えんじ色、内側に丸くえぐれた角と金の二重線 | autochess |
| `field` | 明るい紙に太く黒い直角の線 | tactics |
| `brass` | 深い青緑、厚い真ちゅうの枠と鋲 | ship |
| `terminal` | 黒地に緑、四隅だけの線 | roguelike |

一部だけ変えるときは `{ ..@kit.wood, depth: 0.0 }` のように書きます。縁は `panel_box`(パネル)、`window_box`(窓)、`button_box`(ボタン)の3つで、角の形・線・飾り・影を [`kagura_ui/skin`](../engine/ui/README.md#縁と角の形) の `Box` で決めます。窓の見出しは `head`、「今やること」の印は `hint`、ボタンの厚みは `depth` で変わります。

ゲーム側で決めた色を文字や絵に使うときは、`ui.legible(color)` を通すと、パネルの上で読める濃さになります。自分で塗った地の上に書く文字の色は `ui.on(fill)` で決めます。

新しいゲームには、ほかのゲームが使っていないテーマを選ぶか、`themes.mbt` に足します。同じテーマを2つのゲームが使うと `scripts/playkit-themes.test.ts` が落ちます。[二十面の迷宮](../examples/games/twentyfold/)のように、パネルもボタンも自前の絵で描くゲームはテーマを使いません。各テーマの文字が地の色の上で読めることは `playkit_wbtest.mbt` が確かめます。

## 地図を映すカメラ

画面より広い地図を動かすときや、一部を大きく見せるときは、`Camera` を通して描きます。`x`、`y` は画面の中央に来る地図の位置、`zoom` は倍率です。省略すると、カメラなしと同じ画面になります。

```mbt nocheck
fn Game::camera(self : Game) -> @kit.Camera {
  @kit.Camera::new(x=self.hero.x, y=self.hero.y, zoom=2.0).within(0.0, 0.0, map_width, map_height)
}

impl @kit.Game for Game with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, canvas.width, canvas.height, 0x1b2433) // 背景は先に
  canvas.through(self.camera(), () => self.draw_map(canvas))
  canvas.text(20.0, 14.0, "残り \{self.left}") // 画面に固定する表示はあとに
}
```

- `within` は、地図の外が映らない位置までカメラを戻します。地図が画面より小さければ中央に置きます。シーンで端の近くに寄るときも、`camera.framing(…).within(…)` と続けます。
- ボタンとマスは、見えている場所で押せます。画面の外にあるものは押せず、`kagura play` の一覧にも出ません。
- `camera.place(frame.x, frame.y)` で、ポインターの下にある地図の位置がわかります。`camera.screen(x, y)` はその逆で、大きさを変えたくない表示を重ねるときに使います。
- 文字とドット絵は、整数の倍率でいちばんくっきり見えます。
- 盤も操作欄も1画面に収まるゲームは、全体を `canvas.through(self.cutscenes.view(@kit.Camera::new()), …)` の中に描きます。ふだんの見た目は変わらず、シーンで寄ると、操作欄は画面の外へ流れます。
- `through` の中の文字は、画面の端で切れても点検で指摘されません。何も指定しない `Camera::new()` のままなら、ふだんどおり指摘されます。
- `run` の `width` / `height` を変えたら、`Camera::new` にも同じ値を渡します。

## カットシーン

台詞、カメラの切り替え、人物の動きを手順として並べ、ゲームの途中で再生します。台本の書き方は [`kagura_core/cutscene`](../docs/design/cutscenes.md) にあります。playkit の `Cutscenes` は、入力をシーンとゲームに分け、画面に帯と台詞を出します。

```mbt nocheck
impl @kit.Game for Game with fn step(self, frame) {
  let frame = self.cutscenes.step(frame) // シーンが使った入力を除いたもの
  if self.cutscenes.is_playing() { return } // 世界を止めるなら
  if frame.click == "talk" { self.cutscenes.play(self.arrival()) }
}

impl @kit.Game for Game with fn draw(self, canvas) {
  let stage = @stage.Stage::new(canvas, self.cutscenes.view(self.view()))
  // …
  self.cutscenes.draw(canvas) // 最後に呼ぶ
}
```

- 映すものの型は、立体なら `Cutscenes[@stage.View]`、平面なら `Cutscenes[@kit.Camera]` です。平面では、`canvas.through(self.cutscenes.view(self.camera()), …)` の中に地図を描き、`..shot(blend=40, (camera, _) => camera.framing(x, y, zoom=3.0))` で寄ります。視点を動かさないなら `Cutscenes[Unit]` でも構いません。
- スペース、Enter、クリックで台詞を送り、Esc か右上の表示の長押しで飛ばします。飛ばすと、シーンが鳴らしていた音も止まります。`kagura play` では `click line` と `hold escape 40` です。
- シーンの間、それまでに描いたボタンは押せません。`allow(Move)` にすると矢印キーと WASD、押している間の `frame.down` だけがゲームに届き、`allow(Free)` では、シーンが使わないものがすべて届きます。
- シーンの間に押したキーは、離すまでゲームに届きません。矢印キーと WASD だけは、終わった直後から働きます。変えるときは `Cutscenes::new(walk=…)` で指定します。
- 台詞の箱はテーマの窓と同じ縁になります。1行は全角で23文字までで、あふれると折り返し、箱が上に伸びます。
- テストは `@testing.watch(シーンが始まったゲームを作る関数, game => game.cutscenes)` です。最後まで見て、文字が読めて画面に収まるかを調べ、すべての時点で飛ばして `snapshot` を比べます。
- シーンのあとに説明や結果の札を出すときは、`Cutscene::new("名前", back=0)` にして、`..shot(blend=40, (camera, _) => camera)..wait(40)` で視点を戻してから、`fact` で札を開きます。戻る途中の画面に札が重なりません。
- 実例は [峠の砦](../examples/games/tower_defense/scene.mbt)、[遠い港まで](../examples/games/ship/scene.mbt)、[地の底の灯](../examples/games/roguelike/scene.mbt) です。後半の場面は `--initial-state` で始められるようにしておくと、そこまで遊ばずにシーンを確かめられます。

- `@kit.run` を使わず、エンジンで自分の画面を描くゲームでも、`canvas.cutscene(director)` で同じ表示を描けます。`canvas.present(ctx, title="play")` が返す描画命令を、自分の命令の後ろに足してください。押されている場所は `canvas.held_spot(input)` でわかり、台詞の枠なら `"line"`、飛ばす表示なら `"skip"` です。日本語の文字だけを使いたいときも同じです。実例は [character_starter](../examples/demos-3d/character_starter/view.mbt) です。

## 音をファイルに差し替える

`@kit.play` と `@kit.tone` の合成音のほかに、WAV、Ogg、MP3 を鳴らせます。`Sounds` に名前と、ファイルができるまでの代わりの音を渡し、名前で鳴らします。

```mbt nocheck
let sounds : @kit.Sounds = @kit.Sounds::new({ "gate": () => @kit.tone(90.0, 60.0, 900.0) })

sounds.play("gate")
@kit.run(game, title="…", sounds~)
let cutscenes : @kit.Cutscenes[@kit.Camera] = @kit.Cutscenes::new(sounds~) // 台詞の声も使うとき
```

どの名前がどのファイルかは `assets/sounds/index.json` に書きます。足しても、コードは変わりません。

```json
{"version": 1, "sounds": {"gate": {"file": "./assets/sounds/gate.ogg", "volume": 0.6}}}
```

まだファイルの無い名前は `sounds.stand_ins()` でわかります。声の入れ方と、仮のものの数え方は [台詞と音を差し替える](../docs/design/stand-ins.md#台詞と音を差し替える) にあります。`@kit.run` を使わないゲームは、`sounds.load()` で読み込み、M キーで `@kit.toggle_mute()` を呼びます。

## 保存

`@kit.save(key, text)` で文字列を残し、`@kit.load(key)` で読みます。保存がなければ `""` が返ります。
同じ配信元のページや同じコンピューターのゲームは保存先を共有するので、キーは `kagura.twentyfold.run` のようにゲームの名前から始め、英小文字・数字・`.`・`-`・`_` で100文字以内にします。

| 動かし方 | 保存先 |
| --- | --- |
| ブラウザ | `localStorage` |
| デスクトップ (Linux) | `$XDG_DATA_HOME/kagura/saves`。なければ `~/.local/share/kagura/saves` |
| デスクトップ (macOS) | `~/Library/Application Support/kagura/saves` |
| デスクトップ (Windows) | `%APPDATA%\kagura\saves` |
| `kagura play` | 実行ごとに空の保存先 |
| native のテストと撮影 | 読まず、書かない |

デスクトップでは1つのキーが1つのファイルになります。書き込みの途中でゲームが落ちても、前の内容か新しい内容のどちらかが残ります。1つの保存は16MBまでです。
手元の保存を使わずに試すときは、環境変数 `KAGURA_SAVE_DIR` で別のディレクトリを指定します。

```sh
saves="$(mktemp -d)" && KAGURA_SAVE_DIR="$saves" just run-native twentyfold
```

書けなかったときは標準エラー出力に知らせ、ゲームは続きます。

### 複数の窓で同じ保存を使う

`@kit.update(key, change)` は、保存した文字列を読み、`change` が返した文字列に置き換えます。残せたら `true` を返します。記録のように、どの窓からも書き足すものに使います。`@kit.load` と `@kit.save` に分けると、その間に別の窓が書いた内容を消すことがあります。

```moonbit
let stored = @kit.update("kagura.mygame.wins", text => add_wins(text, unsaved))
```

- 残せなかった結果は捨てずに持っておき、次の `update` で足します。
- 1つを残してから別の1つを消すときは、`true` を確かめてから消します。消す側も `update` を使い、中身が自分の窓のものだったときだけ `""` を返します([twentyfold の例](../examples/games/twentyfold/game.mbt)の `keep`)。
- 保存があるのに読めないときは、`change` を呼ばずに `false` を返し、元の保存を残します。
- デスクトップでは、書く間はほかの窓を待たせます。同時に呼んでも、`true` が返った変更は残ります。1秒待っても順番が来なければ `false` を返します。順番待ちには、保存先の `saves.lock` を使います。このファイルを開けない場所や、ロックに対応しない場所では、順番を待たずに保存します。
- ブラウザには、その場で待つしくみがありません。別々のタブが数十ミリ秒以内に続けて書くと、片方の変更が失われることがあります。

## 確かめる

`kagura play <ゲーム> "click start" "wait 60"` で、実際の画面をブラウザなしで操作できます。
ボタンとマスは id で指せます。`snapshot` の内容は `state` として読めます。
ゲームの `playtests/` に保存した操作は `just play-tests` がまとめて実行します。

画面のテストは `testing/` を使います。`moon.pkg` の `for "wbtest"` で import します。

```mbt nocheck
test "足すボタンで増える" {
  let game : Counter = { count: 0 }
  @testing.press(game, "add") // 見えていて押せるときだけ通る
  assert_true(@testing.look(game).texts().contains("1 回"))
}
```

```sh
# ブラウザを使わずに操作して撮る。画面と状態の変化、鳴らした音、見つけた問題も出る
kagura play tower_defense "click start" "click 512,168" "wait 60" "shot output/play/td.png"

# 押せるものの id と、画面の文字の一覧
kagura play tower_defense "click start" --observe ui

# 同じ操作を Chromium の WebGPU で行う(先に just dev tower_defense)
kagura play --url http://127.0.0.1:8080/ "click start" "shot output/play/browser.png"
```

操作の書き方は [CLI の説明](../cmd/kagura/README.md#ゲームを操作して確かめる)にあり、`kagura play . help` でも出ます。`click` はゲームと同じ当たり判定を通ります。
`--initial-state boss` を付けると、ゲームは `@kit.host_start()` でその名前を受け取り、途中の場面から始められます。

難しさは、簡単なボットに何十回も遊ばせて調べます。`Rehearsal` で遊ばせると、勝った回の操作をそのまま画面で見られます。

```mbt nocheck
let game = Game::new(3)
let play = @kit.Rehearsal::new(game)
play.play("click start")
while game.screen is Playing { play.play("hold \{advice(game)} 5") }
println(play.command(seed=3)) // kagura play --seed 3 "click start" "hold right 5" ...
```

規則で `sin` や `atan2` を使うと、末尾の桁が Node とブラウザで違うため、長い操作の結果が `--browser` でずれることがあります。

動いているページは `globalThis.playkit` を公開します。`state()`、`spots()`、`tick()` で読みます。
`play(["click start"])` は時計を止めて操作の列を進め、`{shots, report}` を返します。`shot` の行があると、そこで待ちます。撮ったあと `resume()` を呼ぶと、続きを進めます。

`examples/shared/playkit-scenes.mjs` に、各ゲームの中盤まで進める操作の列があります。画像テスト(`just frame-vrt <ゲーム>`)と公開ページのサムネイルが、同じ列を使います。サムネイルの撮影は本物のマウスイベントで操作し、クリックの間にもゲームの時計が進むので、一時停止中や手番の間に操作し、最後に `wait` で見せ場へ進む形にします。

`stage/` の画面は、ブラウザでは WebGPU、`kagura play` では CPU が描きます。形・色・影の位置は同じで、縁のなめらかさが少し違います。

## 素材

- 文字は [DotGothic16](https://github.com/fontworks-fonts/DotGothic16)(SIL Open Font License 1.1、`assets/DotGothic16-OFL.txt`)の字形を `scripts/generate-glyphs.py` で焼き込んでいます。ASCII、JIS X 0208 の記号・かな、第1水準漢字を含みます。ギリシャ文字と第2水準漢字はありません。`missing_glyphs` で確かめられます。
- ゲーム自身の絵は、PNG か JPEG を `<ゲーム>/assets/` に置き、`Sheet::new("assets/units.png", 幅, 高さ)` で宣言します。読み終わるまで `Canvas::image` は何も描きません。全部の `settled()` を待ってから始めれば、読めない画像があっても止まりません。既定では拡大縮小をなめらかにします。ドット絵を整数倍で描くなら `smooth=false` を付けます。Studio で動かすには、`.kgrprj` の `resources` にも並べます。例は [二十面の迷宮](../examples/games/twentyfold/)。
- `Canvas::tile` の絵は `assets/kenney_1bit`(CC0)です。番号の一覧は `python3 playkit/scripts/tile-sheet.py <出力先>` で作れます。
