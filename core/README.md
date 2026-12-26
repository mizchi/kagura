# mizchi/kagura_core

ホストや描画から独立した計算・データの層です。入力スナップショット、固定 timestep、
階層、地形・メッシュ生成を持ちます。値・状態・seed を受け取り、結果を返すか
呼び出し元の状態を更新します。GPU リソースやブラウザ／OS FFI は持ちません。

`geom`、`mesh3d`、`anim3d`（骨格・IK）、`pathfind` は独立 module です。
`physics2d`、`physics3d`、`collision3d`、`terrain3d`、`procedural3d` はこの module の package です。
`packing2d` は矩形配置、`particle3d` は粒子の生成・運動・寿命、`statistics` は数値集計を担当します。
`random` は種から同じ列を返す乱数、`grid2d` は四角いマスの盤（番号と座標の変換、隣のマス、直線、移動費用の広がりと最短の道）です。
`cutscene` はカットシーンの台本と進行で、許す操作と映すカメラを答えます（[使い方](../docs/design/cutscenes.md)）。
`soundfile` は WAV・Ogg・MP3 の長さを、復号せずに読みます。台詞の声の長さに使います。
`meshopt` は meshoptimizer の頂点・index コーデックとフィルタの復号で、`engine/gltf` が `EXT_meshopt_compression` の読み込みに使います。
再生時間の `Timeline` は独立 module 内の `anim3d/playback` にあり、2D・3D・Web ビューアで共有します。

描画 callback と実行オプションは `mizchi/kagura_engine/application` を使用します。
共通入力型は `mizchi/kagura_core`、押下差分と押下時間、入力を選んで通す `InputGate` は `core/inputstate`。
WASD の移動・決定などの割り当てと InputHelper は `game/inpututil` が所有します。

[層の責務と依存方向](../docs/architecture/module_boundaries.md)
