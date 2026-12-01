# ファクトリー間のアセット受け渡し

画像生成、映像計測、ゲーム用変換を別のプログラムで動かすための試作。各ファクトリーは**版の付いた入力ポートと出力型**を宣言する。接続は [pipeline.json](example/pipeline.json) が持つ。生成機の名前やインストール場所は入力ポートに含めない。

## 動く例

付属の2枚の透過 PNG からひとつの画像素材を作る。空振り計測から作った2本の発光カーブを、それぞれ同じ画像に接続する。下流の MoonBit サンプラーは、実ゲームと同じ fx2d.Recipe の JSON デコーダーと sample メソッドを呼ぶ。

リポジトリ直下で実行する。変換は Python 3 と Pillow、再生確認は Node.js 22.13+ と Kagura の MoonBit 開発環境を使う。

~~~sh
d=editor/asset-pipeline
tap=$(python "$d/pipeline.py" run "$d/example/pipeline.json" tap --out output/assets)
confirm=$(python "$d/pipeline.py" run "$d/example/pipeline.json" confirm --out output/assets)
python "$d/pipeline.py" inspect "$tap"
python "$d/pipeline.py" read "$tap" recipe.json | moon run "$d/sample" --target js > output/tap-trace.json
python "$d/pipeline.py" read "$confirm" recipe.json | moon run "$d/sample" --target js > output/confirm-trace.json
python -m unittest discover -s "$d"
~~~

60 Hz で60フレーム再生した結果、図形を出したのは tap がフレーム2〜7、confirm が4〜10（0始まり）。ストアにはカーブ2個、画像1個、レシピ2個が残る。ここで測っているのはランタイムが返す描画命令。

## 受け渡しの契約 v1

拡張子 .kasset の実体は ZIP。ルートの manifest.json は UTF-8、実データは同じ ZIP の相対パスに置く。ZIP 内のすべてのペイロードを files に順序付きで列挙し、各ファイルのバイト列の SHA-256 を記録する。絶対パス、親ディレクトリ参照、重複エントリは認めない。アセット単体で読み出せる。親の素材や生成モデルは再生時に不要。

共通フィールドは [manifest.schema.json](manifest.schema.json) に記載。format は梱包仕様、kind は内容の意味と版。互換性を壊す変化は新しい kind または format にする。既存版で読めないときは変換ファクトリーを明示的に挟む。たとえば RGB 画像からマスクを推定する処理は、透過 PNG の読み込みとは別工程になる。

素材 ID は **manifest.json そのもののバイト列の SHA-256**。別実装が JSON を再整形してもパッケージとして読めるが、ID は変わる。PNG の元バイト列は保存する。ストアは ID ごとに完成したパッケージを公開する。出力の重複はまとめるが、このランナーは同じグラフを再実行すると各変換を再計算する。

| 型 | ペイロードと規約 | 次段に渡す意味 |
| --- | --- | --- |
| kagura.fx.pulse/1 | pulse.json の rate は1秒当たりの tick 数を正の整数比 [分子, 分母] で表す。onset はイベントからの tick、duration は開始から排他的終了までの tick、span は最後のサンプルまでの tick。samples は 0〜1 を等間隔に取り、線形補間する。span 以降は末尾値を保持する。 | イベントを基準にした一度の明るさ変化。シミュレーション／演出時計の割当は利用側で決める。 |
| kagura.image.rgba-sequence/1 | 同寸の8-bit straight-alpha RGBA PNG を frames/000000.png から順に格納。metadata に width と height（px）。左上原点、右が +X、下が +Y。元の RGB と PNG メタデータを保存する。 | 時間未割当の画像列。今回の変換はアルファだけを使い、効果の持続時間に等配分する。 |
| kagura.fx2d.recipe/1 | recipe.json が Kagura の fx2d.Recipe にデコードできる。今回の合成器は単色 Flipbook を1レイヤー生成。pixel は1マスク画素の描画サイズ、color は24-bit RGB、clock は Presentation または Simulation。 | エンジン固有の再生用成果物。元の PNG、カーブ、ゲームの停止時間を変更せずレシピを作り直せる。 |

サンプル周期の丸め誤差で 67 ms が60 Hzの5フレーム目にずれないよう、計測プロファイルからの取り込み時に指定 fps と観測周期を照合し、整数 tick を復元する。終了未観測のカーブはこの one-shot 型に取り込まない。小さいマスクはランタイム用に展開してよい。大きな連番の交換には PNG のままの画像素材を使い、必要ならアトラスを生成する別の出力を足す。

## 別のツールから接続する

生成側は manifest と所定のペイロードを出すだけでよい。provenance.producer に変換器と版、inputs に元データのハッシュまたは入力ポート別の親 {kind, sha256}、parameters に結果に影響する設定を記録する。生成 AI を使った場合はモデル・ワークフローのリビジョン、seed や素材の出典もここに置ける。来歴を追うには親パッケージを保管する。

たとえば Blender で書き出した連番を一度だけパッケージ化し、次のようにグラフの glyph ノードを置き換える。ファイルの場所はグラフからの相対パス。再ビルドで同じ入力に固定する場合は inspect の id を sha256 に指定する。

~~~json
{"glyph": {"asset": "shared/sparks.kasset", "kind": "kagura.image.rgba-sequence/1"}}
~~~

ノード名と物理配置は ID に含まれない。ファクトリーは入力ポートの期待型と中身のハッシュを照合する。同じ画像をプレビュー用とゲーム用に分岐させる場合も、同じ入力を参照できる。

## 音声・モーション・3Dへの拡張案

| 次に受け渡す素材 | 既存フォーマットを使う部分 | 型の版で合意したい意味 |
| --- | --- | --- |
| 効果音 | PCM WAV とイベントマーカー | サンプルレート、チャンネル配置、イベントのサンプル位置、ゲイン基準 |
| リグ付きモーション | GLB とクリップ・マーカー索引 | クリップ内の時刻、対象リグとボーン名、ルートモーション、landing の基準 |
| モデル・マテリアル | GLB と必要なテクスチャ | 単位、軸、ピボット、色データ／線形データの用途、LOD |
| 評価結果 | 計測 JSON と任意のプレビュー | 評価対象の素材 ID、評価器の版、固定入力、fps、ROI、結果の単位 |

この4種類は候補。特に landing のようなマーカーを独立した入力にすると、足元の砂埃と着地音がひとつの出来事を参照でき、生成器を交換しても同期の基準を維持できる。
