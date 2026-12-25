# 他のゲームエンジンの AI エージェント向け機能

2026-12-24 時点の調査と、Kagura に取り入れたもの・取り入れていないものの一覧。
確認の深さは資料ごとに違うため、表に示す。

## 各エンジンの機能

| エンジン | 提供元 | 機能 | 確認した資料 |
| --- | --- | --- | --- |
| Unity | 公式 | Unity CLI の `unity mcp`。CLI と MCP が同じコマンド登録を使う。シーンの操作、C# の評価、画面の取得、独自コマンドの追加、エージェント用 skill。以前の `com.unity.ai.assistant` 内の MCP サーバーは非推奨 | 公式文書 |
| Unreal Engine | 公式（実験的） | 5.8 の Unreal MCP プラグイン。C++ / Python の関数をツールとして登録し、`list_toolsets` などで必要なものだけを読み込む。5.9 で skill、外部エージェントを動かすエディタ内パネル、Insights の MCP を追加 | 公式文書。5.9 のリリースノートは一部のみ |
| Roblox Studio | 公式 | Studio 内蔵の MCP サーバー。プレイの開始と停止、キーとマウスの入力、コンソールの取得 | 検索結果の要約のみ |
| Godot | コミュニティ | 公式の AI 機能は見つからなかった。複数の第三者プラグインが、停止・1 フレーム送り・条件までの進行・状態の要約を提供する | 各プラグインの README。4.6 / 4.7 のリリースノートは未確認 |

Godot Foundation は 2026-06-30 に、自律エージェントによる貢献と AI が書いたコードを制限する方針を発表した。
これはエンジン本体への貢献の規則で、Godot で作るゲームの制作方法の規則ではない。

## 共通していた設計

1. **エディタを操作する API から、起動中のゲームを確かめる API へ広がっている。** コードを書く道具はエージェント側にあり、エンジンに求められるのは結果を確かめる手段になる。
2. **CLI と MCP で同じ処理を使う。** Unity は専用の MCP サーバーを非推奨にし、CLI に統合した。
3. **ゲームの時間を止める。** エージェントは応答まで数秒かかる。Godot のプラグインは、観察中に状態が進まないことを明記している。
4. **画像より先に文章で状態を返す。** 画像は読み取りの誤差があり、量も多い。
5. **エラーに直し方を書く。** 使えるコマンドや対象の候補を返し、次の呼び出しで直せるようにする。
6. **ツールの数を抑える。** 多いと選択を誤り、説明だけで文脈を消費する。Unreal は一覧を段階的に読み込む。

## 取り入れたもの

`kagura play` と `kagura mcp`。使い方は [CLI の説明](../../cmd/kagura/README.md#ゲームを操作して確かめる)。

| 項目 | Kagura での実装 |
| --- | --- |
| CLI と MCP の共通化 | どちらも `core/playtest` の同じスクリプトと報告を使う |
| 停止したゲーム | 呼び出しの間は 1 tick も進まない。`until <条件>` で必要なところまで進める |
| 文章での報告 | UI・状態・3D シーンの変わった項目だけを返す。画像は求められたときだけ |
| 直し方のあるエラー | 対象や項目が無ければ今あるものの一覧を、行の間違いには書き方の一覧を返す |
| 少ないツール | 8 個。操作は 1 回の呼び出しに複数行をまとめられる |
| 変更後の比較 | `play_reload` が再ビルドし、同じ操作で同じ場面まで進め、変更前との違いを返す |
| 記録と再生 | 操作を保存し、テストとして実行する。最後の画面と状態まで比較できる |

再生が一致するのは、時計・乱数・保存データ・通信を固定し、2D を GPU なしで描画しているため。
記録と再生を持つエンジンは他にもある（MarkJ、mimesis、NodeTool の紹介文による。動作は未確認）。

## 取り入れていないもの

| 候補 | 理由 |
| --- | --- |
| 任意コードの評価（Unity の `script eval` など） | ソースを直して `play_reload` すれば足りる。Unity の文書では、MCP から隠しても評価自体は無効にできない |
| エディタ内のチャット（Unreal、Unity） | 利用者のエージェントをそのまま使う方針。Studio は観察用にとどめる |
| シーン編集のツール | シーンの正本はコード。編集の入口を増やすと正本が分かれる |
| 素材の生成 | [character-pipeline](../tools/character-pipeline.md) と [制作パイプライン](../design/game-factory.md) が別にある |

## 今後の候補

- **3D の画面。** `play_screenshot` は 2D だけを描く。native の `--backend gpu` と同じ描画を使えれば 3D も返せる。
- **ゲーム独自のコマンド。** Unity の `[CliCommand]` や Unreal の `AICallable` に当たるもの。今は `fieldEditor` の数値だけを変更できる。
- **性能の計測。** Unreal の Insights MCP に当たるもの。`kagura profile` の結果をツールとして返す。
- **Studio との共通化。** Studio の WebMCP はブラウザ内で別の実装を持つ。観察の部分は同じ報告にまとめられる。

## 資料

- Unity: [Unity CLI](https://docs.unity.com/en-us/unity-cli)、[MCP サーバーからの移行](https://docs.unity.com/en-us/unity-cli/replace-mcp-server-unity-cli)、[unity-pipeline](https://docs.unity.com/en-us/unity-cli/unity-pipeline/unity-pipeline-package)、[コマンドの定義](https://docs.unity.com/en-us/unity-cli/command-name-conventions/define-command)、[セキュリティ](https://docs.unity.com/en-us/unity-cli/unity-cli-security)
- Unreal Engine: [Unreal MCP](https://dev.epicgames.com/documentation/en-us/unreal-engine/unreal-mcp-in-unreal-editor)
- Roblox: [Studio MCP](https://create.roblox.com/docs/studio/mcp)
- Godot: [satelliteoflove/godot-mcp](https://github.com/satelliteoflove/godot-mcp)、[Erodenn/godot-mcp-runtime](https://github.com/Erodenn/godot-mcp-runtime)、[c000nstantin420-rgb/godot-dev-mcp](https://github.com/c000nstantin420-rgb/godot-dev-mcp)、[hi-godot/godot-ai](https://github.com/hi-godot/godot-ai)、[貢献の方針](https://godotengine.org/article/contribution-policy-2026/)
- MCP: [2026-07-28 版の変更点](https://modelcontextprotocol.io/specification/2026-07-28/changelog)
