///|
/// The step onto the light.
fn arrived() -> Rogue raise {
  let game = Rogue::new(seed=1)
  game.jump("light")
  game.click("stairs")
  for _ in 0..<60 {
    if game.cutscenes.is_playing() {
      return game
    }
    @testing.wait(game, 1)
  }
  fail("the light was not reached")
}

///|
/// Turn the pages of a scene until it is over.
fn Rogue::watch(self : Rogue) -> Unit raise {
  for _ in 0..<200 {
    if !self.cutscenes.is_playing() {
      return
    }
    if @testing.offers(self, "line") {
      self.click("line")
    }
    @testing.wait(self, 20)
  }
  fail("the scene does not end")
}

///|
test "the scene of the light can be watched or skipped at any time" {
  @testing.watch(arrived, game => game.cutscenes)
}

///|
test "the light spreads over the whole floor, and the result follows at once" {
  let game = arrived()
  game.watch()
  assert_true(game.screen.current() is Over)
  assert_eq(game.glow, 1.0)
  // As far as the board shows, also where no torch reached.
  let dark = game.world.at + 12
  assert_false(game.world.lit[dark])
  assert_eq(game.shade_of(dark), 0)
  game.click("retry")
  assert_eq(game.glow, 0.0)
}
