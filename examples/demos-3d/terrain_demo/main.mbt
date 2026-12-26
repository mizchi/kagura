///|
impl @engine.EngineGame for AppState with fn update_game(self, input) {
  self.update(input)
}

///|
impl @engine.EngineGame for AppState with fn draw_game(self, ctx) {
  self.draw(ctx)
}

///|
fn main {
  let state = AppState::new()
  @engine.run_game(
    state,
    updates_per_second=60,
    width=screen_w,
    height=screen_h,
    title="Terrain Demo — BSP Dungeon + Instanced Enemies + Scene Transitions",
    canvas="#app",
  )
}
