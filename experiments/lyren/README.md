# Kagura のコアを Lyren で動かす

[Lyren](https://github.com/lyren-lang/lyren) で実装した Kagura の計算部分から、
`env.memory` だけをインポートする `kagura.wasm` を生成する。
計算部分は [lyren-lang/xlibs](https://github.com/lyren-lang/xlibs) のパッケージ `kagura_core` にあり、
ここにはゲーム、描画データ、フレームループと Wasm の入口を置く。比較のたびにテスト入力を生成し、
このリポジトリの MoonBit 版から期待値を得る。
公開モジュールやゲーム本体からは使わない。

## ブラウザで動かす

WebGPU 対応のブラウザ、Node.js 24 以上、pnpm、just、Lyren を使う。
macOS arm64、Node.js 24.24.0、[Lyren `f6217be1fc`](https://github.com/lyren-lang/lyren/commit/f6217be1fc810ebaa5553492be20fd13a8d97ebca5295e0d141cd0b5eb09fb20) で動作を確認した。

```sh
# Kagura のルートから実行。Lyren のチェックアウト先に合わせて変更する。
export LYREN_ROOT="$HOME/ghq/github.com/ubugeeei-prod/lyren"
(cd "$LYREN_ROOT" && ./x boot)
pnpm install --frozen-lockfile
just lyren-dev-jspi
```

- [Survivor](http://127.0.0.1:4183/?game=survivor) はドラッグ、矢印キー、WASD で移動する。
  攻撃は自動。緑の宝石を集め、レベルが上がったらボタンか 1〜3 で強化を選ぶ。
- [物理デモ](http://127.0.0.1:4183/) はクリックまたはタップでボールを弾く。
  初期状態は無重力で、上向きと下向きにも変えられる。
- どちらも Space で一時停止と再開、R でリセット。ポートは `just lyren-dev-jspi 4184` のように変更できる。

JSPI 専用ビルドには poll のコードを含めない。JSPI 非対応のブラウザも使う場合は、
`just lyren-dev` を実行し、[ポート 4182](http://127.0.0.1:4182/?game=survivor) を開く。
このビルドは JSPI を優先し、使えなければ poll を読み込む。`?game=survivor&loop=poll` と
`?game=survivor&loop=jspi` で実行方式を固定できる。

## ビルドと検証

比較にはこのリポジトリの MoonBit 開発環境も必要。

```sh
just lyren-wasm   # output/lyren/ に kagura.wasm と kagura.d.ts を生成
just lyren-jspi   # JSPI 版をビルドし、2 万フレームと中断処理を検証
just lyren-web-jspi # JSPI 専用の静的サイトを output/lyren/jspi-web/ に生成
just lyren-poll   # poll 版をビルドし、2 万フレームと中断処理を検証
just lyren-test   # 両ループ、ECS、ゲーム、MoonBit との比較、描画データのテスト
just lyren-web    # output/lyren/web/ に静的サイトを生成
pnpm exec playwright install chromium  # 初回のみ
just lyren-e2e    # 生成したサイトを Chromium で操作して描画結果を確認
```

ghq で両リポジトリを管理していれば `LYREN_ROOT` は省略できる。
`LYR` に実行ファイルを指定すると最優先で使う。`LYREN_ROOT` が未指定のときは、
プロジェクト用にコピーした `output/lyren/toolchain/lyr`、ghq の Lyren の `.work/boot-path`、
`PATH` 上の `lyr` の順に探す。プロジェクト用には `workspace-tools` ディレクトリごとコピーする。
上流の変更を試すには、更新後に `./x boot` して `LYREN_ROOT` を明示すればよい。

### kagura_core を変更する

最初のビルドで、[`xlibs.commit`](xlibs.commit) に書いたコミットの xlibs を `experiments/lyren/xlibs/` に取得する。
このディレクトリは git の管理対象外。xlibs は SHA-256、このリポジトリは SHA-1 を使うため、submodule にはできない。

1. `experiments/lyren/xlibs/` でブランチを作って編集する。ブランチ上か未コミットの変更がある間は、
   ビルドがその内容をそのまま使い、警告を表示する。
2. `just lyren-test` で MoonBit 版と比較し、xlibs に push する。
3. `xlibs.commit` を新しいコミットに書き換え、`git -C experiments/lyren/xlibs switch --detach` で固定に戻す。

Lyren のほかのプログラムからは `env.deps.kagura_core.random` のようにモジュールごとにインポートできる。
新しい公開関数を JS から呼ぶには、[`src/kagura.lyr`](src/kagura.lyr) にも呼び出しを加える。

## Wasm の実行時間を比較する

`just lyren-bench` で MoonBit と Lyren をビルドし、同じ Node.js プロセスで実行する。
Blood 版の Kagura が手元にあれば、`package.blood` があるディレクトリを指定して 3 言語で比較できる。

```sh
just lyren-bench
BLOOD_KAGURA=/path/to/kagura just lyren-bench
```

Blood 版は別途用意する。Blood 0.0.22、wasm32 対応の clang、wasm-ld で確認した。
必要に応じて `BLOOD_CC` と `BLOOD_WASM_LD` で実行ファイルを指定する。
macOS では Homebrew の LLVM、リンカーは rustup の stable に同梱されたものも探す。
毎回同じ場所を使う場合は `output/lyren/blood-kagura.path` にディレクトリのパスを 1 行で保存できる。
`BLOOD_KAGURA` が優先され、空文字を指定すると Blood を省略する。

| 1 回の Wasm 呼び出しで実行する処理 | 照合する戻り値 |
| --- | --- |
| シードを変えて 0 以上 100 未満の乱数を 1 万回生成 | 生成した整数の合計 |
| 128×128 の空の盤で左上から最下段の 8 通りの終点のうち 1 つまで A* で探索 | 復元した経路のセル番号の合計 |
| 床と左右の壁に囲まれた円 64 個を 1/60 秒刻みで 120 フレーム更新 | 最後に追加した円の各フレームの高さの合計 |

実行順を毎回ずらし、3 回のウォームアップ後に 9 回測る。全呼び出しの戻り値を計測区間の外で
MoonBit と照合し、不一致なら失敗する。表示は 1 呼び出しあたりの時間の中央値（µs）。
各回の時間、Wasm の SHA-256、実行環境は `output/lyren/bench.json` に保存する。
盤や物体の初期化は含み、ビルド、Wasm のインスタンス化、描画、非同期のフレームループは含まない。
Lyren は作業領域を使い回し、2D 物理の衝突候補の探し方も各実装で異なる。

### 2D 物理の CPU プロファイル

`just lyren-profile` は [Lyren の `--names`](https://github.com/lyren-lang/lyren/pull/7202) を使い、
関数名を含む `output/lyren/profile.wasm` を生成する。通常のベンチとブラウザ用の Wasm は変更しない。
円 64 個を 120 フレーム更新する処理で 12 回ウォームアップし、続く 512 回を Node.js で計測する。
毎回、最後の円の高さの合計が MoonBit 版と一致することを確認する。

サンプリング間隔は 200 µs に設定している。表の `self` は、Wasm の関数内で採れたサンプルのうち、
その関数がスタックの先頭にあった割合を示す。名前が残るのは `bench.lyr` の関数だけで、`kagura_core` の関数は `fn_119` のような
番号で表示される。Lyren は import したモジュールの関数名を結合時に番号へ置き換える。
呼び出し経路は `output/lyren/pile.cpuprofile` を Chrome DevTools の
Performance パネルに読み込むと確認できる。

## 初期化時にメモリを渡す

[`build.mjs`](build.mjs) は `lyr build --wasm-core --import-memory --host-buffer 2621440 --types`
でライブラリを生成する。`createKagura(bytes)` は必要なページ数を `lyren.memory` から読み、
専用のメモリを確保する。呼び出し側で上限や初期サイズを決める場合は次のように渡す。

```js
import { readFileSync } from 'node:fs';
import { createKagura } from './experiments/lyren/wasm.mjs';

const module = new WebAssembly.Module(readFileSync('output/lyren/kagura.wasm'));
const [layout] = WebAssembly.Module.customSections(module, 'lyren.memory');
const initial = new DataView(layout).getUint32(0, true);
const memory = new WebAssembly.Memory({ initial, maximum: initial + 1 });
const core = createKagura(module, { memory });
console.log(core.wasm.memory === memory, core.wasm.host_buffer()); // true [1048576, 2621440]
```

- このビルドの最小サイズは 56 ページ。先頭の 1 MiB は Lyren 専用で、初期値をゼロに保つ。
  `host_buffer()` は作業領域の開始位置と長さをバイト単位で返す。
- 2.5 MiB の作業領域で 256×256 セルの経路探索ができる。足りない場合は `RangeError` になる。
  呼び出しの間に `memory.grow(1)` で 64 KiB 追加すると、257×257 セルも探索できる。
  `host_buffer()` の返り値は変わらず、アダプタが追加ページを作業領域に含める。
- 渡すメモリはこのコア専用の非共有メモリにする。`ecs()`、`world2d()`、`survivor()` は
  フレーム間で状態を保持するため、それぞれ独立したインスタンスとメモリを確保する。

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
`Float64Array`。矩形は半径 0、回らない箱の角度は 0、色は `0xRRGGBB`、スタイルは 0〜255。
次の `drawList` や `setPaint` で上書きする。GPU への転送時にまとめて `f32` に変換する。
`renderer.point(clientX, clientY)` で CSS 上の座標をワールド座標に戻せる。
入力と描画ループの実例は [`main.ts`](web/main.ts) にある。

## スプライトと ECS

[Survivor の更新処理](src/survivor.lyr) は [MoonBit のサンプル](../../examples/games/survivor/game.mbt)
から移植した。Lyren が敵の出現、追跡、射撃、衛星、衝撃波、衝突、経験値、強化と画面遷移を扱う。
[描画処理](src/survivor_draw.lyr) がカメラに合わせて地面と草木を描き、画面に合成してから
光とキャラクターを重ねる。[ブラウザ側](web/survivor.ts) が入力、アトラスの読み込みと HUD 表示を担当する。

`renderer.upload(id, w, h, pixels)` は RGBA8 の画像を登録し、`renderer.renderTarget(id, w, h)`
は描画先を予約する。画像 ID は 1 以上、画面は 0。同一フレーム内で描いたテクスチャを後続の
描画で参照できる。最後の描画先は画面にする。

`renderer.sprites(game.drawList(alpha))` に渡す [命令](src/sprite.lyr) は 1 個につき 16 個の
`f64`。中心座標と幅・高さ、左上原点の正規化 UV とその幅・高さ、回転角（ラジアン）・RGB・
不透明度・予約語、画像 ID・合成方法・描画先 ID・予約語の順。合成方法は 0 がコピー、1 が
アルファ合成、2 が加算。画像・合成方法・描画先が一致する連続した命令を最大 240 個ずつ描く。

```js
const ecs = core.ecs(256);
const id = ecs.spawn({ position: [1, 2], velocity: [-3, 6], health: 2, tag: 8 });
ecs.step(0.5);
console.log(ecs.query(['position', 'velocity'], 8), ecs.read(id).position); // [id], [-0.5, 5]
ecs.damage(id, 2);
ecs.step(0); // HP が尽きた実体を回収
```

[2D ECS](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/ecs.lyr) の実体は位置を持ち、速度・HP・スプライト・物理ボディを任意で付けられる。
タグ 0 は絞り込みなし。容量は最大 4,096 個。ID は下位 12 ビットがスロット、上位 20 ビットが世代。
`destroy(id)` は即座にスロットを解放する。`body` に物理ボディの添字を指定した実体には
`ecs.syncTo(world)`、`world.step(dt)`、`ecs.syncFrom(world)` の順に速度の書き込みと位置・速度の
読み戻しを行う。二重に移動しないよう `ecs.step` はリンクした実体の位置を進めない。

## JSPI でフレームを待つ

[`frames.lyr`](frames.lyr) が `step_fixed_timestep` で 60 Hz の時計を進める。
`just lyren-jspi` は `lyr build --wasm-jspi --js` で `jspi.wasm`、`jspi.js`、`jspi.d.ts`
を生成する。Wasm が呼ぶホスト関数は `next_frame` だけで、待機中の tick と蓄積時間も Wasm に保持する。
[`runJSPI`](jspi.mjs) の引数と戻り値は下の `runWorld` と同じ。

```js
import { readFileSync } from 'node:fs';
import { createKagura } from './experiments/lyren/wasm.mjs';
import { runJSPI } from './experiments/lyren/jspi.mjs';

const core = createKagura(readFileSync('output/lyren/kagura.wasm'));
const game = core.survivor();
game.press();
await runJSPI(game, {
  wasm: readFileSync('output/lyren/jspi.wasm'),
  nextFrame: ({ tick }) => tick < 120 ? 1000 / 60 : null,
});
console.log(game.read());
```

## wasm-poll でフレームを待つ

`just lyren-poll` は同じ [`frames.lyr`](frames.lyr) から `lyr build --wasm-poll --js` で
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

`next_frame` は補間係数と経過時間を `f64` で受け渡す。`runWorld` は `fuel: 'per-poll'` を指定し、
poll のたびに命令数の上限をリセットする。ループ終了まで同じ Wasm インスタンスを使う。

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
`hx`、`hy` は幅と高さの半分。`static_box` と `dynamic_box` の当たり判定は角度によらず軸に平行。
角度に合わせて回る箱は `rotated_box(x, y, vx, vy, hx, hy, mass, friction, spin, angle)` と
`static_rotated_box(x, y, hx, hy, angle)` で作る。角度は反時計回りのラジアン。
`world2d(bodies, options)` の既定値は重力 `gravity: [0, -9.8]`、接触のばねの
`hertz: 30` と `damping: 1`、分割数 `substeps: 4`、各分割での反復回数
`velocityIterations: 1` と `relaxIterations: 0`。

- `applyForce(i, x, y)` と `applyTorque(i, torque)` は次の `step` まで累積する。
  `step(0)` は物体を進めずに力とトルクをクリアする。
- `applyImpulse(i, x, y)` はその場で速度を変える。`setVelocity(i, x, y)` はスリープも解除する。
  `setGravity(x, y)` で重力を変えると、次の正の時間ステップで全物体が復帰する。
- `setPose(i, x, y, angle)` は位置と角度、`setSpin(i, spin)` は角速度を変え、どちらもスリープを解除する。
  動く床は、`static_*` の物体に `setVelocity` で速度を与え、毎フレーム `setPose` で同じだけ動かして作る。
  速度だけを与えると、動かないベルトコンベヤになる。`setPose` の移動は `drawList` の補間に含まれない。
- `setBullet(i, true)` は高速な円の連続衝突判定を有効にする。動く相手の移動も考慮する。
- `static_circle(x, y, radius)` で固定した円を作れる。`setRestitution(i, value)` で反発係数を設定する。
  `burst(x, y, radius, strength)` は半径内の動く物体に距離に応じた力積を加える。

`joints` に渡したジョイントは、ワールドを作った後は増減できない。

```js
const world = core.world2d(bodies, { joints: [
  // 物体 a, b、a 側と b 側の取り付け位置 x, y、長さ、ばねの周波数 (Hz)、減衰比
  wasm.distance_joint(0, 1, 0, 0, 0, 0, 2, 4, 0.5),
  wasm.revolute_joint(1, 2, 0.5, 0, -0.5, 0, 0, 0), // 長さを除いて同じ順
] });
```

取り付け位置は物体の中心からの座標で、物体と一緒に回る。周波数が 0 なら固いジョイントになる。
つないだ物体同士も衝突する。MoonBit と同じ順になるよう、距離のジョイントをすべて解いてから回転のジョイントを解く。

## 3D のワールド

`core.world3d(bodies, options)` は球と箱のワールドを作る。箱には、軸に揃ったまま動くもの（`block`）と、
傾いて回るもの（`crate`）がある。

```js
const world = core.world3d([
  wasm.static_block(0, -0.5, 0, 10, 0.5, 10), // 中心、各軸の半分の長さ
  wasm.static_ball(3, 0, 0, 1),               // 中心、半径
  wasm.block(0, 2, 0, 0, 0, 0, 0.5, 0.5, 0.5, 1, 0.3), // 中心、速度、半分の長さ、質量、摩擦
  wasm.ball(0, 4, 0, 1, 0, 0, 0.5, 1, 0.4, 0, 0, 0),   // 中心、速度、半径、質量、摩擦、角速度
  // 中心、速度、半分の長さ、質量、摩擦、回転（四元数 x y z w）、角速度
  wasm.crate(2, 3, 0, 0, 0, 0, 0.5, 0.3, 0.5, 1, 0.4, 0, 0, 0, 1, 0, 2, 0),
  wasm.static_crate(-4, 1, 0, 2, 0.1, 2, 0, 0, 0.28, 0.96), // 中心、半分の長さ、回転
]);
world.applyImpulse(3, [0, 2, 0]);
world.step(1 / 60);
const [sleeping, x, y, z, vx, vy, vz, qx, qy, qz, qw, wx, wy, wz] = world.read(3);
```

- `options` は `world2d` と同じ名前と既定値に、衝突候補を探すセルの辺の長さ `cell: 1` を加えたもの。
  よくある物体の大きさに近い値がよい。大きな床を細かいセルで覆うとメモリが増え、
  上限（約 420 万セル）を超えた `step` は `RangeError` を投げて何も変えない。
- `applyForce`、`applyTorque`、`applyImpulse`、`setVelocity`、`setSpin` は番号と 3 要素の配列を取る。
  どれもスリープを解除する。ただし最初の 3 つは、値が 0 なら解除しない。
- `setGravity([x, y, z])`、`setRestitution(i, value)`、`step(dt)` は `world2d` と同じ。
- 速い物体は静止した箱をすり抜けない。動く物体や球は、1 ステップの移動が大きいとすり抜けることがある。
- `block` は衝突で回らない。`crate` は床や他の箱と最大 4 点で接触し、衝突で回る。回転には長さ 1 の四元数を渡す。
- `joints` には、2 つの物体の番号、それぞれの中心から見た取り付け位置、ばねの硬さと減衰を渡す。硬さ 0 は曲がらない接続になる。
  `wasm.distance_joint3(0, 1, 0, 0, 0, 0, 0, 0, 2, 4, 0.5)` は距離 2 を保つ棒、
  `wasm.ball_joint3(1, 2, 0.5, 0, 0, -0.5, 0, 0, 0, 0)` は 1 点でつなぐ関節になる。ワールドを作った後は増減できない。
- 弾丸の指定はまだない。

## 壁への問い合わせ

`walls(width, prices, tile)` は盤のコピーを持ち、座標で壁を調べる。0 のセルと盤の外が壁。
`tile` はセルの一辺（既定値 1）で、座標の原点はセル 0 の角。`size` は調べる正方形の一辺。

```js
const walls = core.walls(4, [1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1, 1], 16);
walls.at(40, 24);                // true。点が壁の中にあるか
walls.touches(24, 24, 18);       // true。正方形が壁に触れるか
walls.sees([8, 8], [56, 40], 0); // false。壁に遮られずに直進できるか
walls.slide(24, 20, 6, 5, 8);    // [24, 25]。x、y の順に動かし、壁に入る移動を除く
walls.nearestVisible([8, 8], [[56, 40], null, [24, 40]], 64, 0); // 2。範囲内で最も近い見える点の添字か null
walls.block(8, 24, 8);           // 円の範囲を壁にする
core.findPath(4, walls.cells(), 1, 3);
```

`set(cell, price)` は 1 セルを変える。`sees` は線分を 1 セルにつき 4 か所で調べるので、角をかすめる壁を見落とすことがある。

## 移植した範囲

| Lyren のソース | 計算内容 |
|---|---|
| [random](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/random.lyr)、[timestep](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/timestep.lyr)、[input](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/input.lyr) | シード付き乱数、重み付き抽選、シャッフル、固定時間ステップ、表示間隔に合わせた更新、押下・長押し・解放と PressLatch |
| [grid](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/grid.lyr)、[pathfind](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/pathfind.lyr) | 距離、直線走査、4 方向の A*、4・8 方向の重み付き探索と経路復元 |
| [packing](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/packing.lyr) | MaxRects による矩形配置 |
| [vector](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/vector.lyr)、[polygon](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/polygon.lyr)、[math3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/math3d.lyr) | 2D・3D ベクトル、線分交差、多角形の面積・内外判定・三角形分割、クォータニオン |
| [walls](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/walls.lyr) | 壁との接触、見通し、壁に沿う移動、円形の障害物 |
| [sweep](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/sweep.lyr) | 移動する円・球と同種の形状または AABB の衝突時刻、3D のレイと球・AABB の交差 |
| [physics2d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/physics2d.lyr)、[obb](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/obb.lyr)、[broadphase](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/broadphase.lyr)、[solver](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/solver.lyr)、[sleep](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/sleep.lyr) | 円、静止・移動する AABB と回転する箱、空間ハッシュによる衝突候補の抽出、TGS Soft、前フレームの接触力積の再利用、摩擦、反発、接触でつながる物体のスリープと復帰 |
| [forces](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/forces.lyr)、[ccd](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/ccd.lyr) | 外力、力積、トルク、円と円・AABB の連続衝突判定 |
| [joints](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/joints.lyr)、[angle](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/angle.lyr) | 2 つの物体を一定の距離か 1 点でつなぐジョイント、正弦と余弦 |
| [physics3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/physics3d.lyr)、[boxes3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/boxes3d.lyr)、[contact3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/contact3d.lyr)、[grid3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/grid3d.lyr)、[solver3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/solver3d.lyr)、[joints3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/joints3d.lyr)、[sleep3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/sleep3d.lyr)、[ccd3d](https://github.com/lyren-lang/xlibs/blob/aefc5217c192aa5f96c319a3a08579e47cb0dcc13fa83afc206662d3cff40964/pkgs/kagura_core/ccd3d.lyr) | 球、軸に揃った箱、傾いて回る箱の 3D 剛体、ジョイント、空間ハッシュ、TGS Soft、摩擦、回転、反発、スリープと復帰、静止した箱への連続衝突判定 |

グリッドは行優先の一次元配列で、セル番号は `y * width + x`。0 は壁、正の整数は進入コスト。
`findPath` は各歩をコスト 1 として両端を含む経路を返し、到達不能なら `null` を返す。
`spread(width, prices, start, { budget, diagonal })` は進入コストを使う。
戻り値の `cost` は未到達なら −1、`order` は訪問順、`path(to)` は始点を除いた経路。
`walkLine` は両端を除く走査セルと、途中で壁に当たらなかったかを返す。

## 比較方法と制約

- [moonbit/](moonbit/) が入力と出力を JSON で渡し、[compare.mjs](compare.mjs) が Wasm の戻り値を要素ごとに比較する。
  浮動小数点数の許容誤差は設けない。MoonBit は Wasm で実行する。JS 版の正弦と余弦は
  `Math.sin` などの結果なので、エンジンによって最後の桁が変わるため。
  JSON で区別できない `0` と `-0` は同一とする。
- 壁への問い合わせは、セルの大きさが違う 12 の盤で計 7,000 件以上を比較する。
- 2D 物理は円 1・16・64・256 個の積み重ね、動く箱、外力や重力の変更、振り子、板をつないだ橋、傾いた箱の山と坂、動く床と回る板、薄い壁や動く円への高速衝突など
  29 シーンで全物体の位置・速度・角度・角速度・スリープ状態を各 120 フレーム比較する。
  `world2d()` は `step_2d_grid` を使い、1×1 のセルを共有する物体だけを調べる。
  セルは最初に訪れた順に処理し、複数のセルを共有する組の接触は一度だけ解く。
  物体が占めるセル数の合計が作業領域（物体数 × 8 + 64）を超えたフレームでは、
  従来の `step_2d` と同じ全ペア探索に切り替える。大きな床や壁を置くとこの処理が増える。
- 3D 物理は球の山、球と箱を混ぜて投げ込んだ箱庭、積んだ箱、床の継ぎ目の上の滑走、壁への高速衝突、眠った球を起こす落下、
  1 点に集まる球、積んだ傾く箱、坂、交差する梁、鎖など 49 シーンで、全物体の位置・速度・回転・
  角速度・スリープ状態を各 180 フレーム計算し、
  シーンごとに 1〜10 フレームおきに比較する。`core/physics3d` のうち、弾丸、
  中心からずらした当たり判定、物体ごとの減衰は移植していない。
- 音声とネイティブ出力は未対応。
- Survivor は個別の描画素材を使い、上限を敵 100 体、宝石 128 個、衛星 16 個にした。
  衛星の初期角度と移動速度強化は元の実装と異なる。
  [game.test.ts](web/game.test.ts) は無操作での MoonBit 版の実測値と比較し、移動と強化も検証する。
- [jspi.test.mjs](jspi.test.mjs) と [poll.test.mjs](poll.test.mjs) は経過時間を変えながら同期実行と非同期実行の更新回数・補間係数・物理状態を比較する。
- [build.mjs](build.mjs) が [`src/kagura.lyr`](src/kagura.lyr) を `main` を持たないライブラリにコンパイルする。
  Wasm に出るのはこのファイルの公開関数だけなので、ライブラリの関数を 1 つずつ呼び出している。
  Wasm の SIMD、末尾呼び出し、複数戻り値に対応するランタイムが必要。
- [wasm.mjs](wasm.mjs) はスライスをバイトオフセットと要素数、レコードをフィールド順の引数に変換する。
  [wasm.test.mjs](wasm.test.mjs) がメモリの受け渡し、容量の境界と拡張後の経路復元を検証する。
