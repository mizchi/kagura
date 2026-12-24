///|
/// A game held still between ticks, for tools that play it one step at a time.
///
/// The interactive loop runs `update` then `draw` for every displayed frame.
/// This does the same per `step`, so a game that counts its draws behaves as it
/// does on screen. `render` rasterizes what the last draw returned and never
/// draws again: taking a picture cannot change what happens next.
priv struct HeadlessSession {
  update : (@core.InputSnapshot) -> Unit
  draw : (EngineContext) -> Array[@gfx.DrawTrianglesCommand]
  on_frame : (() -> Unit)?
  ctx : EngineContext
  mut commands : Array[@gfx.DrawTrianglesCommand]
  mut ticks : Int32
}

///|
/// Runs the first frame with no input. No player sees a game before its first
/// update, and many games publish their UI and state only from there.
fn HeadlessSession::new(
  update~ : (@core.InputSnapshot) -> Unit,
  draw~ : (EngineContext) -> Array[@gfx.DrawTrianglesCommand],
  on_frame? : () -> Unit,
  width~ : Int32,
  height~ : Int32,
) -> HeadlessSession {
  let session = {
    update,
    draw,
    on_frame,
    ctx: headless_context(width, height),
    commands: [],
    ticks: 0,
  }
  session.step(headless_input_snapshot(default_headless_input()))
  session
}

///|
/// Updates executed so far.
fn HeadlessSession::ticks(self : HeadlessSession) -> Int32 {
  self.ticks
}

///|
/// Run one update with this input, then draw.
fn HeadlessSession::step(
  self : HeadlessSession,
  input : @core.InputSnapshot,
) -> Unit {
  (self.update)(input)
  self.ticks += 1
  if self.on_frame is Some(callback) {
    callback()
  }
  self.commands = (self.draw)(self.ctx)
}

///|
/// Rasterize the last draw on the CPU. See `render_headless_frame` for what it
/// leaves out.
fn HeadlessSession::render(
  self : HeadlessSession,
  textures~ : Array[HeadlessTexture] = [],
) -> HeadlessFrame {
  rasterize_headless_frame(
    self.commands,
    width=self.ctx.screen_w,
    height=self.ctx.screen_h,
    frames=self.ticks,
    textures~,
  )
}
