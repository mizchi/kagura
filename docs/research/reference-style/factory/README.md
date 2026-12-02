# イベントから演出を生成する

AFTERSHIFT はガード成立地点に金属光と火花を出す。カードゲームは使用成功時に、選んだ敵の枠、または対象指定不要カードの配置エリアを光らせる。画面レイアウトを毎回解決するのでリサイズにも追従する。カード側は軽減モーション設定を尊重する。ゲームの音、停止時間、入力受付は既存のイベント処理が決める。

共通の MoonBit パッケージは [engine/fx2d](../../../../engine/fx2d)。呼び出し側はイベントからの経過時間を2種類（ゲーム進行・演出）、描画位置、枠の大きさ、向き、強度を渡す。レシピはレイヤーごとに時計、ブラシ、色、発光カーブを持つ。再生位置を巻き戻しても同じ描画データが得られる。既存の [Effect Studio](../../../../editor/effect-studio/) は3D粒子の制作に使える。今回の2D実装ではゲームとUIが共用する Scene に描画する。

| ブラシ | 生成に使うもの | 適用例 |
| --- | --- | --- |
| Border | 矩形と線幅 | カード配置先、ガードの金属光 |
| Sparks | 接触面の法線、到達距離、粒数、サイズ | ガードで攻撃側に散る火花 |
| Flipbook | 時系列の小さいアルファマスクと着色 | カード中央のきらめき |

レシピは MoonBit の JSON 往復に対応する。プリセットの quick / sustained は上位ディレクトリの2本の空振りプロファイルに基づく。onset_ms は開始、duration_ms は最初の非表示時刻までの長さ、sampled_ms は最初から最後の可視サンプルまでの長さ。外部で作った等寸の透過 PNG 連番は次のコマンドで Flipbook の frames 配列に変換できる。小さい単色マスク向けで、大きな多色素材には既存の sprite sheet 再生 API が適する。

~~~sh
python docs/research/reference-style/factory/alpha_frames.py frame_*.png > frames.json
~~~

## 比較と再測定

リポジトリ直下で実行する。ビューア生成には MoonBit・Node.js・Python 3、測定には Playwright Chromium、Pillow と NumPy が必要。

~~~sh
python docs/research/reference-style/factory/build.py output/fx2d/effect-factory.html
node docs/research/reference-style/factory/capture.mjs output/fx2d/effect-factory.html output/fx2d/captures
python docs/research/reference-style/factory/measure.py output/fx2d/captures
~~~

ビューアはゲームと同じ sampler の出力を HTML に埋め込む。左と右を同時に再生するか、スライダーで1フレームずつ動かせる。「開始フレーム」は開始以外を固定。「描画方式」は場面の標準時刻でブラシを切り替える。金属ガードは接触、カードは使用成功が時刻ゼロ。

Chromium の比較画面から60 Hz相当でCanvasの画素を採取し、6フレームの背景と24フレームのイベントを既存の extract.measure に入力した。2場面 × 2開始時刻 × 4描画方式の全16条件で開始は33 / 67 ms。表は各場面の標準開始で、最大増光の半値以上を保った時間（ms）。

| 場面 | 開始 | 合成 | 図形 | 粒子 | 連番 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 金属ガード | 33 | 50 | 50 | 33 | 67 |
| カード配置 | 67 | 117 | 117 | 117 | 67 |

小さな連番だけは検出に必要な信号強度を確保するため中央を切り出した。ガードの粒子は拡散中に縮み、図形より早く画面上の増光が弱くなる。同じレイヤー強度でも、画素の明るさは描画面積で変わる。この結果は固定した比較画面上の測定値。実プレイでガードを読めるか、次のカードを選びやすいかは別途プレイ比較の対象となる。

[ファクトリー間の中間素材と接続例](../../../../editor/asset-pipeline/README.md)
