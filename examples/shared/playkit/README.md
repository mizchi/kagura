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
| `canvas.mbt` | 1画面ぶんの描画と、押せる場所の一覧。論理 960×540 |
| `shapes.mbt` | 矩形・線・円・多角形・星・タイル・文字 |
| `widgets.mbt` | ボタンと押せる範囲。描いた矩形がそのまま当たり判定になる |
| `board.mbt` | マスの盤の表示位置。マスと画面座標の変換、盤全体の当たり判定 |
| `screens.mbt` | 開始画面、結果画面、見出しつきの窓、「今やること」の1行、説明の吹き出し |
| `theme.mbt` / `themes.mbt` | 画面の配色と、パネル・窓・ボタンの縁。用意したテーマの一覧 |
| `colors.mbt` | 盤面の絵と、その上に重ねる文字に使う明るい色 |
| `notice.mbt` | 「今やること」の代わりにしばらく出す1行。断った理由や知らせ |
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
- パネルや窓の中の文字は、テーマの色(`ui.ink`、`ui.gold` など)で書きます。盤面の絵と、盤面に重ねる文字は、`colors.mbt` の明るい色(`@kit.gold` など)を使います。明るいテーマでは同じ名前でも濃さが違います。
- 一覧に載せるゲームは、画面の流れを `flow/definition.mbt` に宣言し、いまの画面を `@scene_flow.SceneState` で持ちます。宣言に無い切り替えをすると止まります。変えたら `node scripts/scene-flow-examples.mjs <ゲーム>` で `editor/scene-flow.json` を作り直します。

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

一部だけ変えるときは `{ ..@kit.wood, depth: 0.0 }` のように書きます。縁は `panel_box`(パネル)、`window_box`(窓)、`button_box`(ボタン)の3つで、角の形・線・飾り・影を [`kagura_ui/skin`](../../../engine/ui/README.md#縁と角の形) の `Box` で決めます。窓の見出しは `head`、「今やること」の印は `hint`、ボタンの厚みは `depth` で変わります。

ゲーム側で決めた色を文字や絵に使うときは、`ui.legible(color)` を通すと、パネルの上で読める濃さになります。自分で塗った地の上に書く文字の色は `ui.on(fill)` で決めます。

新しいゲームには、ほかのゲームが使っていないテーマを選ぶか、`themes.mbt` に足します。同じテーマを2つのゲームが使うと `scripts/playkit-themes.test.mjs` が落ちます。各テーマの文字が地の色の上で読めることは `playkit_wbtest.mbt` が確かめます。

## 確かめる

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
- 絵は `assets/kenney_1bit`(CC0)です。番号の一覧は `python3 scripts/tile-sheet.py <出力先>` で作れます。
