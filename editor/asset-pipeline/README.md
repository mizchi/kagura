# ファクトリー間のアセット受け渡し

画像生成、映像計測、ゲーム用変換を別のプログラムで動かすための試作。各ファクトリーは**版の付いた入力ポートと出力型**を宣言する。接続は [pipeline.json](example/pipeline.json) が持つ。生成機の名前やインストール場所は入力ポートに含めない。

[制作ツールの使い分け](../README.md)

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

レシピの整数フィールドは Int32 の範囲に収まる整数値を受理する。JSON の `1` と `1.0` は等価で、`1.5` は拒否する。時計の標準表現は `"Presentation"` と `"Simulation"`。既存の MoonBit デコーダーに合わせ、配列表現では先頭のタグを読み、後続要素を無視する。

### レシピだけを試す／イベントを重ねて試す

どちらも `moon run editor/asset-pipeline/sample --target js` の標準入力に JSON を渡す。レシピそのものを渡すと上の例と同じ 60 Hz・60 フレームの描画トレースになる。着地のように複数の発火を重ねる場合は、`recipe`、`anchor`（x、y、width、height、angle）、`ages_ms` を持つオブジェクトを渡す。`ages_ms` はフレームごとの経過時間の配列で、例えば `[[], [0], [17, 0]]` は無発火、最初の発火、17 ms 後に次の発火を重ねた3フレームを表す。任意時刻の再生も同じ形式を使う。旧 `sample_cues` を直接呼んでいた場合は、入力に `"anchor": {"x":0,"y":0,"width":14,"height":8,"angle":-1.5707963267948966}` を足して `sample` に渡すと同じ着地トレースを得られる。

透過 PNG からマスクだけを取り出すには `python editor/asset-pipeline/alpha_frames.py frame_*.png` を使う。出力はフレーム → 行 → アルファ値（0〜255）の JSON 配列になる。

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

## 着地マーカーから砂埃と音を出す

[動作例のグラフ](example/landing/pipeline.json) は、モーション変換が保存した [実測レポート](example/landing/report.json) を読み込む。マーカー、砂埃レシピ、着地音を別々に生成してから、型付きの3つの入力ポートで結び付ける。最終パッケージに全ペイロードを含むので、元の動画や中間ストアは再生時に不要。

| 型 | 規約 |
| --- | --- |
| kagura.motion.markers/1 | 1クリップの markers.json。at_us はクリップ先頭からの整数マイクロ秒、end_us は最後の有効な時刻。末尾ちょうども含む。同時刻のイベントは元の並びを保持。source_start_us と接地推定状態はメタデータ。 |
| kagura.audio.pcm16/1 | sound.wav はモノラルの16-bit PCM。WAV ヘッダーとメタデータにサンプルレートとサンプル数を保持。音源に先行無音がある場合はそのまま再生する。 |
| kagura.av.cue-track/1 | track.json の trigger と同名の全マーカーで、同梱の recipe.json と sound.wav を一度ずつ起動する。他のマーカーはクリップ内の文脈として保持。 |

録画から得たマーカーは秒単位で小数点以下6桁までなので、ここでの整数マイクロ秒への変換はその精度を保つ。順方向の1回再生では、イベント時刻以上の最初のフレーム・音声サンプルで出力する。描画時のエフェクト年齢には正確なクリップ時刻との差を使う。重なる効果は独立して描画し、音は加算後に16-bitの範囲へ収める。クリップ末尾で起きた着地の余韻もレンダリングする。

~~~sh
d=editor/asset-pipeline
pack=$(python "$d/pipeline.py" run "$d/example/landing/pipeline.json" landing --out output/assets)
python "$d/render_cues.py" "$pack" output/landing
~~~

プレビューには NumPy、Pillow、ffmpeg、MoonBit、Node.js が必要。出力は音声付き landing.mp4、非圧縮 mix.wav、計測 sync.json。動画の丸印は踏み切り・頂点・着地による模式表示。砂埃の描画命令は実際の Kagura fx2d サンプラーから取る。PCM の発音開始は10 ms以上の無音後の最初の非ゼロサンプル、砂埃の開始はエンコード前の画素変化から得る。音源・レシピの立ち上がりや重なりによって、測定した開始数はトリガー数と異なりうる。

| 縄跳びの着地（秒） | 0.40 | 0.92 | 1.40 | 1.84 | 2.36 | 2.96 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 砂埃の初出フレーム（60 Hz、0始まり） | 24 | 56 | 84 | 111 | 142 | 178 |
| PCM の発音開始（48 kHz、0始まり） | 19200 | 44160 | 67200 | 88320 | 113280 | 142080 |

6回とも予定した出力位置と一致。スクワットと、接地判定が保留になった踏み台映像のレポートではどちらも0回。音だけを44.1 kHzの別素材に交換するテストでは、マーカーと砂埃の素材IDが維持される。数値はオフライン再生の同期を表す。

## さらに拡張できる素材

| 次に受け渡す素材 | 既存フォーマットを使う部分 | 型の版で合意したい意味 |
| --- | --- | --- |
| 効果音 | PCM WAV とイベントマーカー | サンプルレート、チャンネル配置、イベントのサンプル位置、ゲイン基準 |
| リグ付きモーション | GLB とクリップ・マーカー索引 | クリップ内の時刻、対象リグとボーン名、ルートモーション、landing の基準 |
| モデル・マテリアル | GLB と必要なテクスチャ | 単位、軸、ピボット、色データ／線形データの用途、LOD |
| 評価結果 | 計測 JSON と任意のプレビュー | 評価対象の素材 ID、評価器の版、固定入力、fps、ROI、結果の単位 |

PCM とモーションマーカーの実装範囲は上記のとおり。リグ本体のパッケージ化、3D素材、評価レポートの交換用の型は今後の候補。
