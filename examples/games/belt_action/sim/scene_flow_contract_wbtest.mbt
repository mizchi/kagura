///|
test "undeclared scene transitions preserve the actual game state" {
  let g = new_game()
  assert_true(
    try {
      g.mode.change(Lost)
      false
    } catch {
      _ => true
    },
  )
  assert_eq(g.mode.id(), "title")
}
