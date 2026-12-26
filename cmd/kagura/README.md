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
| `kagura new [directory] --web --factory <guard またはキットのパス>` | ゲームと差し替え可能な制作パイプラインを生成。[レシピとキット](../../docs/design/game-factory.md) |
| `kagura dev [project]` | MoonBit の変更監視とブラウザの再読み込み。既定ポート 8080 |
| `kagura build [project]` | JS release と静的サイトを `<project>/dist/` に出力 |
| `kagura studio` | チェックアウトの Studio を起動。既定ポート 5190 |
| `kagura capture [url]` | HUD を含むプレイ画面だけを PNG に保存 |
| `kagura profile [url]` | CPU/GPU の指標と Chrome CPU プロファイルを保存 |
| `kagura play [project] [行]...` | ブラウザなしでゲームを操作し、変わったことを報告。[説明](#ゲームを操作して確かめる) |
| `kagura mcp` | 同じ操作を MCP のツールとして AI エージェントへ公開 |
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

`kagura play` でもキャラクターを読み込みます。位置は `scene player position`、動きと体力は
`state player.motion` や `state rival.health` で確かめます。`shot` の画像にもキャラクターが写ります。
相手を倒すまでの操作を `playtests/knock-down.json` に入れてあります。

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

## ゲームを操作して確かめる

`kagura play` はゲームをビルドし、ブラウザも GPU も使わずに 1 tick ずつ進めます。
操作と確認を 1 行ずつ渡すと、画面と状態の変化を文章で返します。

```sh
kagura play factory                                   # 最初の画面に何があるか
kagura play factory "click start" "wait 60"           # 操作して、変わったことを見る
kagura play factory "click start" "expect state screen == play" --save playtests/start.json
kagura play --file playtests/start.json               # 保存した操作をテストとして実行
kagura play "click start" "hold right+up 40" "shot shots/play.png"   # 今いるプロジェクトで、画像も撮る
```

空白を含む操作の行から始めると、プロジェクト名は省略でき、現在地から親へ探します。

| 行 | 動作 |
| --- | --- |
| `click <対象>` / `hover` / `press` / `release` / `drag <対象> <対象>` | ポインターの操作。対象は UI ノードの id か文字、または `x,y` |
| `key <名前>` / `hold <名前> <tick 数>` | キーを押す、押し続ける。`key shift+a`、`hold right+up 40` も可 |
| `wait <tick 数>` | 何もせず進める。60 tick が 1 秒 |
| `until <条件> [within <tick 数>]` | 条件が成り立つまで進める。既定の上限は 600 tick |
| `expect <条件>` | 成り立たなければそこで止める |
| `set <対象> <フィールド> <数値>` | ゲームが編集を許可したフィールドを変える |
| `shot <file.png>` | その時点の画面を撮る。途中で止まったときは `output/stopped.png` にも撮る |
| `storyboard <フォルダ> [beside <前のフォルダ>]` | 次のシーンを最後まで流し、台詞とカットごとに撮って `index.html` に並べる。[絵コンテ](../../docs/design/stand-ins.md#絵コンテで見比べる) |

条件は `ui <id> [項目]`、`state <パス>`、`scene <パス> [項目]`、`field <対象> <名前>`、`screen`（画面の文字全部）、`tick` に
`exists` / `missing` か、`==` `!=` `<` `<=` `>` `>=` `contains` と値を続けます。一覧が空であることは `== []` と書きます。
行を間違えるか `kagura play . help` とすると、全部の書き方を表示します。

失敗した行があると終了コード 1 を返し、実際の値を示します。
`--observe ui|state|scene|fields[:パス]` は終了時の内容を、`--screenshot` は画面を出力します。
`--json` は同じ報告を JSON で返します。
`--initial-state <名前>` は、ゲームが名前で知っている場面から始めます。後半の場面を、そこまで遊ばずに確かめられます。
`--store saves.json` は、保存データをファイルから読んで始め、終わりに書き戻します。

ゲームが公開したものだけを読めます。UI は `@ui` の snapshot、3D は `@scene3d` の snapshot、
状態は [`@inspection.publish_state`](../../engine/inspection/README.md#状態を読めるようにする) で公開します。

### playkit のゲーム

[playkit](../../playkit/README.md) で作ったゲームは、画面の文字とボタン、`snapshot` の状態を最初から公開しています。
鳴らした音と、読めない文字・はみ出した文字・重なった文字などの表示の問題も報告します。
`stage` の立体は、CPU が描いて画像に入れます。
`--initial-state` の名前は `@kit.host_start()` で受け取ります（雛形の `Game::jump` が例）。

`--browser` は同じ操作を Chromium の WebGPU で行い、開発サーバーの起動と停止も引き受けます。
`--url` は起動済みのページに対して行います。どちらもプロジェクトの `@playwright/test` を使います（雛形には入っています）。
`sin` や `atan2` を規則に使うゲームは、末尾の桁が Node とブラウザで違うため、長い操作の結果が変わることがあります。

### 毎回同じ結果になる条件

時計は tick で進み、`Math.random` と `crypto.getRandomValues` は `--seed`（既定 1）に従います。
保存データは、`--store` が無ければ空から始まります。`fetch` はプロジェクト内のファイルだけを返し、ネットワークには接続しません。
音は鳴りません。画像は CPU が描きます。3D は、playkit の `stage` と、`@draw3d` の基本の陰影（`shader3d_lit*`）だけが写ります。
ほかのシェーダー（PBR、影、インスタンス描画など）の命令は描かず、その数を警告します。3D の配置は `--observe scene` で読みます。

`--save` は同じ操作をもう一度実行し、最後の画面と状態が一致することを確かめてからファイルに書きます。
`--file <ファイル> --exact` はその画面と状態まで比較します。見た目を変えると一致しなくなるため、
通常のテストには `expect` を書き、`--exact` を付けずに実行します。

ゲームは別スレッドで動きますが、隔離環境ではありません。信頼できるプロジェクトだけを実行してください。

### AI エージェントから使う

`kagura mcp` は標準入出力の MCP サーバーです。`kagura new --web` は、これを登録した `.mcp.json` と、
使い方を書いた `AGENTS.md` を生成します。手動で登録するときの設定は次のとおりです。

```json
{"mcpServers": {"kagura": {"command": "kagura", "args": ["mcp"]}}}
```

| ツール | 動作 |
| --- | --- |
| `play_start` | ビルドして開始し、画面と状態を返す。コンパイルエラーも結果として返す |
| `play_act` | 行を実行し、変わったことを返す。`shot` と `storyboard` の行、`screenshot` の画面も返す（ファイルには書かない） |
| `play_observe` | UI・状態・3D シーン・フィールドのどれかを詳しく読む |
| `play_screenshot` | 画面を PNG で返す |
| `play_reload` | コードの変更後に再ビルドし、同じ操作で同じ場面まで戻る。変更前との違いを返す |
| `play_save` / `play_run` | 操作を保存する、保存した操作を実行する |
| `play_stop` | 終了する |

呼び出しの間、ゲームは止まっています。同時に開けるのは 4 つまでです。
読み書きとゲームの実行は、サーバーを起動したディレクトリの中に限ります。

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
`just capture-web` / `just profile-web` と旧 `scripts/{capture-web,profile-web}.ts` は同じ実装へ委譲します。

終了コードは成功 `0`、引数エラー `2`、起動失敗 `1`。子プロセスの失敗コードを引き継ぎます。

## 実装と検証

`cmd/kagura` はルートの `mizchi/kagura` module に属する実行パッケージです。
独立した `cmd/moon.mod` は持たず、ルートの manifest とリリースバージョンを共有します。
パッケージ名は `mizchi/kagura/cmd/kagura`、実行ファイル名は `kagura` です。

- `commands/`（`arguments.mbt` / `browser_arguments.mbt` / `scaffold.mbt`）: 型付きコマンド、引数検証、雛形の展開、JSON 境界
- `../diagnostics/*.mbt`: フレーム統計、CDP 指標・トレース・CPU プロファイルの集計。JS backend で配布コードを生成
- `../../core/playtest/*.mbt`: 操作スクリプトの解釈と変化の比較。playkit も同じものを使う
- `../playtest/*.mbt`: それをホストに渡す窓口と MCP の応答。JS backend で配布コードを生成
- `play/`: ゲームを動かす Worker、時計・乱数・ファイルの差し替え、ビルドと標準入出力、ブラウザでの実行
- `browser.ts` / `performance.ts`: Playwright の接続とファイル出力、MoonBit 集計への JSON 境界
- `templates/web/`: リリースパッケージを使う Web 雛形。`.template` を外して生成
- `main_native.mbt` / `launcher_native.c`: `moon install` 用エントリと Node 起動の小さな FFI
- `main.ts` / `host.ts` / `process.ts`: Node のファイル・環境・プロセス操作
- `generate.ts`: esbuild でホストと生成済みの集計コードを束ね、雛形・ランタイムとともに native 用 MoonBit ソースに圧縮して埋め込み
- `cli.generated.js` / `cli.generated.d.ts`: MoonBit JS backend の生成物と JSON 境界の型宣言
- `scripts/{dev-server,build-game,web-project,web-demo-package}.ts`: 既存ツールと共有するホスト処理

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
