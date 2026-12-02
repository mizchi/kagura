///|
/// Frame profiler data. Collect timing in update/draw and pass to `build_profiler_hud`.
#derive(Debug)
pub(all) struct FrameProfile {
  fps : Double
  frame_time_ms : Double
  update_ms : Double
  draw_ms : Double
  gpu_frame_ms : Double
  draw_calls : Int32
  vertex_count : Int32
  asset_inflight : Int32
}

///|
pub impl Show for FrameProfile with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub fn default_frame_profile() -> FrameProfile {
  {
    fps: 0.0,
    frame_time_ms: 0.0,
    update_ms: 0.0,
    draw_ms: 0.0,
    gpu_frame_ms: 0.0,
    draw_calls: 0,
    vertex_count: 0,
    asset_inflight: 0,
  }
}

///|
/// Build a profiler HUD overlay in the top-right corner.
/// Uses dot-matrix glyphs — no font dependency.
pub fn build_profiler_hud(
  cmds : Array[@gfx.DrawTrianglesCommand],
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  profile : FrameProfile,
  screen_w : Double,
  screen_h : Double,
) -> Unit {
  let frame = RenderFrame2D::new(
    dst~,
    shader~,
    screen_w=screen_w.to_int(),
    screen_h=screen_h.to_int(),
  )
  let x = screen_w - 80.0
  let text_color = color_from_hex_alpha(0x00FF00, 0.9)
  append_rect_fill(
    cmds,
    frame,
    RectFill2D::new(
      x=screen_w - 160.0,
      y=0.0,
      w=160.0,
      h=176.0,
      color=color_from_hex_alpha(0x000000, 0.5),
    ),
  )
  let mut y = 18.0
  fn row(label : Array[Int32], value : Int32, color : @gfx.Color) -> Unit {
    append_dot_text(
      cmds,
      frame,
      DotText2D::new(chars=label, cx=x - 30.0, cy=y, color=text_color),
    )
    append_number(
      cmds,
      frame,
      Number2D::new(number=value, cx=x + 20.0, cy=y, color~),
    )
    y += 20.0
  }
  let fps = profile.fps.to_int()
  row(
    [70, 80, 83],
    fps,
    if fps < 30 {
      color_from_hex_alpha(0xFFFF00, 0.9)
    } else {
      text_color
    },
  )
  row([70, 84], profile.frame_time_ms.to_int(), text_color)
  row([85, 80], profile.update_ms.to_int(), text_color)
  row([68, 82], profile.draw_ms.to_int(), text_color)
  row([71, 80], profile.gpu_frame_ms.to_int(), text_color)
  row([68, 67], profile.draw_calls, text_color)
  row([86, 84], profile.vertex_count, text_color)
  row([65, 83], profile.asset_inflight, text_color)
}

///|
pub extend FrameProfile with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend FrameProfile with Show::{to_string, output}
