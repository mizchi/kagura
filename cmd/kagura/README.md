# Kagura CLI

Kagura のゲーム作成・開発・静的配布ビルド・Studio 起動・画面キャプチャ・負荷計測をまとめる CLI です。
MoonBit、Node.js 24+、pnpm を用意してください。ブラウザ版は WebGPU を使用します。

## インストールとゲーム作成

このチェックアウトからインストールします。

```sh
moon install ./cmd/kagura
```

MoonBit の bin ディレクトリ（通常 `~/.moon/bin`）を PATH に追加すると、別の場所からも使えます。

0.6.0 から CLI はルートの `mizchi/kagura` モジュールに含まれます。
`moon install mizchi/kagura/cmd/kagura@0.8.0` でインストールできます。

```sh
kagura new my-game --web
cd my-game
pnpm install
kagura dev                        # http://localhost:8080
kagura build                      # dist/ に静的サイトを出力
```

空のディレクトリでは `kagura new --web` で現在地に作成できます。
ファイルがあるディレクトリへの生成は拒否し、既存ファイルを上書きしません。

生成するプロジェクトは Mooncakes の Kagura パッケージにバージョン指定で依存します。
エンジンのソースやローカルパス依存を含めません。
対応する共通ブラウザランタイムは CLI に同梱し、生成先の `runtime/` に展開します。
生成先の `new` / `dev` / `build` は、元のチェックアウトなしで動作します。

雛形は [playkit](../../playkit/README.md) を使う遊べる小さなゲームです。規則 `rules.mbt`、画面 `main.mbt`、
テスト `game_wbtest.mbt` を書き換えて自分のゲームにします。作業手順と関数の早見表は、同梱の `AGENTS.md` にあります。
既定は平面のゲーム、`--template 3d` は物理で動く立体のゲームです。

`--link <チェックアウト>` を付けると、公開版の代わりにそのチェックアウトのソースを使います。
必要な module を並べた `moon.work` を生成します。公開前のエンジンを試すときに使います。
`pnpm dev` / `pnpm build` や `just dev` / `just build` でも実行できます。

| コマンド | 動作 |
| --- | --- |
| `kagura new [directory] --web [--template 2d\|3d] [--link checkout]` | Web ゲームを生成。省略時は現在地 |
| `kagura new [directory] --3d [--link checkout]` | 素体を操作する 3D ゲームを生成。[内容](#3d-の雛形) |
| `kagura play [project] ["操作"]...` | 操作して画像を撮り、画面の中身を文字で出す（ブラウザ不要） |
| `kagura new [directory] --web --factory <guard またはキットのパス>` | ゲームと差し替え可能な制作パイプラインを生成。[レシピとキット](../../docs/design/game-factory.md) |
| `kagura dev [project]` | MoonBit の変更監視とブラウザの再読み込み。既定ポート 8080 |
| `kagura build [project]` | JS release と静的サイトを `<project>/dist/` に出力 |
| `kagura studio` | チェックアウトの Studio を起動。既定ポート 5190 |
| `kagura capture [url]` | HUD を含むプレイ画面だけを PNG に保存 |
| `kagura profile [url]` | CPU/GPU の指標と Chrome CPU プロファイルを保存 |
| `kagura scene3d <check\|distance\|overlaps\|raycast> <snapshot.json>` | 3D シーンの snapshot を検査・問い合わせ（ブラウザ不要） |

`dev` / `build` は省略時に現在地から親のプロジェクトを探します。
`dev` / `studio` は `--port` と `--host` に対応します。ポートの優先順位は
`--port`、`PORT` 環境変数、既定値です。使用中のポートではエラー終了します。
Ctrl+C はサーバーと監視プロセスを停止します。POSIX では孫プロセスにも終了シグナルを送ります。

`build --out-dir <path>` の相対パスはコマンドを実行したディレクトリ基準です。
生成プロジェクトのビルドは Vite を使用します。出力先はビルド用のディレクトリを指定してください。
出力を HTTP サーバーで配信すると起動でき、サブディレクトリへの配置にも対応します。

## 3D の雛形

`kagura new my-game --3d` は、素体のキャラクターを操作するゲームを作ります。
走る・歩く・跳ぶ・殴る・転がる・しゃがむ操作と、殴ると倒れる相手、立ち話をする人が入っています。
素体と 19 種類のモーションは CC0 で、有料の生成サービスを使わずに試作を始められます。
モーションは骨の名前で対応付けるので、あとから別の人型モデルに替えても使えます。
手順は [画像から操作できるキャラクターを作る](../../docs/tools/character-pipeline.md#試作したゲームのキャラクターを差し替える) を参照してください。

生成したプロジェクトは 0.8.0 より新しい Kagura パッケージを必要とします。
次のリリースまでは、`--link <Kagura のチェックアウト>` を付けて生成するか、
チェックアウト内の同じゲームを `just dev character_starter` で動かしてください。
雛形のコードは `examples/demos-3d/character_starter` から作るため、変更したら `just cli-build` を実行します。

## チェックアウトのサンプルと Studio

既存のサンプル開発と Studio は Kagura のチェックアウトを使います。
インストール元を移動した場合は `KAGURA_ROOT` に新しい場所を指定してください。

```sh
pnpm install --frozen-lockfile
kagura dev hacknslash_3d
kagura build hacknslash_3d --out-dir output/game
just studio-install                       # Studio の初回準備
kagura studio
```

`pnpm kagura ...`、`just kagura ...`、`node cmd/kagura/main.ts ...` でも実行できます。
`pnpm link --global` でも `kagura` をリンクできます。
`moon install` がインストールする実行ファイル名も `kagura` です。

サンプルの `project` は example 名または MoonBit プロジェクトのパスです。
リポジトリのルートではゲームを指定してください。実行パッケージは module のルートまたは `src` に置きます。
サンプル用ビルドは HTML・JS・素材・共通ランタイムを揃えて出力し、前回の出力を成功後に置き換えます。
無関係なファイルがある出力先は拒否します。

## 操作して撮る

playkit で作ったゲームを、ブラウザも GPU も使わずに操作して撮ります。ビルドを含めて2〜3秒です。

```sh
kagura play "shot shots/title.png" "click start" "hold right+up 40" "shot shots/play.png"
```

```text
shots/play.png  (step 43)
  texts:   コイン 1/8 | 残り 0:39
  sounds:  Start, Coin
  state:   {"taken":1,"left":2358,"won":false}
```

空白を含む引数が操作、含まない引数がプロジェクトです。操作は1秒を60とする刻みで進みます。

| 操作 | 動作 |
| --- | --- |
| `click <id>` / `hover <id>` | ボタンや範囲を押す・指す。プレイヤーが押せないものは失敗 |
| `at <x> <y>` / `move <x> <y>` | 960×540 の座標を押す・指す |
| `drag <id> <id>` / `drag <x> <y> <x> <y>` | 押したまま動かして離す |
| `press` / `release` | ボタンを押したままにする・離す。間に `move` や `wait` や `shot` を挟める |
| `key <名前>` / `hold <名前[+名前]> <刻み>` | 1回押す・押し続ける。`enter` `space` `escape` `left` `a` など |
| `wait <刻み>` / `until <刻み> <文字>` | 待つ・画面にその文字が出るまで待つ |
| `shot <file.png>` | 撮る。1つも無ければ、最後に `output/play.png` へ撮る |

読めない文字、画面からはみ出した文字、重なった文字、ボタンより長い見出しを `problem:` で知らせます。
操作が失敗すると、そこで止まり、その画面を `output/stopped.png` に撮って終了コード 1 を返します。
`click` は2刻み、`hold` は指定した数に離す1刻みを足した時間が進みます。id には空白を使えます。
`--seed`（既定 1）で乱数の種、`--store saves.json` で保存データを渡します。
`--start <名前>` は、ゲームが `@kit.host_start()` で受け取る開始場面の名前です。後半の場面を、そこまで遊ばずに確かめられます（雛形の `Game::jump` が例）。
`--browser` は同じ操作を Chromium の WebGPU で行い、開発サーバーの起動と停止も引き受けます。
`--url` は起動済みのページに対して行います。どちらもプロジェクトの `@playwright/test` を使います（雛形には入っています）。

## 3D シーンの検査

`just render <example>` が書く `<example>.scene3d.json` を読み、配置を数値で確かめます。
計算は MoonBit（`cmd/inspect3d` から `@scene3d.query_scene3d_snapshot`）で、Node はファイルを読むだけです。

```sh
kagura scene3d check output/frames/arena3d/arena3d.scene3d.json --allow outside_view@arena/physics
kagura scene3d distance scene.scene3d.json world/player world/enemy
kagura scene3d overlaps scene.scene3d.json --json
kagura scene3d raycast scene.scene3d.json --from 0,10,0 --direction 0,-1,0
```

`check` は所見が 1 件でも許可されずに残ると、また使われなかった `--allow` があると終了コード 1 を返します。
重なりは `--tolerance`（既定 0.01）より深いものだけを数えます。物理で積んだ物体の接触を誤検出しないためです。
検査の種類と snapshot の形式は `docs/architecture/coordinates.md` にあります。

## 画面キャプチャと負荷計測

起動済みの Kagura ゲーム URL を指定します。別リポジトリで作成したゲームや公開サイトにも使えます。
実行するプロジェクトに Playwright をインストールしてください。Kagura のチェックアウトは不要です。

```sh
pnpm add -D @playwright/test
pnpm exec playwright install chromium
kagura capture http://localhost:8080/ --output output/game.png --width 390 --height 844
kagura profile http://localhost:8080/ --out-dir output/profile --samples 240 --profile-ms 4000
```

macOS はインストール済みの Google Chrome と Metal を使用し、その他では Chromium と SwiftShader を使用します。
`KAGURA_PLAYWRIGHT_CHROMIUM_PATH` で実行ファイル、`KAGURA_PLAYWRIGHT_CHROMIUM_ARGS` で追加引数を指定できます。
Playwright はこの 2 コマンドと `play --browser` でのみ読み込み、`new` / `dev` / `build` / ヘルプでは不要です。

両コマンドは `--url` でも URL を受け取り、省略時は `http://localhost:8080/` を使います。
ブラウザの表示領域を指定する `--width` / `--height`、`--headed`、待機時間を指定する `--timeout`（既定 30000 ms）に対応します。
キャプチャは Kagura の presentation contract が示す描画済みの領域だけを取得し、
未起動や無関係なページではエラーになります。既定の出力先は `output/game.png`、表示領域は 1600×900 です。
PNG の大きさはその中の実際のゲーム領域に従い、ページの余白は含みません。

`--target-fps`（既定 60、1〜1000）でフレーム予算を指定します。結果の読み方は [描画性能の計測](../../docs/performance.md#フレーム予算の読み方) を参照してください。
計測は既定 1280×900、`--samples` は 1〜3600、`--profile-ms` は 1〜60000 ms です。
`--warmup-ms`（既定 1000、0〜60000 ms）で描画開始後の待機を調整できます。
フレーム計測後に CPU サンプリングを開始し、その負荷がフレーム計測へ混入するのを避けます。

- `summary.json`：CPU 時間/フレーム、各指標の分位点と外れ値を除いた平均、時間のかかる関数、ページエラー
- `samples.json`：フレームごとの元データ。取得できない GPU 指標などは欠損のまま扱う
- `profile.cpuprofile`：Chrome DevTools で読み込める CPU プロファイル

計測の既定出力先は `output/cpu/<timestamp>/` です。ページエラーがあればレポート保存後に失敗を返します。
`just capture-web` / `just profile-web` と旧 `scripts/{capture-web,profile-web}.mjs` は同じ実装へ委譲します。

終了コードは成功 `0`、引数エラー `2`、起動失敗 `1`。子プロセスの失敗コードを引き継ぎます。

## 実装と検証

`cmd/kagura` はルートの `mizchi/kagura` module に属する実行パッケージです。
独立した `cmd/moon.mod` は持たず、ルートの manifest とリリースバージョンを共有します。
パッケージ名は `mizchi/kagura/cmd/kagura`、実行ファイル名は `kagura` です。

- `commands/`（`arguments.mbt` / `browser_arguments.mbt` / `scaffold.mbt`）: 型付きコマンド、引数検証、雛形の展開、JSON 境界
- `../diagnostics/*.mbt`: フレーム統計、CDP 指標・トレース・CPU プロファイルの集計。JS backend で配布コードを生成
- `browser.ts` / `performance.ts`: Playwright の接続とファイル出力、MoonBit 集計への JSON 境界
- `templates/web/`: リリースパッケージを使う Web 雛形。`.template` を外して生成
- `main_native.mbt` / `launcher_native.c`: `moon install` 用エントリと Node 起動の小さな FFI
- `main.ts` / `host.ts` / `process.ts`: Node のファイル・環境・プロセス操作
- `generate.ts`: esbuild でホストと生成済みの集計コードを束ね、雛形・ランタイムとともに native 用 MoonBit ソースに圧縮して埋め込み
- `cli.generated.js` / `cli.generated.d.ts`: MoonBit JS backend の生成物と JSON 境界の型宣言
- `scripts/{dev-server,build-game,web-project,web-demo-package}.mjs`: 既存ツールと共有するホスト処理

```sh
just cli-build       # 埋め込みソースと配布 ESM を再生成
just cli-install     # 再生成して moon install
just cli-check       # JS/native の warning-free check、生成物の一致、TypeScript の型検査
just cli-test        # 引数・雛形・パス解決・静的配布・エラー処理
just cli-e2e         # Playwright: インストール、新規作成、dev、再読み込み、build、Studio
```

次回公開後は、そのバージョンを `KAGURA_CLI_RELEASE_VERSION` に設定すると、
レジストリの CLI と依存パッケージだけを使った動作を検証できます。

```sh
pnpm exec playwright test --config cmd/kagura/playwright.config.ts scaffold
```

生成物も git に含めるため、利用者の `moon install` に事前の生成コマンドは不要です。
ホスト・テンプレート・ブラウザランタイムを変更したら `just cli-build` を実行してください。
E2E ではリリース前の検証用に限り、生成先へ一時的な `moon.work` を追加してローカル module を参照します。
この workspace は配布する雛形には含めません。

`cmd/` は利用側のパッケージ群で、ルート module の release staging に含めます。
core / engine / game / platform から CLI へ依存させません。
