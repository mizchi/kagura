# Kagura のコアを Lyren で動かす

[Lyren](https://github.com/ubugeeei-prod/lyren) で Kagura の計算部分を実装し、
外部 import のない `kagura.wasm` を生成する。比較のたびにテスト入力を生成し、
このリポジトリの MoonBit 版から期待値を得る。
公開モジュールやゲーム本体からは使わない。

## ブラウザで動かす

Node.js 24 以上、pnpm、just と Lyren を使う。名前付きホスト関数で
[`f64` を扱える Lyren](https://github.com/ubugeeei-prod/lyren/commit/87ab266633) が必要。
macOS arm64 で `0e54c12d3e` をソースからビルドして確認した。

```sh
# Kagura のルートから実行。Lyren のチェックアウト先に合わせて変更する。
export LYREN_ROOT="$HOME/ghq/github.com/ubugeeei-prod/lyren"
(cd "$LYREN_ROOT" && ./x boot)
pnpm install --frozen-lockfile
just lyren-dev
```

WebGPU が有効なブラウザで [http://127.0.0.1:4182/](http://127.0.0.1:4182/) を開く。
初期状態は無重力。盤面をクリックまたはタップすると、その地点からボールが弾ける。
下向き・上向きに重力を切り替えられる。Space で一時停止と再開、R でリセット。
ポートを変える場合は `just lyren-dev 4183` のように指定する。

## ビルドと検証

比較にはこのリポジトリの MoonBit 開発環境も必要。

```sh
just lyren-wasm   # output/lyren/kagura.wasm を生成
just lyren-poll   # コアと非同期のフレームループをビルドして実行
just lyren-test   # lyren-poll、MoonBit JS との比較、描画データのテスト
just lyren-web    # output/lyren/web/ に静的サイトを生成
pnpm exec playwright install chromium  # 初回のみ
just lyren-e2e    # 生成したサイトを Chromium で操作して描画結果を確認
```

ghq で両リポジトリを管理していれば `LYREN_ROOT` は省略できる。
`LYR` に実行ファイルを指定すると最優先で使う。`LYREN_ROOT` が未指定のときは、
プロジェクト用にコピーした `output/lyren/toolchain/lyr`、ghq の Lyren の `.work/boot-path`、
`PATH` 上の `lyr` の順に探す。プロジェクト用には `workspace-tools` ディレクトリごとコピーする。
上流の変更を試すには、更新後に `./x boot` して `LYREN_ROOT` を明示すればよい。

## WebGPU アダプタ

[`draw.lyr`](src/draw.lyr) が物理ワールドから描画データを作り、
[`webgpu.ts`](web/webgpu.ts) が Kagura 共通の `assets/web/kagura-gfx.js` に渡す。
描画ごとに 1 個の四角形を最大 256 インスタンスずつ描く。
シェーダーの既定色は単色で、デモは [`glass.wgsl`](web/glass.wgsl) で質感を指定する。

```ts
// web/ から利用。幅 18、高さ 10 のワールドを左下原点で表示する。
import { createWebGPU } from './webgpu.ts';

const renderer = await createWebGPU('#game', 18, 10);
world.setPaint(1, 0xff6248);
// runWorld の nextFrame で描画する。alpha は直前と現在の tick 間の補間係数。
renderer.draw(world.drawList(alpha));
// 終了時に renderer.dispose() を呼ぶ。
```

`world.drawList(alpha)` は物体の順に `[x, y, hx, hy, angle, radius, rgb, style]` を並べた
`Float64Array`。矩形は半径 0、色は `0xRRGGBB`、スタイルは 0〜255。
次の `drawList` や `setPaint` で上書きする。GPU への転送時にまとめて `f32` に変換する。
`renderer.point(clientX, clientY)` で CSS 上の座標をワールド座標に戻せる。
入力と描画ループの実例は [`main.ts`](web/main.ts) にある。

## Lyren から JS のフレームを待つ

`just lyren-poll` は [`poll.lyr`](poll.lyr) から `lyr build --wasm-poll --js` で
`output/lyren/frames.wasm`、`frames.js`、`frames.d.ts` を生成する。
`frames.wasm` が 60 Hz の固定時間ステップを進め、[`runWorld`](poll.mjs) が更新回数に応じて
`kagura.wasm` の物理ワールドを進める。次の例はリポジトリのルートを配信し、
ブラウザの `<script type="module">` 内で実行する。

```js
import { runWorld } from '/experiments/lyren/poll.mjs';
import { createKagura } from '/experiments/lyren/wasm.mjs';

const bytes = await (await fetch('/output/lyren/kagura.wasm')).arrayBuffer();
const { wasm, world2d } = createKagura(bytes);
const world = world2d([
  wasm.static_box(0, -0.5, 8, 0.5),
  wasm.dynamic_box(0, 2, 0, 0, 0.5, 0.5, 1, 0.3, 0),
]);

let last;
const ticks = await runWorld(world, {
  beforeStep(tick) {
    if (tick === 30) world.applyImpulse(1, 0, 4);
  },
  async nextFrame({ tick, updates, alpha }) {
    if (tick >= 120) return null;
    const now = await new Promise(requestAnimationFrame);
    const ms = now - (last ?? now);
    last = now;
    return ms;
  },
});
console.log(ticks, world.read(1));
```

- `beforeStep(tick)` は各更新の直前に同期的に呼ばれる。最初の更新は 0。入力や力をここで適用する。
- `nextFrame({ tick, updates, alpha, signal })` は初期状態と各フレームの更新後に呼ばれる。
  `tick` は更新の累計、`updates` は直前の更新数（0〜5）、`alpha` は描画用の補間係数。
  次のフレームまでの経過時間をミリ秒で返す。Promise も使える。`null` で終了する。
- `runWorld` は最終 tick を返す。`signal` に AbortSignal を指定すると待機中でも中断できる。
  Node.js では `wasm` に `readFileSync('output/lyren/frames.wasm')` を渡す。

`next_frame` は補間係数、蓄積時間と経過時間を `f64` で受け渡す。時間の単位はミリ秒。
[名前付きホスト関数を使う場合の命令数上限](https://github.com/ubugeeei-prod/lyren/issues/6667#issuecomment-8185754089)
に対応するため、`runWorld` は 512 フレームごとに `frames.wasm` のインスタンスを作り直す。
物理ワールドを保持し、次のインスタンスに tick、蓄積時間、未処理の経過時間を渡して再開する。

## Node.js から使う

リポジトリのルートで `node --input-type=module` に次のコードを渡す。

```js
import { readFileSync } from 'node:fs';
import { createKagura } from './experiments/lyren/wasm.mjs';

const core = createKagura(readFileSync('output/lyren/kagura.wasm'));
const { wasm } = core;
console.log(core.rng(1).below(1000));                   // 488
console.log(core.findPath(3, [1, 0, 1, 1, 1, 1], 0, 2)); // [0, 3, 4, 5, 2]

// 引数は蓄積時間 (ms)、tick、経過時間 (ms)、毎秒の更新回数、1 フレームの更新上限。
const [updates, alpha, restMs, tick] = wasm.step_fixed_timestep(0, 0, 25, 60, 5);

const world = core.world2d([
  wasm.static_box(0, -0.5, 5, 0.5),       // 中心 x, y, 幅と高さの半分
  wasm.circle(0, 2, 0, 0, 0.5, 1, 0.4, 0), // x, y, vx, vy, 半径, 質量, 摩擦, 角速度
]);
for (let i = 0; i < 120; i++) world.step(1 / 60); // 秒
console.log(world.read(1)); // [sleeping, x, y, vx, vy, angle, spin]
```

物体の識別子は配列の添字。`dynamic_box(x, y, vx, vy, hx, hy, mass, friction, spin)` の
`hx`、`hy` は幅と高さの半分。箱の当たり判定は角度によらず軸に平行。
`world2d(bodies, options)` の既定値は重力 `gravity: [0, -9.8]`、接触のばねの
`hertz: 30` と `damping: 1`、分割数 `substeps: 4`、各分割での反復回数
`velocityIterations: 1` と `relaxIterations: 0`。

- `applyForce(i, x, y)` と `applyTorque(i, torque)` は次の `step` まで累積する。
  `step(0)` は物体を進めずに力とトルクをクリアする。
- `applyImpulse(i, x, y)` はその場で速度を変える。`setVelocity(i, x, y)` はスリープも解除する。
  `setGravity(x, y)` で重力を変えると、次の正の時間ステップで全物体が復帰する。
- `setBullet(i, true)` は高速な円の連続衝突判定を有効にする。動く相手の移動も考慮する。
- `static_circle(x, y, radius)` で固定した円を作れる。`setRestitution(i, value)` で反発係数を設定する。
  `burst(x, y, radius, strength)` は半径内の動く物体に距離に応じた力積を加える。

## 移植した範囲

| Lyren のソース | 計算内容 |
|---|---|
| [random](src/random.lyr)、[timestep](src/timestep.lyr)、[input](src/input.lyr) | シード付き乱数、重み付き抽選、シャッフル、固定時間ステップ、表示間隔に合わせた更新、押下・長押し・解放と PressLatch |
| [grid](src/grid.lyr)、[pathfind](src/pathfind.lyr) | 距離、直線走査、4 方向の A*、4・8 方向の重み付き探索と経路復元 |
| [packing](src/packing.lyr) | MaxRects による矩形配置 |
| [vector](src/vector.lyr)、[polygon](src/polygon.lyr)、[math3d](src/math3d.lyr) | 2D・3D ベクトル、線分交差、多角形の面積・内外判定・三角形分割、クォータニオン |
| [sweep](src/sweep.lyr) | 移動する円・球と同種の形状または AABB の衝突時刻、3D のレイと球・AABB の交差 |
| [physics2d](src/physics2d.lyr)、[solver](src/solver.lyr)、[sleep](src/sleep.lyr) | 円と静止・移動する AABB、TGS Soft、前フレームの接触力積の再利用、摩擦、反発、接触でつながる物体のスリープと復帰 |
| [forces](src/forces.lyr)、[ccd](src/ccd.lyr) | 外力、力積、トルク、円と円・AABB の連続衝突判定 |

グリッドは行優先の一次元配列で、セル番号は `y * width + x`。0 は壁、正の整数は進入コスト。
`findPath` は各歩をコスト 1 として両端を含む経路を返し、到達不能なら `null` を返す。
`spread(width, prices, start, { budget, diagonal })` は進入コストを使う。
戻り値の `cost` は未到達なら −1、`order` は訪問順、`path(to)` は始点を除いた経路。
`walkLine` は両端を除く走査セルと、途中で壁に当たらなかったかを返す。

## 比較方法と制約

- [moonbit/](moonbit/) が入力と出力を JSON で渡し、[compare.mjs](compare.mjs) が Wasm の戻り値を要素ごとに比較する。
  浮動小数点数の許容誤差は設けない。JSON で区別できない `0` と `-0` は同一とする。
- 2D 物理は円 1・16・64・256 個の積み重ね、動く箱、外力や重力の変更、薄い壁や動く円への高速衝突など
  12 シーンで全物体の位置・速度・角度・角速度・スリープ状態を各 120 フレーム比較する。
  全ペアを調べて Kagura のグリッドと同じ順に接触を解くため、大規模なシーンでは計算量が増える。
  WebGPU 描画は 2D の円と軸に平行な矩形が対象。回転する当たり判定、ジョイント、
  3D の剛体シミュレーション、音声、ネイティブ出力は未対応。
- [poll.test.mjs](poll.test.mjs) は経過時間を変えながら同期実行と非同期実行の更新回数・補間係数・物理状態を比較する。
- [build.mjs](build.mjs) が `src/*.lyr` を 1 モジュールの `output/lyren/kagura.lyr` にまとめ、
  `lyr check` の後、Lyren の Library モードでコンパイルする。空の `main` を置き、WASI の呼び出しは行わない。
  Wasm の SIMD、末尾呼び出し、複数戻り値に対応するランタイムが必要。
- [wasm.mjs](wasm.mjs) はスライスをバイトオフセットと要素数、レコードをフィールド順の引数に変換する。
  線形メモリは 1 インスタンス 1 MiB で、先頭の 64 KiB を予約する。作業領域を超えた場合は `RangeError` になる。
  物理ワールドは個別のインスタンスに状態を保持する。
