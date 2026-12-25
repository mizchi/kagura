///|
test "undeclared scene transitions preserve the actual game state" {
  let g = SurvivorState::new()
  assert_true(
    try {
      g.screen.change(LevelUp)
      false
    } catch {
      _ => true
    },
  )
  assert_eq(g.screen.id(), "title")
}
