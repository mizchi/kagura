///|
impl @scene.SceneGame for Game with fn update_game(self, input) {
  self.update(input)
}

///|
impl @scene.SceneGame for Game with fn view_game(self) {
  self.view()
}

///|
fn main {
  let game = Game::new()
  @scene.run_game(
    game,
    updates_per_second=60,
    width=screen_w,
    height=screen_h,
    title="Scene Demo",
    canvas="#app",
  )
}
