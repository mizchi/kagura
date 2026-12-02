///|
pub type FrameProfile = @renderer2d.FrameProfile

///|
pub fn default_frame_profile() -> FrameProfile {
  @renderer2d.default_frame_profile()
}

///|
pub fn build_profiler_hud(
  cmds : Array[@gfx.DrawTrianglesCommand],
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  profile : FrameProfile,
  screen_w : Double,
  screen_h : Double,
) -> Unit {
  @renderer2d.build_profiler_hud(cmds, dst, shader, profile, screen_w, screen_h)
}
