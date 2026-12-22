///|
test "placing an existing action exchanges slots without mutating the source" {
  let layout : @loadout.Layout[String] = {
    size: 3,
    empty: "",
    allow_empty: true,
  }
  let source = ["a", "", "b"]
  assert_eq(layout.assign(source, 0, "b"), Some(["b", "", "a"]))
  assert_eq(layout.assign(source, 1, "a"), Some(["", "a", "b"]))
  assert_eq(layout.assign(source, 0, ""), Some(["", "", "b"]))
  assert_eq(layout.assign(source, 0, "c"), Some(["c", "", "b"]))
  assert_eq(layout.assign(source, 0, "a"), Some(source))
  assert_eq(source, ["a", "", "b"])
}

///|
test "reject invalid edits and saves atomically" {
  let layout : @loadout.Layout[Int32?] = {
    size: 3,
    empty: None,
    allow_empty: true,
  }
  let source = [None, Some(0), None]
  let unlocked = fn(item : Int32?) { item == Some(0) }
  assert_eq(layout.assign(source, -1, Some(1)), None)
  assert_eq(layout.assign(source, 3, Some(1)), None)
  assert_eq(layout.assign(source, 0, Some(2), available=unlocked), None)
  assert_eq(
    layout.assign(source, 1, None, available=unlocked),
    Some([None, None, None]),
  )
  assert_eq(layout.restore([Some(1), Some(1), None]), None)
  assert_eq(layout.restore([Some(0)]), None)
  assert_eq(layout.restore([Some(0), None, Some(1)], available=unlocked), None)
  let saved = layout.restore(source, available=unlocked).unwrap()
  source[0] = Some(2)
  assert_eq(saved, [None, Some(0), None])
}

///|
test "required slots cannot be cleared" {
  let layout : @loadout.Layout[Int32] = {
    size: 2,
    empty: 0,
    allow_empty: false,
  }
  assert_eq(layout.assign([1, 2], 0, 0), None)
  assert_eq(layout.restore([0, 1]), None)
  assert_eq(layout.assign([1, 2], 1, 1), Some([2, 1]))
}
