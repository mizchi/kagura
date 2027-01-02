# Kagura モジュールカタログ

作りたい機能から、最初に使うパッケージと次に足す部品を選ぶ。左列は実装へのリンク。右列にはそのパッケージを直接使う作例、手順書、テストを載せた。

| やりたいこと | 最初に使うもの | 必要になったら |
| --- | --- | --- |
| 新しいゲームを作り始める | [playkit と雛形](#新しいゲームを作り始める) | 規則に使う部品は、この表の下の各節から足す |
| 小さなゲームを動かす | [scene で画面を作る](#ゲームの起動と入力) | 入力の変化は `inputstate`、移動・決定は `inpututil` |
| アクションの手応えを作る | [発生・先行入力・ヒットストップ](#行動のタイミングと先行入力) | [構えの慣性](#3d-モデルとモーション)と[軌跡や火花](#3d-描画と演出) |
| 操作を教えてスキルを解放する | [tutorial で到達段階を持つ](#チュートリアルと装備) | 付け替えは `loadout`、荷物の形や配置は `inventory` |
| マップをつなぐ | [scene_flow で行き先を決める](#シーンとマップの接続) | 配置とポータルは `scene_data`、フェードは `scene_manager` |
| ランダムな地形を歩かせる | [terrain3d と pathfind](#地形と物理) | 高低差を含む移動には `physics3d` と `character3d` |
| 2D のステージを描く | [sprite2d と tilemap2d](#2d-描画と画像) | コマ送りは `animation2d`、火花は `fx2d` |
| メニューや HP を表示する | [UI と文字](#ui-と文字) | 操作できる画面は `kagura_ui`、情報表示は `hud` |
| 3D のキャラクターを動かす | [モデルとモーション](#3d-モデルとモーション) | [カメラ、描画、光、粒子、音](#3d-描画と演出) |
| 数値や遊び心地を調整する | [経済モデルとバランス探索](#ゲームバランスと体験の計測) | [設定を編集し、プレイを比較する](#制作と検証の補助ツール) |
| 素材を作る | [Studio と素材制作](#studio-と素材制作) | [モーションや音を合成する](#制作と検証の補助ツール) |
| 遅いフレームを調べる | [計測とデバッグ](#計測とデバッグ) | [実験とベンチマーク](#実験とベンチマーク) で処理を切り分ける |
| 実行環境を増やす | [実行基盤とホストの接続](#実行基盤とホストの接続) | [Web とネイティブの実装](#web-とネイティブの実装) を参照 |

```sh
just modules                  # 分野ごとの件数
just modules スキル           # 用途や名前で探す
just modules 3d 描画          # 複数語はすべて含む項目
just modules particle3d       # 同名のパッケージを比較
just modules 実験API          # 変更の可能性がある Tier C の項目
just dev scene_demo           # WASD で移動、Space で 10 点加算
```

**依存の追加**　`moon.mod` にはモジュール名、`moon.pkg` には表のパッケージ名を指定する。たとえば [game/moon.mod](../../game/moon.mod) の `mizchi/kagura_game` に依存すれば、[この作例](../../examples/games/hacknslash_3d/game/moon.pkg) のように次の 2 つを使える。

```moonbit
import {
  "mizchi/kagura_game/tutorial",
  "mizchi/kagura_game/loadout",
}
```

ディレクトリの途中に別の `moon.mod` があれば、そこから別モジュールになる。たとえば [engine/ui](../../engine/ui/moon.mod) は `mizchi/kagura_ui`。配布対象は [リリース設定](../../scripts/release-policy.ts) を参照。ゲームを丸ごと探す場合は [作例一覧](../../examples/README.md) へ。

**採用の目安**　[API Tiers](../architecture/api-tiers.md) の Tier C は「実験API」、Tier D は「内部実装」と記載した。前者は変更を見込んで取り入れ、後者は基盤の調査に使う。分類が未定のものもあるため、印のない項目の安定性は個別に確認する。

## 新しいゲームを作り始める

`kagura new my-game --web` で、遊べる小さなゲームができる。`--template 3d` なら物理で動く立体のゲーム。規則は `rules.mbt`、画面は `main.mbt` に分かれていて、書き換えて自分のゲームにする。同梱の `AGENTS.md` に、手順と関数の早見表がある。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_playkit`](../../playkit/) | 実験API。1手の `step` と1画面の `draw` を書いて `@kit.run` に渡す。ボタン、日本語の文字、画像、音、浮き文字や揺れ、広い地図を映すカメラ、開始と結果の画面を含む。 | [解説](../../playkit/README.md) · [tower_defense](../../examples/games/tower_defense/) |
| [`mizchi/kagura_playkit/stage`](../../playkit/stage/) | 実験API。箱・玉・柱・床を置くだけで、光と影のついた立体を描く。画面の点と床の上の点を互いに変換する。 | [雛形](../../cmd/kagura/templates/game3d/) |
| [`mizchi/kagura_playkit/icons`](../../playkit/icons/) | 実験API。剣、幽霊、コインなどの1色の絵を名前で選ぶ。 | [雛形](../../cmd/kagura/templates/game2d/) |
| [`mizchi/kagura_playkit/testing`](../../playkit/testing/) | 実験API。画面のボタンを、見えていて押せるときだけ押すテストを書く。カットシーンを、どこで飛ばしても同じ状態になるか調べる。 | [テスト](../../playkit/testing/testing_test.mbt) |

## ゲームの起動と入力

`playkit` を使わずに画面から組むなら `scene`。自分で更新と描画を分けるなら `application`、既存のループに固定時間刻みだけ取り入れるなら `kagura` を使う。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_engine/scene`](../../engine/scene/) | 2D の画面を関数で宣言し、状態に応じて図形や文字を差し替える。作例の入口は `@scene.run_game`。 | [scene_demo](../../examples/demos-2d/scene_demo/) |
| [`mizchi/kagura_engine/application`](../../engine/application/) | `Game` の更新と描画を実装し、起動オプションを渡して動かす。 | [runtime_smoke](../../examples/smoke/runtime_smoke/) |
| [`mizchi/kagura`](../../) | 既存のループに固定時間刻みを取り入れ、更新回数と描画補間率を求める。 | [テスト](../../facade_test.mbt) |
| [`mizchi/kagura_core`](../../core/) | `InputSnapshot` やフレーム予算を作る。描画なしの再現テストにも使える。 | [解説](../../core/README.md) · [scene_demo](../../examples/demos-2d/scene_demo/) |
| [`mizchi/kagura_core/inputstate`](../../core/inputstate/) | キー、マウス、タッチ、ゲームパッドを押した瞬間・離した瞬間や押下時間を調べる。`InputGate` は、許した入力だけをゲームに渡す。`PressLatch` は、すぐ離したキーも1回は押したことにする。 | [scene_demo](../../examples/demos-2d/scene_demo/) |
| [`mizchi/kagura_game/inpututil`](../../game/inpututil/) | WASD や方向キーを移動、複数のボタンを決定としてまとめて扱う。 | [scene_demo](../../examples/demos-2d/scene_demo/) |
| [`mizchi/kagura_game/ecs`](../../game/ecs/) | 実験API。大量のオブジェクトを部品の組み合わせで検索し、移動や寿命を一括更新する。 | [ecs_demo](../../examples/demos-2d/ecs_demo/) |

## 行動のタイミングと先行入力

**攻撃中に次の入力を予約する例**　[ベルトアクション](../../examples/games/belt_action/sim/update.mbt) では攻撃と回避を別々に保持し、回避を先に判定する。[VESPER](../../examples/games/vesper/sim/combat.mbt) では一つの枠に最後の入力を残す。どちらも入力と火花の更新後に `consume_tick()` を呼び、停止中は技の進行と入力の期限を止める。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_game/action_timing`](../../game/action_timing/) | 技の発生・有効期間・硬直とキャンセル可能な時刻を決める。先行入力には `Buffer[T]` を使う。 | [vesper](../../examples/games/vesper/sim/) · [belt_action](../../examples/games/belt_action/sim/) |
| [`mizchi/kagura_game/hitstop`](../../game/hitstop/) | 命中時のヒットストップ中も入力や演出を更新する。複数の停止要求は既定で最長を採用する。`replace=true` で上書き、`cancel()` で解除できる。 | [vesper](../../examples/games/vesper/sim/) · [belt_action](../../examples/games/belt_action/sim/) · [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |

## チュートリアルと装備

**段階的にスキルを解放する例**　[課題の定義](../../examples/games/hacknslash_3d/game/tutorial.mbt)で到達段階を判定し、[スロット操作](../../examples/games/hacknslash_3d/game/hunter_slots.mbt)に利用条件を渡す。セーブには課題の ID と枠の中身を別々に残す。条件、報酬、初期配置はゲーム側が決める。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_game/tutorial`](../../game/tutorial/) | 操作を順番に教える。途中再開には `checkpoint`、スキルの解放判定には `reached` を使う。 | [解説](../../game/tutorial/README.md) · [hacknslash_3d](../../examples/games/hacknslash_3d/game/) |
| [`mizchi/kagura_game/loadout`](../../game/loadout/) | スキルや道具を固定数のスロットに割り当て、付け替える。重複時の交換やセーブ復元時の検査も行う。 | [解説](../../game/loadout/README.md) · [hacknslash_3d](../../examples/games/hacknslash_3d/game/) |
| [`mizchi/kagura_game/inventory`](../../game/inventory/) | 複数マスの品物を置くインベントリ。回転、配置プレビュー、装備交換前後の能力比較を扱う。 | [hacknslash_3d](../../examples/games/hacknslash_3d/game/) |
| [`mizchi/kagura_game/progression`](../../game/progression/) | レベルアップに必要な経験値、ドロップのレア度や重み付き抽選を決める。 | [hacknslash_3d](../../examples/games/hacknslash_3d/game/) |
| [`mizchi/kagura_game/interactable2d`](../../game/interactable2d/) | 平面上の拾える物や通行を遮る物を区別し、手の届く候補を探す。 | [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |
| [`mizchi/kagura_game/gameplay2d`](../../game/gameplay2d/) | 取得後の回復・装備の扱いや、平面上で移動方向を徐々に変える処理を組む。 | [hacknslash_3d](../../examples/games/hacknslash_3d/game/) |
| [`mizchi/kagura_game/inventory_web`](../../game/inventory_web/) | JS の所持品画面から配置や能力比較を呼ぶ。判定の本体は `inventory`。 | [テスト](../../game/inventory_web/inventory_wbtest.mbt) |

## シーンとマップの接続

**ポータルで別のマップへ移る例**　[配置を読み込み](../../examples/games/arena3d/scenes/)、[遷移表を作る](../../examples/games/arena3d/flow/)。遷移先のロード成功時に `commit`、失敗時に `cancel` する。画面のフェードが必要なら描画側で加える。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_game/scene_flow`](../../game/scene_flow/) | 分岐、リトライ、出口のないマップを遷移表で検証する。ロード中の二重遷移も防ぐ。ゲームの enum のまま状態を持つなら `SceneState`。 | [解説](../../game/scene_flow/README.md) · [arena3d](../../examples/games/arena3d/flow/) |
| [`mizchi/kagura_game/scene_document`](../../game/scene_document/) | 制作時のノード、アセット、アクションを読み、`compile_entities` で実行用の配置に変換する。 | [arena3d](../../examples/games/arena3d/scenes/) |
| [`mizchi/kagura_game/scene_data`](../../game/scene_data/) | 実行時の物体配置、通行判定、ポータルの行き先を共有する。 | [arena3d](../../examples/games/arena3d/scenes/) |
| [`mizchi/kagura_game/scene_manager`](../../game/scene_manager/) | 実験API。場面ごとに更新と描画を切り替え、フェードの進行率を得る。 | [terrain_demo](../../examples/demos-3d/terrain_demo/) |
| [`mizchi/kagura_engine/scene2d`](../../engine/scene2d/) | 2D の座標系、背景、図形を JSON から読み、ID で要素を引く。画面を組む関数は `scene`。 | [flappy_bird](../../examples/games/flappy_bird/scenes/) |
| [`mizchi/kagura_game/scene_flow_web`](../../game/scene_flow_web/) | JS や Studio から遷移定義と関連ドキュメントの JSON を検査する。 | [API](../../game/scene_flow_web/exports.d.ts) |

## カットシーン

**台詞とカメラで人物を紹介する例**　[character_starter の台本](../../examples/demos-3d/character_starter/lesson.mbt)。近くの人物に話しかけると、肩越しの構図から相手の登場へ移り、終わるとゲームのカメラに戻る。飛ばしても同じ状態で終わることを[テスト](../../examples/demos-3d/character_starter/lesson_wbtest.mbt)で確かめている。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_core/cutscene`](../../core/cutscene/) | 実験API。台詞、カメラの切り替え、人物の動きを手順として並べ、ゲームの途中で再生する。操作の限定とスキップを扱う。 | [解説](../design/cutscenes.md) · [character_starter](../../examples/demos-3d/character_starter/) |
| [`mizchi/kagura_core/soundfile`](../../core/soundfile/) | 実験API。WAV、Ogg、MP3 の長さを、復号せずに読む。台詞を声の長さだけ出しておくのに使う。 | [解説](../design/stand-ins.md) |

## 地形と物理

**見下ろし型の 3D ゲーム**　移動が平面なら [平面の衝突と経路探索](../../examples/games/hacknslash_3d/game/moon.pkg) と [立体の描画](../../examples/games/hacknslash_3d/app/moon.pkg) を組み合わせられる。段差に着地して物体を押すなら [arena3d](../../examples/games/arena3d/) の `physics3d` と `character3d` を見る。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_core/terrain3d`](../../core/terrain3d/) | 実験API。シードから地形をプロシージャル生成し、高さや植生の配置候補を得る。グリッドもメッシュ化できる。 | [解説](../../core/terrain3d/README.md) · [terrain_demo](../../examples/demos-3d/terrain_demo/) |
| [`mizchi/kagura_core/grid2d`](../../core/grid2d/) | マスの盤で、隣のマス、2マスの間の直線、行ける範囲と費用、最短の道を求める。マスに何があるかはゲーム側が関数で渡す。1点間の A* だけなら `pathfind`。 | [tactics](../../examples/games/tactics/sim/) · [テスト](../../core/grid2d/grid_test.mbt) |
| [`mizchi/pathfind`](../../core/pathfind/) | 実験API。通行可能なタイルを指定し、グリッド上の経路を A* で探す。 | [terrain_demo](../../examples/demos-3d/terrain_demo/) |
| [`mizchi/geom/vector`](../../core/geom/vector/) | 2D の位置・速度を `Vec2` で計算する。矩形の重なりやパスの塗りにも使う。 | [physics2d_demo](../../examples/demos-2d/physics2d_demo/) |
| [`mizchi/geom/math3d`](../../core/geom/math3d/) | 3D の方向、行列、クォータニオンを計算する。 | [解説](../../core/geom/math3d/README.md) · [physics3d_demo](../../examples/demos-3d/physics3d_demo/) |
| [`mizchi/kagura_core/physics2d`](../../core/physics2d/) | 2D 剛体を動かす。見下ろし視点の壁判定や高速移動の衝突判定にも使える。 | [physics2d_demo](../../examples/demos-2d/physics2d_demo/) |
| [`mizchi/kagura_core/collision3d`](../../core/collision3d/) | レイで物体を選ぶ。球や軸に沿った箱の重なりを調べ、空間ハッシュで候補を絞る。 | [collision3d_demo](../../examples/demos-3d/collision3d_demo/) |
| [`mizchi/kagura_core/collision3d/convex`](../../core/collision3d/convex/) | 回転した凸形状やその集合の距離と交差を求める。 | [テスト](../../core/collision3d/convex/distance_wbtest.mbt) |
| [`mizchi/kagura_core/physics3d`](../../core/physics3d/) | 質量や反発を考慮して剛体同士の接触や関節の拘束を解く。 | [physics3d_demo](../../examples/demos-3d/physics3d_demo/) |
| [`mizchi/kagura_game/character3d`](../../game/character3d/) | 接地を調べ、衝突の勢いを残しながらキャラクターを目標速度へ加速させる。 | [解説](../../game/character3d/README.md) · [arena3d](../../examples/games/arena3d/) |
| [`mizchi/kagura_game/avatar3d`](../../game/avatar3d/) | 画像から作った骨付きモデルを、移動速度に合わせて歩行・走り・ジャンプに切り替えて動かす。モデルができる前は、役ごとにブロックや素体を置き、あとで差し替える。門や宝箱のような骨の無いモデルも使える。 | [解説](../../game/avatar3d/README.md) · [作り方](../tools/character-pipeline.md) · [動画から動きを作る](../tools/motion-capture.md) · [character_starter](../../examples/demos-3d/character_starter/) · [arena3d](../../examples/games/arena3d/) |
| [`mizchi/kagura_game/projectile3d`](../../game/projectile3d/) | 予告付きビームの軌道と発射時刻を表示・判定で共有する。ダメージと命中履歴はゲーム側で持つ。 | [解説](../../game/projectile3d/README.md) · [emberwing](../../examples/games/emberwing/sim/) |

## 2D 描画と画像

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/renderer2d`](../../engine/renderer2d/) | 線、矩形、画像をまとめて描く。頂点やバッチを直接制御したいときの入口。 | [draw2d_ui_demo](../../examples/demos-2d/draw2d_ui_demo/) |
| [`mizchi/geom/camera2d`](../../core/geom/camera2d/) | キャラクターを追従し、ワールド上の位置を画面座標に変換する。 | [survivor](../../examples/games/survivor/) |
| [`mizchi/atlas`](../../engine/atlas/) | 画像を登録し、アトラス上の領域や元画像との対応を管理する。 | [fetch_image](../../examples/demos-2d/fetch_image/) |
| [`mizchi/kagura_core/packing2d`](../../core/packing2d/) | 画像を持たずに、複数の矩形が収まる配置だけを MaxRects で計算する。 | [テスト](../../core/packing2d/maxrects_wbtest.mbt) |
| [`mizchi/kagura_engine/sprite_packer`](../../engine/sprite_packer/) | 実験API。複数の画像をスプライトシートに詰め、参照用の領域表も作る。 | [sprite_anim](../../examples/demos-2d/sprite_anim/) |
| [`mizchi/kagura_engine/sprite2d`](../../engine/sprite2d/) | アトラスの一部を指定し、スプライトの描画コマンドを作る。 | [fetch_image](../../examples/demos-2d/fetch_image/) |
| [`mizchi/kagura_engine/animation2d`](../../engine/animation2d/) | シートを分割し、歩き・待機などのコマアニメーションを切り替える。 | [sprite_anim](../../examples/demos-2d/sprite_anim/) |
| [`mizchi/kagura_engine/tilemap2d`](../../engine/tilemap2d/) | 広いタイルマップをチャンクに分け、可視範囲や変更箇所を絞って描く。 | [runtime_smoke](../../examples/smoke/runtime_smoke/) |
| [`mizchi/kagura_engine/fx2d`](../../engine/fx2d/) | ヒット時の火花やカードの発光などの 2D エフェクトを位置と経過時間から描く。 | [belt_action](../../examples/games/belt_action/) |

## UI と文字

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_ui`](../../engine/ui/) | メニューやモーダルのレイアウト、フォーカス、ドラッグ、入力判定をまとめる。 | [解説](../../engine/ui/README.md) · [ui_demo](../../examples/demos-2d/ui_demo/) |
| [`mizchi/kagura_ui/skin`](../../engine/ui/skin/) | パネルやボタンの角の形、重ねた線、鋲、影を三角形にする。画面ごとに縁を変えたいときに使う。 | [解説](../../engine/ui/README.md) · [playkit](../../playkit/) |
| [`mizchi/kagura_engine/hud`](../../engine/hud/) | 実験API。HP バーやアイコンなど、ゲーム画面に重ねる情報を描く。 | [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |
| [`mizchi/widget2d`](../../engine/widget2d/) | 独自 UI の角丸矩形、枠線、文字の寸法、クリッピングを細かく制御する。 | [draw2d_ui_demo](../../examples/demos-2d/draw2d_ui_demo/) |
| [`mizchi/text`](../../engine/text/) | フォントを読み、グリフをキャッシュしてテキスト描画をまとめる。 | [runtime_smoke](../../examples/smoke/runtime_smoke/) |

## 3D モデルとモーション

手持ちの GLB なら `gltf`、寸法や色を変えて生成するなら `procedural3d` から始める。制作ツールでの編集と書き出しは [Studio と素材制作](#studio-と素材制作) を参照。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/mesh3d`](../../core/mesh3d/) | 頂点の形式とインデックスを指定してメッシュを作り、境界を求める。 | [pbr_demo](../../examples/demos-3d/pbr_demo/) |
| [`mizchi/kagura_core/procedural3d`](../../core/procedural3d/) | 体の比率や部位を指定してローポリ形状や二足・四足の骨格を生成する。 | [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |
| [`mizchi/kagura_engine/gltf`](../../engine/gltf/) | 実験API。GLB を読み、メッシュ、シーングラフ、スキニング用のデータを得る。 | [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |
| [`mizchi/kagura_core/meshopt`](../../core/meshopt/) | meshoptimizer で圧縮済みの頂点やインデックスを復号する。 | [テスト](../../core/meshopt/decoder_test.mbt) |
| [`mizchi/anim3d/transform3d`](../../core/anim3d/transform3d/) | 位置、回転、拡縮をまとめ、向きや変換行列を求める。 | [skeletal_anim](../../examples/demos-3d/skeletal_anim/) |
| [`mizchi/anim3d/playback`](../../core/anim3d/playback/) | モーションの再生時刻、速度、停止、ループだけを管理する。 | [テスト](../../core/anim3d/playback/timeline_wbtest.mbt) |
| [`mizchi/anim3d/spring`](../../core/anim3d/spring/) | 固定時間刻みで目標値に慣性をつけて追従させる。構えを途中で解除しても速度を引き継ぐ。 | [vesper](../../examples/games/vesper/) · [テスト](../../core/anim3d/spring/spring_test.mbt) |
| [`mizchi/anim3d/animation3d`](../../core/anim3d/animation3d/) | キーフレームから姿勢を取り出し、走りと待機などのクリップを混ぜる。 | [skeletal_anim](../../examples/demos-3d/skeletal_anim/) |
| [`mizchi/anim3d/retarget3d`](../../core/anim3d/retarget3d/) | ある骨格用のモーションを、骨の名前が同じ別の体格の骨格に合わせて作り直す。 | [テスト](../../core/anim3d/retarget3d/retarget_wbtest.mbt) |
| [`mizchi/anim3d/skeleton3d`](../../core/anim3d/skeleton3d/) | ボーン階層とウェイトでメッシュを変形し、スキニング用のデータを作る。 | [skeletal_anim](../../examples/demos-3d/skeletal_anim/) |
| [`mizchi/anim3d/ik3d`](../../core/anim3d/ik3d/) | 実験API。足先や手先を目標位置に合わせる。二関節 IK と FABRIK を選べる。 | [ik_demo](../../examples/demos-3d/ik_demo/) |

## 3D 描画と演出

**同じものを大量に描く例**　形が同じ木なら [インスタンス描画](../../engine/draw3d/README.md) で行列と色をまとめる。共通の動きをする群れなら [姿勢を事前計算](../../engine/scene3d/README.md) し、同じ姿勢の個体で共有する。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/geom/camera3d`](../../core/geom/camera3d/) | 一人称、周回、追従カメラの視点と投影を求める。壁でカメラを手前に寄せる計算もある。 | [解説](../../core/geom/camera3d/README.md) · [terrain_demo](../../examples/demos-3d/terrain_demo/) |
| [`mizchi/kagura_engine/scene3d`](../../engine/scene3d/) | 3D の表示ツリー、メッシュの共有、カリング、姿勢キャッシュを扱う。 | [解説](../../engine/scene3d/README.md) · [skeletal_anim](../../examples/demos-3d/skeletal_anim/) |
| [`mizchi/kagura_engine/renderer3d`](../../engine/renderer3d/) | シーン全体から描画コマンドを作り、指定の描画先やパイプラインへ渡す。 | [pbr_demo](../../examples/demos-3d/pbr_demo/) |
| [`mizchi/kagura_engine/draw3d`](../../engine/draw3d/) | メッシュ単位で PBR、スキニング、インスタンス描画のコマンドを組む。 | [解説](../../engine/draw3d/README.md) · [pbr_demo](../../examples/demos-3d/pbr_demo/) |
| [`mizchi/kagura_engine/light3d`](../../engine/light3d/) | 環境光、平行光、点光源、スポットライトを組み合わせる。 | [pbr_demo](../../examples/demos-3d/pbr_demo/) |
| [`mizchi/kagura_engine/shadow3d`](../../engine/shadow3d/) | 光源から見た深度を計算し、影を落とすための描画パスを組む。 | [shadow3d_demo](../../examples/demos-3d/shadow3d_demo/) |
| [`mizchi/kagura_engine/render_pipeline3d`](../../engine/render_pipeline3d/) | 描画先をまとめて用意し、ブルーム、SSAO、FXAA などを合成する。 | [postfx_demo](../../examples/demos-3d/postfx_demo/) |
| [`mizchi/kagura_engine/postfx`](../../engine/postfx/) | 実験API。霧やブルームなどの個別のシェーダーやコマンドを自分の描画手順に挟む。 | [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |
| [`mizchi/kagura_engine/fx3d`](../../engine/fx3d/) | 2 本の軌跡から帯状の残光を作り、発光・光の筋・火花と一緒に加算描画する。時刻や軌道は呼び出し側で決める。 | [解説](../../engine/fx3d/README.md) · [vesper](../../examples/games/vesper/) · [hacknslash_3d](../../examples/games/hacknslash_3d/app/) |
| [`mizchi/kagura_core/particle3d`](../../core/particle3d/) | 火花や煙のパーティクルを発生させ、速度と寿命を描画なしで更新する。 | [テスト](../../core/particle3d/emitter_wbtest.mbt) |
| [`mizchi/kagura_engine/particle3d`](../../engine/particle3d/) | パーティクルをカメラに向けた板ポリゴンに変え、複数のエミッターを描画する。 | [particle_demo](../../examples/demos-3d/particle_demo/) |
| [`mizchi/kagura_audio`](../../engine/audio/) | 効果音や BGM の読み込み、ミキシング、出力を扱う。`SoundBank` でイベントに音を割り当てる。 | [arena3d](../../examples/games/arena3d/) |
| [`mizchi/kagura_engine/audio3d`](../../engine/audio3d/) | 音源と聞き手の位置から距離による音量変化と左右の定位を求める。 | [arena3d](../../examples/games/arena3d/) · [テスト](../../engine/audio3d/contracts_wbtest.mbt) |
| [`mizchi/kagura_engine/devtools`](../../engine/devtools/) | 描画を続けたまま更新を止め、1 回ずつ進める。`@engine.run` が登録するため、ゲームから呼ぶ必要はない。 | [解説](../editor/runtime-inspection.md) · [テスト](../../engine/devtools/control_wbtest.mbt) |
| [`mizchi/kagura_engine/devtools3d`](../../engine/devtools3d/) | 描画に使うカメラを `view_camera` に通すと、Studio からプレイヤーのカメラとは別の視点で確認できる。 | [解説](../editor/runtime-inspection.md) · [arena3d](../../examples/games/arena3d/) |

## ゲームバランスと体験の計測

**調整の順番**　経済の循環を試すなら `machinations`。既存ゲームなら基準プレイを記録し、候補の設定で同じ場面を再実行する。勝率が同じでも、次の判断までの待ち時間や立て直せる場面は変わる。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_core/random`](../../core/random/) | 種から同じ列を返す乱数。範囲、確率、重み付きの抽選、並べ替え。js と native で同じ値になるので、種と操作の記録から遊びを再現できる。 | [roguelike](../../examples/games/roguelike/sim/) · [API](../../core/random/pkg.generated.mbti) |
| [`mizchi/machinations`](../../game/machinations/) | 資源の供給・消費・変換を図にして、ゲーム画面を作る前にシミュレーションする。 | [machinations_demo](../../examples/demos-2d/machinations_demo/) |
| [`mizchi/kagura_balance/src`](../../game/balance/src/) | 調整範囲を決めて CMA-ES でパラメーターを探索する。開発用。 | [解説](../../game/balance/README.md) |
| [`mizchi/kagura_balance/host`](../../game/balance/host/) | JS から `ask` で候補を受け取り、自動プレイの評価値を `tell` で返す。開発用。 | [API](../../game/balance/host/pkg.generated.mbti) |

## 計測とデバッグ

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_core/hierarchy`](../../core/hierarchy/) | Inspector 用のノード階層と、表示からゲーム状態を引くための識別子を定義する。 | [flappy_bird](../../examples/games/flappy_bird/) |
| [`mizchi/kagura_engine/inspection`](../../engine/inspection/) | 実行中の値を Inspector に公開し、一時停止中に編集できる項目と検査方法を登録する。 | [解説](../../engine/inspection/README.md) · [flappy_bird](../../examples/games/flappy_bird/) |
| [`mizchi/kagura_engine/capture`](../../engine/capture/) | キャプチャ設定を読み、フレームの画素を PNG や比較用の二値画像に変換する。 | [native_vrt](../../examples/smoke/native_vrt/) |
| [`mizchi/kagura_engine/raster`](../../engine/raster/) | GPU なしで対応する描画命令を CPU 上で実行し、テスト用の画素を読む。 | [テスト](../../engine/raster/raster_wbtest.mbt) |
| [`mizchi/kagura_core/statistics`](../../core/statistics/) | フレーム間隔を集計し、平均だけでは見えにくい遅いフレームをパーセンタイルで調べる。 | [API](../../core/statistics/pkg.generated.mbti) |
| [`mizchi/kagura/cmd/diagnostics`](../../cmd/diagnostics/) | CLI のプロファイルからフレーム統計と Chrome の計測結果を集計する。 | [テスト](../../cmd/diagnostics/performance_wbtest.mbt) |
| [`mizchi/kagura/cmd/inspect3d`](../../cmd/inspect3d/) | CLI で 3D シーンのスナップショットを解析し、検査結果をまとめる。 | [テスト](../../cmd/inspect3d/inspect3d_wbtest.mbt) |
| [`mizchi/kagura_core/playtest`](../../core/playtest/) | `kagura play` の操作スクリプトを解釈し、次の 1 tick の入力を返す。画面・状態の変化も比べる。CLI・MCP・playkit が同じものを使う。 | [書き方](../../cmd/kagura/README.md) · [テスト](../../core/playtest/playtest_wbtest.mbt) |
| [`mizchi/kagura/cmd/playtest`](../../cmd/playtest/) | 操作スクリプトを CLI のホストから使う窓口。同じ操作を MCP のツールとして AI エージェントへ公開する。 | [解説](../../cmd/kagura/README.md) · [テスト](../../cmd/playtest/mcp_wbtest.mbt) |
| [`mizchi/kagura/cmd/kagura`](../../cmd/kagura/) | CLI 実行用。ゲームの雛形生成、開発サーバー、撮影、性能計測を起動する。 | [解説](../../cmd/kagura/README.md) |
| [`mizchi/kagura/cmd/kagura/commands`](../../cmd/kagura/commands/) | CLI の引数を解釈し、ゲームの雛形に含めるファイルを作る。 | [テスト](../../cmd/kagura/commands/arguments_wbtest.mbt) |

## Studio と素材制作

[制作ツールの選び方](../../editor/README.md) と [Studio の起動手順](../../editor/studio/README.md)。この節は開発用ツール群。ゲームには書き出したデータを渡せる。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_studio/app`](../../editor/studio/app/) | Studio の画面や編集操作をブラウザに組み込む。 | [API](../../editor/studio/app/pkg.generated.mbti) |
| [`mizchi/kagura_studio/core`](../../editor/studio/core/) | エディタのドキュメントを検証し、編集操作を適用する。 | [テスト](../../editor/studio/core/editor_wbtest.mbt) |
| [`mizchi/kagura_studio/headless`](../../editor/studio/headless/) | 画面なしで編集要求を送り、スナップショットで結果を確かめる。 | [API](../../editor/studio/headless/pkg.generated.mbti) |
| [`mizchi/kagura_studio/plugin_demo`](../../editor/studio/plugin_demo/) | Studio 拡張のマニフェストと呼び出し方を調べる作例。 | [実装](../../editor/studio/plugin_demo/main.mbt) |
| [`mizchi/kagura_studio/modeling/core`](../../editor/studio/modeling/core/) | モデルの形状や表情の定義を検証し、指定した表情を評価する。 | [テスト](../../editor/studio/modeling/core/modeling_wbtest.mbt) |
| [`mizchi/kagura_studio/modeling/bridge`](../../editor/studio/modeling/bridge/) | JS のモデリング画面からモデルの編集・評価・取得を呼び出す。 | [API](../../editor/studio/modeling/bridge/pkg.generated.mbti) |
| [`mizchi/kagura_modeling3d`](../../editor/modeling3d/) | コードでモデルを設計し、選択、変形、履歴、書き出しを扱う。 | [解説](../../editor/modeling3d/README.md) · [chair_authoring](../../editor/modeling3d/examples/chair_authoring/) |
| [`mizchi/kagura_modeling3d/native`](../../editor/modeling3d/native/) | ネイティブ環境で制作中のモデルを撮影する。 | [chair_authoring](../../editor/modeling3d/examples/chair_authoring/) |
| [`mizchi/studio_model_viewer`](../../editor/model-viewer/) | Studio の Models ペーンで読み込んだモデルを表示する JS 向け実行用パッケージ。 | [テスト](../../editor/model-viewer/model_wbtest.mbt) |
| [`mizchi/kagura_effect_studio`](../../editor/effect-studio/) | 3D エフェクトの粒子の発生をタイムライン上で編集し、プレビューする。 | [解説](../../editor/effect-studio/README.md) · [effect_studio](../../editor/effect-studio/examples/effect_studio/) |
| [`mizchi/kagura/editor/asset-pipeline/builder`](../../editor/asset-pipeline/builder/) | FX Builder の編集データを検証し、描画や再生用レシピの生成に使う。 | [解説](../../editor/asset-pipeline/README.md) · [API](../../editor/asset-pipeline/builder/pkg.generated.mbti) |
| [`mizchi/kagura/editor/asset-pipeline/builder/cli`](../../editor/asset-pipeline/builder/cli/) | 標準入力から FX Builder の編集データを読み、再生用レシピを JSON で出力する。 | [実装](../../editor/asset-pipeline/builder/cli/main.mbt) |

## 実行基盤とホストの接続

ゲーム起動時は Web の `web_runtime_hooks` またはデスクトップの `native_runtime_hooks` から選ぶ。以下の共通契約はホストを差し替えるときに使う。内部ループを変更する前に [依存の向き](../architecture/module_boundaries.md) を確認する。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/web_runtime_hooks`](../../platform_web/runtime_hooks/) | ブラウザの Canvas、ポインター入力、描画、音声をゲームに接続する。 | [解説](../../platform_web/runtime_hooks/README.md) · [scene_demo](../../examples/demos-2d/scene_demo/) |
| [`mizchi/native_runtime_hooks`](../../platform_native/) | ネイティブのウィンドウ、描画、音声、フォントを起動時に接続する。 | [解説](../../platform_native/README.md) · [runtime_smoke_native](../../examples/smoke/runtime_smoke_native/) |
| [`mizchi/kagura_platform`](../../platform/) | 独自ホストを作る。ウィンドウや画面の共通契約は `PlatformDriver` が持つ。 | [解説](../../platform/README.md) · [runtime_smoke](../../examples/smoke/runtime_smoke/) |
| [`mizchi/kagura_platform/services`](../../platform/services/) | 時計、フレーム予約、ファイルの読み書き、ゲームの保存などのホスト機能を注入する。 | [テスト](../../platform/services/services_wbtest.mbt) |
| [`mizchi/kagura_platform/regions`](../../platform/regions/) | 独自のGPU描画を作る。描画コマンドの `dst_regions` を切り抜き範囲に変える。 | [テスト](../../platform/regions/regions_wbtest.mbt) |
| [`mizchi/kagura_platform/fetch`](../../platform/fetch/) | 通信やファイルからのバイト列の取得、進捗、キャンセルを共通の型で扱う。 | [API](../../platform/fetch/pkg.generated.mbti) |
| [`mizchi/kagura_engine`](../../engine/) | 内部実装。描画コマンドの実行、ヘッドレス描画、プロファイル表示を調べる。 | [解説](../../engine/README.md) · [draw2d_ui_demo](../../examples/demos-2d/draw2d_ui_demo/) |
| [`mizchi/kagura_engine/runtime`](../../engine/runtime/) | 内部実装。フレーム駆動、時計、更新間の入力変化の受け渡しを調べる。 | [runtime_smoke](../../examples/smoke/runtime_smoke/) |

## Web とネイティブの実装

ブラウザ側の変更は [MoonBit と JS の役割分担](../../platform_web/README.md) を参照。編集したソースは `just web-runtime-build` で [配布先](../../assets/web/) に同期する。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_platform_web`](../../platform_web/) | 共通契約に従って `WebCanvasHooks` を登録し、Canvas 用のドライバーを作る。 | [解説](../../platform_web/README.md) |
| [`mizchi/kagura_platform_web/web_core`](../../platform_web/web_core/) | MoonBit から JS ランタイムへ公開する ESM の関数と型を確認する。 | [API](../../platform_web/web_core/exports.d.ts) |
| [`mizchi/kagura_platform_web/input`](../../platform_web/input/) | タッチ操作やゲームパッドの生の入力を正規化する。ゲーム内の行動への対応は呼び出し側で決める。 | [テスト](../../platform_web/input/contracts_wbtest.mbt) |
| [`mizchi/kagura_platform_web/playback`](../../platform_web/playback/) | JS のモーションアセットと MoonBit の再生タイムラインをつなぐ。 | [API](../../platform_web/playback/pkg.generated.mbti) |
| [`mizchi/kagura_platform_web/render`](../../platform_web/render/) | WebGPU のシェーダーやジオメトリの再利用、深度の要否を判定する。 | [テスト](../../platform_web/render/contracts_wbtest.mbt) |
| [`mizchi/kagura_platform_web/diagnostics`](../../platform_web/diagnostics/) | ブラウザでフレーム時間の計測を開始し、結果を JS へ渡す。 | [API](../../platform_web/diagnostics/pkg.generated.mbti) |
| [`mizchi/kagura_platform_web/ui_sync`](../../platform_web/ui_sync/) | HUD などで依存値の変化を検出し、オブジェクトの差分を適用する。 | [API](../../platform_web/ui_sync/pkg.generated.mbti) |
| [`mizchi/kagura_platform_web/interop`](../../platform_web/interop/) | JS 配列やオブジェクトのフィールドを読み書きする小さな変換処理を共有する。 | [API](../../platform_web/interop/pkg.generated.mbti) |
| [`mizchi/kagura_platform_web/services`](../../platform_web/services/) | ブラウザの時計やフレーム予約を共通のサービスに登録する。 | [API](../../platform_web/services/pkg.generated.mbti) |
| [`mizchi/kagura_platform_web/fetch`](../../platform_web/fetch/) | ブラウザの通信でアセットのバイト列を取得する。 | [テスト](../../platform_web/fetch/bytes_wbtest.mbt) |
| [`mizchi/native_runtime_hooks/services`](../../platform_native/services/) | GPU 初期化前からネイティブの時計とファイル入出力を使う。ゲームの保存ファイルもここにある。 | [実装](../../platform_native/services/clock.mbt) |
| [`mizchi/native_runtime_hooks/capture`](../../platform_native/capture/) | キャプチャ済みのフレームをネイティブ環境のファイルに保存する。 | [実装](../../platform_native/capture/io.mbt) |
| [`mizchi/native_runtime_hooks/gfx_wgpu_native`](../../platform_native/gfx_wgpu_native/) | 内部実装。wgpu-native の描画、GPU 資源、読み戻しを調べる。 | [headless_screenshot](../../examples/smoke/headless_screenshot/) |

## 実験とベンチマーク

この節は配布対象外。比較や回帰テストを再現するために使う。

| パッケージ | 使いどころ | 作例・資料 |
| --- | --- | --- |
| [`mizchi/kagura_experiments/webgpu`](../../experiments/webgpu/) | 旧 WebGPU 実装との比較用。現行のブラウザ描画は [JS ホスト](../../platform_web/host/kagura-gfx.js) にある。 | [解説](../../experiments/README.md) |
| [`mizchi/kagura_experiments/odin/moonbit`](../../experiments/odin/moonbit/) | Odin へ移植した `physics2d` と `physics3d` を、MoonBit 版と計算結果と速度で比べる。 | [解説](../../experiments/odin/README.md) |
| [`mizchi/kagura_experiments/lyren/moonbit`](../../experiments/lyren/moonbit/) | Lyren 版の乱数、経路探索、2D 物理などの計算結果を MoonBit 版と照合する。 | [解説](../../experiments/lyren/README.md) |
| [`mizchi/kagura_experiments/lyren/bench`](../../experiments/lyren/bench/) | MoonBit、Lyren、Blood の Wasm で乱数、経路探索、2D 物理の結果と実行時間を比較する。 | [解説](../../experiments/lyren/README.md) |
| [`mizchi/kagura_benchmarks/landscape`](../../benchmarks/landscape/) | 地形、カメラ、姿勢の焼き込み、描画コマンド作成の CPU コストを個別に測る。 | [解説](../../benchmarks/landscape/README.md) |
| [`mizchi/kagura_benchmarks/spatial3d/convex_check`](../../benchmarks/spatial3d/convex_check/) | 凸形状の距離計算を spatial3d の既知の正解と突き合わせる。 | [テスト](../../benchmarks/spatial3d/convex_check/check_wbtest.mbt) |

## 制作と検証の補助ツール

この表の左列はリポジトリ内のパス。各ツールは JS やコマンドから利用する。

| パス | 使いどころ | 手順・契約 |
| --- | --- | --- |
| [`game/master-data`](../../game/master-data/) | 敵の能力や遭遇表を Studio で編集し、次のプレイに反映する。実行中の値を見るなら `inspection`。 | [編集手順](../../game/master-data/README.md) |
| [`game/experience`](../../game/experience/) | 判断、結果、次の判断までを記録し、プレイ方針による体験の違いを比較する。 | [計測手順](../../game/experience/README.md) |
| [`scripts/balance`](../../scripts/balance/) | 自動プレイで候補を比べる。`just balance-tune dungeon_rpg --dry-run` で設定を確認する。 | [実験手順](../../game/balance/README.md) |
| [`scripts/agents`](../../scripts/agents/) | ゲームの観測結果と合法手をエージェントに渡し、選択を検証する。 | [型定義](../../scripts/agents/contracts.ts) |
| [`scripts/motion`](../../scripts/motion/) | FBX のモーションをゲームの骨格に合わせ、クリップや着地の時刻を出力する。 | [変換手順](../motion-pipeline.md) |
| [`editor/asset-pipeline`](../../editor/asset-pipeline/) | タイミングを合わせて効果音と 2D 演出を合成する。 | [サンプル](../../editor/asset-pipeline/sample/) |
| [`platform_web/host`](../../platform_web/host/) | DOM、WebGPU、音声、Worker を手書きの JS でつなぐ。 | [配布物の選び方](../../assets/web/README.md) |
| [`scripts/ui-matrix.ts`](../../scripts/ui-matrix.ts) | 画面サイズなどの条件を変えて UI を撮影し、表示の崩れを検査する。 | [検証手順](../tools/ui-verification-runbook.md) |
| [`scripts/profile-web.ts`](../../scripts/profile-web.ts) | `just profile-web` からブラウザで動くゲームのフレーム時間や CPU 負荷を測る。 | [CLI](../../cmd/kagura/README.md) |

## 更新方法

このファイルが検索用のデータも兼ねる。パッケージを追加・移動したら、該当する用途の表に 1 行書き、`just modules-test` で掲載漏れ、重複、リンク、作例の import を確かめる。作例は直接 import しているディレクトリにリンクする。作例がなければ README、テスト、型定義などを選ぶ。

対象は Kagura 本体、CLI、エディタ、実験、ベンチマークの MoonBit パッケージ。作例本体、資料中のサンプル、外部依存は対象外。補助ツールは複数のゲームで再利用できるものを抜粋した。
