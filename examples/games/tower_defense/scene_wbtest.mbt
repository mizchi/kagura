///|
/// The last wave, at the moment the general is met.
fn meeting() -> TowerDefense raise {
  let game = TowerDefense::new()
  game.jump("general")
  for _ in 0..<900 {
    if game.cutscenes.is_playing() {
      return game
    }
    @testing.wait(game, 1)
  }
  fail("the general never came")
}

///|
test "the scene of the general can be watched or skipped at any time" {
  @testing.watch(meeting, game => game.cutscenes)
}

///|
test "the battle stands still while the general is introduced, once a game" {
  let game = meeting()
  guard! game.arriving() is Some(general)
  let walked = general.walked
  @testing.wait(game, 60)
  assert_true(game.cutscenes.is_playing())
  assert_eq(general.walked, walked)
  game.cutscenes.director.skip()
  @testing.wait(game, 60)
  assert_false(game.cutscenes.is_playing())
  assert_true(general.walked > walked)
  // A retry is a new game, so he is introduced again.
  assert_true(game.met)
  game.restart()
  assert_false(game.met)
}
