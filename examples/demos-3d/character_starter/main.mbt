///|
impl @engine.EngineGame for Game with fn update_game(self, input) {
  self.update(input)
}

///|
impl @engine.EngineGame for Game with fn draw_game(self, ctx) {
  self.draw(ctx)
}

///|
fn main {
  @web_hooks.install("#app")
  let game = Game::new()
  game.load()
  @inspection.publish_state(() => game.report())
  @engine.run_game(
    game,
    width=960,
    height=600,
    title="Character Starter",
    canvas="#app",
  )
}
