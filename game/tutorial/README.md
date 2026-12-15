# tutorial

`mizchi/kagura_game/tutorial` は順番に進む課題を定義する。プレイヤーごとに保持するのは現在の段階だけで、
`Track[S]` は共有できる。段階の型 `S` には `Eq` を実装した列挙型などを使う。

```moonbit
let track = @tutorial.Track::new(
  [
    @tutorial.Step(10, "intro"),
    @tutorial.Step(20, "practice"),
    @tutorial.Substep(21, "confirm"),
  ],
  complete=(30, "done"),
).unwrap()
let first = track.start()
let practice = track.next(first).unwrap()
let confirm = track.next(practice).unwrap()
let saved = track.checkpoint(confirm).unwrap()
let restored = track.restore(saved).unwrap()
assert_eq(track.step_number(restored), Some(2))
assert_eq(track.total, 2)
assert_true(track.reached(restored, practice))
```

- `Step` は表示上の課題番号を 1 つ進める。`Substep` は番号を変えずに再開地点を増やす。
- 一覧が空、先頭が `Substep`、保存 ID が空、段階や保存 ID に重複がある場合は構築に失敗する。完了地点も検査対象になる。
- `next` は次の段階を返す。課題の達成を確認してから、呼び出し側で状態を更新する。完了地点には次の段階も表示番号もない。
- `reached` は指定した段階に到達済みかを調べる。現在の段階も含み、未知の段階には `false` を返す。
- セーブには表示番号を使わず `checkpoint` の ID を使う。`restore` はその ID から段階を引くだけなので、達成時の処理は再実行されない。未知の ID には `None` を返す。

イベントで分岐するシーンの遷移には [scene_flow](../scene_flow/README.md) が使える。
