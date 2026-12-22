///|
test "the guide and both outcomes return to the court" {
  let f = @scene_flow.Flow::from_definition(definition())
  for event in ["pause", "resume", "lose", "retry", "win", "retry"] {
    assert_true(f.commit(f.send(event)))
  }
  assert_eq(f.current(), "duel")
}
