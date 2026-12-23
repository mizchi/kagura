///|
fn main {
  // A hidden window; it still needs a display.
  if !@native_hooks.initialize_headless_context(320, 240) {
    println("Failed to open a hidden window")
    return
  }
  let triangle = @gfx.new_draw_triangles_command(
    @gfx.new_image_handle(0, 320, 240),
    @gfx.new_shader_handle(1, @gfx.default_builtin_shader_source()),
    [],
    0,
    0,
    0,
    Alpha,
    [0.0, 0.5, -0.5, -0.5, 0.5, -0.5],
    [0, 1, 2],
    [],
    [255, 0, 0, 255],
    vertex_stride_hint=4,
  )
  if @native_hooks.render_frame_from_commands([triangle], 0.8, 0.2, 0.1, 1.0) &&
    @wgpu_native.save_screenshot("screenshot.bmp") {
    println("Saved screenshot.bmp (320x240)")
  } else {
    println("Failed to save screenshot")
  }
  @native_hooks.shutdown_context()
}
