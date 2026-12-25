///|
test "undeclared scene transitions preserve the actual game state" {
  let g = new_game()
  assert_true(
    try {
      g.phase.change(Won)
      false
    } catch {
      _ => true
    },
  )
  assert_eq(g.phase.id(), "ready")
}
