///|
test "every icon names its own tile of the sheet" {
  let seen : Map[(Int32, Int32), String] = Map([])
  for icon in @icons.all {
    let (column, row) = icon.tile
    assert_true(column >= 0 && column < 49 && row >= 0 && row < 22)
    assert_eq((icon.name, seen.get(icon.tile)), (icon.name, None))
    seen[icon.tile] = icon.name
  }
}
