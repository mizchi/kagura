///|
fn panel(shot : Int32, text : String, src : String) -> Json {
  {
    "scene": "gate",
    "shot": shot,
    "by": "",
    "text": text,
    "stand_ins": if text == "" {
      []
    } else {
      ["line", "voice <a>"]
    },
    "ticks": 90,
    "src": src,
  }
}

///|
fn board(panels : Array[Json]) -> String {
  let board : Json = { "stand_ins": ["guard"], "panels": panels }
  board.stringify()
}

///|
fn panels(items : Array[(Int32, String)]) -> Array[Panel] raise {
  items.map(item => @json.from_json(panel(item.0, item.1, "")))
}

///|
test "two storyboards are paired by the place in the scene, not by the words" {
  let before = panels([(1, "a"), (1, "b"), (2, ""), (3, "c"), (5, "end")])
  let now = panels([(1, "a new"), (2, ""), (2, "more"), (3, "c"), (4, "d")])
  let text = (panel : Panel?) => {
    panel.map_or("-", panel => "\{panel.shot}\{panel.text}")
  }
  debug_inspect(
    pair_up(before, now).map(row => "\{text(row.before)} | \{text(row.now)}"),
    content=(
      #|[
      #|  "1a | 1a new",
      #|  "1b | -",
      #|  "2 | 2",
      #|  "- | 2more",
      #|  "3c | 3c",
      #|  "- | 4d",
      #|  "5end | -",
      #|]
    ),
  )
}

///|
test "the page shows each panel, and what differs from the earlier one" {
  let now = board([panel(1, "<門>", "data:a"), panel(2, "", "data:b")])
  let alone = storyboard_page(now, "")
  assert_true(alone.contains("&lt;門&gt;"))
  assert_false(alone.contains("<門>"))
  assert_true(alone.contains("カット2 ・ 1.5秒"))
  assert_true(alone.contains("台詞なし"))
  assert_true(alone.contains("まだ仮のもの: <span class=\"tag\">guard<"))
  assert_true(alone.contains(">仮の台詞</span>"))
  assert_true(alone.contains(">仮の声 &lt;a&gt;</span>"))
  assert_false(alone.contains("この場面はありません"))
  // From before lines had stand-ins.
  let before = board([panel(1, "門", "data:a"), panel(3, "", "data:c")])
    .replace(
      old="\"stand_ins\":[\"guard\"]",
      new="\"stand_ins\":[\"guard\",\"sound gate\"]",
    )
    .replace(old="\"stand_ins\":[\"line\",\"voice <a>\"],", new="")
  let compared = storyboard_page(now, before)
  for
    part in [
      "絵は同じ", "前の台詞: <p>門</p>", "追加", "今はない", "この場面はありません",
      "src=\"data:c\"", "まだ仮のもの: <span class=\"tag\">guard<", "前は仮だったもの: <span class=\"tag\">音 gate<",
    ] {
    assert_eq((part, compared.contains(part)), (part, true))
  }
  assert_eq(storyboard_page("{}", ""), "")
  assert_eq(storyboard_page(now, "[]"), "")
}
