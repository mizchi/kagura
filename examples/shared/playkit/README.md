# playkit

`examples/games` の、画面を点で操作する2Dゲームが共有する土台です。非公開の module で、ライブラリからは依存しません。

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

impl @kit.Game for Counter with fn snapshot(self) { "{\"count\":\{self.count}}" }

fn main { @kit.run({ count: 0 }, title="数える") }
```

| ファイル | 内容 |
| --- | --- |
| `run.mbt` | 60 Hz の固定刻み。入力の取りこぼし防止、クリック・ホットキー・Tab と Enter の処理 |
| `canvas.mbt` | 1画面ぶんの描画と、押せる場所の一覧。論理 960×540。`run` の `width` / `height` で変えられる |
| `shapes.mbt` | 矩形・線・円・多角形・星・タイル・文字 |
| `widgets.mbt` | ボタンと押せる範囲。描いた矩形がそのまま当たり判定になる |
| `board.mbt` | マスの盤の表示位置。マスと画面座標の変換、盤全体の当たり判定 |
| `screens.mbt` | 開始画面、結果画面、見出しつきの窓、「今やること」の1行、説明の吹き出し |
| `notice.mbt` | 「今やること」の代わりにしばらく出す1行。断った理由や知らせ |
| `sheets.mbt` | ゲームの `assets/` に置いた画像。`Sheet` を `run` の `sheets` に渡し、`Canvas::image` で一部を描く |
| `glyphs.mbt` | 日本語の 16 px ビットマップ文字と折り返し |
| `input.mbt` | `Frame`。クリックした部品の id、ドラッグの終点、キーとその繰り返し |
| `numbers.mbt` | 「12.5」「1:05」の表記、部品の id に入れた番号の読み取り、値を少しずつ近づける計算 |
| `fx.mbt` / `sound.mbt` | 浮き文字・破片・画面の揺れ、短い合成音(M で消音) |
| `trails.mbt` | 弾の軌跡のように、起きたあと少しの間だけ残る表示 |
| `testing/` | ゲームの画面のテスト。描いて読めない文字を探す、押せるものだけを押す、時間を進める |

ゲームの規則に使うものは、ライブラリ側にあります。

| パッケージ | 内容 |
| --- | --- |
| [`kagura_core/random`](../../../core/random/) | 同じ種から同じ列を返す乱数 |
| [`kagura_core/grid2d`](../../../core/grid2d/) | マスの盤、隣のマス、直線、行ける範囲と最短の道 |
| [`kagura_game/scene_flow`](../../../game/scene_flow/README.md) | 画面の流れの宣言と `SceneState` |

## 約束

- `draw` は状態を変えません。クリックの判定にも呼ばれます。
- ボタンとマスは描きながら宣言します。`step` には、押された部品の id が `frame.click` で届きます。
- `canvas.modal()` より前のボタンは押せなくなります。窓を重ねるときに使います。
- 文字の大きさは整数倍にします。1倍で全角 16 px、半角 8 px です。
- 色は `colors.mbt` の名前を使います。
- 一覧に載せるゲームは、画面の流れを `flow/definition.mbt` に宣言し、いまの画面を `@scene_flow.SceneState` で持ちます。宣言に無い切り替えをすると止まります。変えたら `node scripts/scene-flow-examples.mjs <ゲーム>` で `editor/scene-flow.json` を作り直します。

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
# ブラウザを使わずに操作して、最後の画面を PNG にする
node examples/shared/playkit/scripts/play.mjs tower_defense "click start" "at 512 168" "wait 60" --out output/play/td.png

# 文字あふれや重なりを検査する
just ui-check output/play/td.snapshot.json

# 起動中のページを本物のマウスイベントで操作する(先に just dev tower_defense)
node examples/shared/playkit/scripts/browser-check.mjs http://127.0.0.1:8080/ "click start" --out output/play/browser.png
```

`play.mjs` の `click` は、ゲームと同じ当たり判定を通ります。無い部品、押せない部品、ほかの部品に隠れた部品を指定すると失敗します。`--spots` で、いま押せるものを一覧できます。キーの名前は `enter`、`space`、`escape` のように小文字で書きます。`--store file.json` を付けると、その保存データから始め、終わりに書き戻します。

`scenes.mjs` に、各ゲームの中盤まで進める操作の列があります。画像テスト(`just frame-vrt <ゲーム>`)と公開ページのサムネイルが、同じ列を使います。ブラウザではクリックの間にもゲームの時計が進むので、一時停止中や手番の間に操作し、最後に `wait` で見せ場へ進む形にします。

Linux でブラウザの画面を撮るには、Mesa の lavapipe と次の環境変数が要ります。

```sh
export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/lvp_icd.json
export KAGURA_PLAYWRIGHT_CHROMIUM_ARGS="--enable-features=Vulkan --use-angle=vulkan --disable-vulkan-surface --ignore-gpu-blocklist"
```

## 素材

- 文字は [DotGothic16](https://github.com/fontworks-fonts/DotGothic16)(SIL Open Font License 1.1、`assets/DotGothic16-OFL.txt`)の字形を `scripts/generate-glyphs.py` で焼き込んでいます。ASCII、JIS X 0208 の記号・かな、第1水準漢字を含みます。ギリシャ文字と第2水準漢字はありません。`missing_glyphs` で確かめられます。
- ゲーム自身の絵は、PNG か JPEG を `<ゲーム>/assets/` に置き、`Sheet::new("assets/units.png", 幅, 高さ)` で宣言します。読み終わるまで `Canvas::image` は何も描きません。全部の `settled()` を待ってから始めれば、読めない画像があっても止まりません。既定では拡大縮小をなめらかにします。ドット絵を整数倍で描くなら `smooth=false` を付けます。Studio で動かすには、`.kgrprj` の `resources` にも並べます。例は [二十面の迷宮](../../games/twentyfold/)。
- `Canvas::tile` の絵は `assets/kenney_1bit`(CC0)です。番号の一覧は `python3 scripts/tile-sheet.py <出力先>` で作れます。
