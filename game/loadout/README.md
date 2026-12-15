# loadout

`mizchi/kagura_game/loadout` を import すると、任意の型の値を固定数の枠に割り当てられる。
`Layout[T]` に枠数と空き値、空きを許すかを指定する。`T` は `Eq` を実装していればよい。
すべての値を割り当てに使いたい場合は `Layout[T?]` の空き値を `None` にする。

```moonbit
let layout : @loadout.Layout[String?] = {
  size: 3, empty: None, allow_empty: true,
}
let current = [Some("a"), None, Some("b")]
let swapped = layout.assign(current, 0, Some("b")).unwrap()
// [Some("b"), None, Some("a")]
let cleared = layout.assign(swapped, 2, None).unwrap()
let restored = layout.restore(cleared, available=id => id == Some("b"))
```

- 枠番号は 0 始まり。同じ値を別の枠に割り当てると、元の枠と入れ替える。空き値は何度でも使える。
- `assign` は新しく指定した値だけを `available` で検査する。既存の割り当てが利用不能になっていても取り外せる。
- `restore` は保存された全枠を検査する。サイズ違い、重複、不正な値、許可されていない空き枠があれば `None` を返す。
- どちらも入力配列を変更しない。成功すると独立した配列を返す。戻り値の採用、保存形式、利用条件は呼び出し側で決める。
