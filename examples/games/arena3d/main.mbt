///|
impl @engine.EngineGame for GameState with fn update_game(self, input) {
  self.update(input)
}

///|
impl @engine.EngineGame for GameState with fn draw_game(self, ctx) {
  self.draw(ctx)
}

///|
fn main {
  let state = GameState::new()
  state.load_editor_scene()
  state.load_characters()
  @engine.run_game(
    state,
    audio_ctx=state.audio_ctx,
    updates_per_second=60,
    width=screen_w,
    height=screen_h,
    title="Arena 3D",
    canvas="#app",
  )
}
