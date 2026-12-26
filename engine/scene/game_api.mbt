///|
/// High-level game contract for scene-based examples that already model
/// their state as `update + view`.
pub(open) trait SceneGame {
  fn update_game(Self, @core.InputSnapshot) -> Unit
  fn view_game(Self) -> SceneNode
}

///|
fn[T : SceneGame] scene_game_update(
  game : T,
  input : @core.InputSnapshot,
) -> Unit {
  game.update_game(input)
}

///|
fn[T : SceneGame] scene_game_view(game : T) -> SceneNode {
  game.view_game()
}

///|
pub fn[T : SceneGame] run_game(
  game : T,
  on_frame? : (
    Array[@gfx.DrawTrianglesCommand],
    @gfx.ImageHandle,
    @gfx.ShaderHandle,
    Double,
    Double,
  ) -> Unit,
  snapshot_state? : () -> String,
  apply_viewport? : (Int32, Int32) -> Unit,
  audio_ctx? : @audio.MixerAudioContext,
  updates_per_second? : Int32,
  width~ : Int32 = 320,
  height~ : Int32 = 240,
  title~ : String = "kagura",
  canvas~ : String = "#app",
  on_error? : (@engine.RunFailure) -> Unit,
) -> Unit {
  run(
    view=fn() { scene_game_view(game) },
    update=fn(input) { scene_game_update(game, input) },
    on_frame?,
    snapshot_state?,
    apply_viewport?,
    audio_ctx?,
    updates_per_second?,
    width~,
    height~,
    title~,
    canvas~,
    on_error?,
  )
}
