///|
/// The moment the ship sails into the last section.
fn harbor() -> ShipGame raise {
  let game = ShipGame::new(1)
  game.jump("harbor")
  game.click("sail")
  game
}

///|
test "the scene of the flagship can be watched or skipped at any time" {
  @testing.watch(harbor, game => game.cutscenes)
}

///|
test "the flagship is in place when its lesson is shown, even after a skip" {
  for steps in [1, 60, 170, 230] {
    let game = harbor()
    @testing.wait(game, 1)
    assert_eq(game.away, 1.0)
    @testing.wait(game, steps)
    game.cutscenes.director.skip()
    @testing.wait(game, 1)
    assert_eq(game.away, 0.0)
    assert_true(game.screen.current() is Teach)
    check_text(game)
    game.click("ready")
    guard! game.voyage.battle is Some(battle)
    assert_eq(battle.foe.kind, Flagship)
    // The battle still waits for a target.
    assert_eq(battle.clock, 0)
    game.click(foe_id(Shield))
    game.wait(30)
    assert_true(battle.clock > 0)
  }
}
