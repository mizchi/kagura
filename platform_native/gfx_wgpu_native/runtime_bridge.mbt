///|
/// The window and its renderer, shared by the platform and the graphics hooks.
priv struct RuntimeContext {
  window : @glfw.GLFWwindow
  renderer : Renderer
}

///|
let runtime_context : Ref[RuntimeContext?] = Ref(None)

///|
/// Kept apart from the context: games register images before there is a window.
let runtime_images : Images = Images::new()

///|
let runtime_static_geometry : StaticGeometry = StaticGeometry::new()

///|
let runtime_clear_color : Ref[@gfx.Color] = Ref(
  @gfx.new_color(0.0, 0.0, 0.0, 1.0),
)

///|
let runtime_clear_enabled : Ref[Bool] = Ref(true)

///|
let runtime_vsync_enabled : Ref[Bool] = Ref(true)

///|
let runtime_device_scale_override : Ref[Double] = Ref(0.0)

///|
let last_reported_failure : Ref[String] = Ref("")

///|
/// Frames repeat, so the same failure is only printed once in a row.
fn report_failure(what : String, error : Error) -> Unit {
  let message = "native_runtime_hooks: \{what}: \{error}"
  if last_reported_failure.val != message {
    last_reported_failure.val = message
    println(message)
  }
}

///|
pub fn clamp_runtime_render_size(
  width : Int32,
  height : Int32,
) -> (Int32, Int32) {
  (@cmp.maximum(width, 1), @cmp.maximum(height, 1))
}

///|
fn resize_surface(ctx : RuntimeContext, size : (Int32, Int32)) -> Unit raise {
  if (ctx.renderer.width, ctx.renderer.height) != size {
    ctx.renderer.resize(size.0, size.1)
  }
}

///|
pub fn has_runtime_context() -> Bool {
  runtime_context.val is Some(_)
}

///|
fn start_runtime(
  width : Int32,
  height : Int32,
  srgb : Bool,
  create_window : (Int32, Int32) -> @glfw.GLFWwindow,
) -> Bool {
  if has_runtime_context() {
    return true
  }
  if !@glfw.glfw_init() {
    println("native_runtime_hooks: GLFW found no display")
    return false
  }
  let (width, height) = clamp_runtime_render_size(width, height)
  let window = create_window(width, height)
  if window_is_missing(window) {
    println("native_runtime_hooks: GLFW could not create a window")
    @glfw.terminate()
    return false
  }
  let renderer = Renderer::new(
    window,
    width,
    height,
    runtime_images,
    runtime_static_geometry,
    srgb~,
    vsync=runtime_vsync_enabled.val,
  ) catch {
    error => {
      report_failure("the renderer could not start", error)
      @glfw.destroy_window(window)
      @glfw.terminate()
      return false
    }
  }
  watch_presses(window)
  runtime_context.val = Some({ window, renderer, })
  true
}

///|
/// Open the window unless there already is one. False when there is no display
/// or no usable GPU driver.
pub fn ensure_runtime_context(
  width : Int32,
  height : Int32,
  title : String,
) -> Bool {
  start_runtime(width, height, false, (w, h) => @glfw.create_window(w, h, title))
}

///|
/// The same with a hidden window. It still needs a display. `srgb` prefers the
/// surface format used where no other is available, to test that path.
pub fn ensure_headless_runtime_context(
  width : Int32,
  height : Int32,
  srgb~ : Bool = false,
) -> Bool {
  start_runtime(width, height, srgb, @glfw.create_hidden_window)
}

///|
pub fn runtime_poll_events() -> Unit {
  match runtime_context.val {
    Some(_) => @glfw.poll_events()
    None => ()
  }
}

///|
pub fn runtime_should_close() -> Bool {
  match runtime_context.val {
    Some(ctx) => @glfw.window_should_close(ctx.window)
    None => false
  }
}

///|
pub fn runtime_window_size(
  fallback_width : Int32,
  fallback_height : Int32,
) -> (Int32, Int32) {
  match runtime_context.val {
    Some(ctx) => {
      let size = @glfw.get_window_size(ctx.window)
      (size.width, size.height)
    }
    None => (fallback_width, fallback_height)
  }
}

///|
#borrow(window)
extern "C" fn set_window_size(
  window : @glfw.GLFWwindow,
  width : Int32,
  height : Int32,
) = "glfwSetWindowSize"

///|
/// Ask for another window size. The window system may apply it later.
pub fn runtime_set_window_size(width : Int32, height : Int32) -> Unit {
  if runtime_context.val is Some(ctx) {
    set_window_size(ctx.window, width, height)
  }
}

///|
/// Match the surface to a size. Frames that follow the window do it by
/// themselves.
pub fn runtime_resize_surface(width : Int32, height : Int32) -> (Int32, Int32) {
  let size = clamp_runtime_render_size(width, height)
  if runtime_context.val is Some(ctx) {
    resize_surface(ctx, size) catch {
      error => report_failure("the surface could not be resized", error)
    }
  }
  size
}

///|
pub fn runtime_set_fullscreen(enabled : Bool) -> Bool {
  match runtime_context.val {
    Some(ctx) => @glfw.set_fullscreen(ctx.window, enabled)
    None => enabled
  }
}

///|
pub fn runtime_is_fullscreen() -> Bool {
  match runtime_context.val {
    Some(ctx) => @glfw.is_fullscreen(ctx.window)
    None => false
  }
}

///|
pub fn runtime_set_cursor_mode(mode : Int32) -> Int32 {
  let safe_mode = if mode < 0 || mode > 2 { 0 } else { mode }
  match runtime_context.val {
    Some(ctx) => @glfw.set_cursor_mode(ctx.window, safe_mode)
    None => safe_mode
  }
}

///|
pub fn runtime_cursor_mode() -> Int32 {
  match runtime_context.val {
    Some(ctx) => @glfw.get_cursor_mode(ctx.window)
    None => 0
  }
}

///|
pub fn runtime_cursor_x() -> Double {
  match runtime_context.val {
    Some(ctx) => @glfw.get_cursor_x(ctx.window)
    None => 0.0
  }
}

///|
pub fn runtime_cursor_y() -> Double {
  match runtime_context.val {
    Some(ctx) => @glfw.get_cursor_y(ctx.window)
    None => 0.0
  }
}

///|
pub fn runtime_take_wheel_x() -> Double {
  match runtime_context.val {
    Some(ctx) => @glfw.take_scroll_x(ctx.window)
    None => 0.0
  }
}

///|
pub fn runtime_take_wheel_y() -> Double {
  match runtime_context.val {
    Some(ctx) => @glfw.take_scroll_y(ctx.window)
    None => 0.0
  }
}

///|
pub fn runtime_pressed_key_count() -> Int32 {
  match runtime_context.val {
    Some(ctx) => @glfw.pressed_key_count(ctx.window)
    None => 0
  }
}

///|
pub fn runtime_pressed_key_at(index : Int32) -> Int32 {
  if index < 0 {
    -1
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.pressed_key_at(ctx.window, index)
      None => -1
    }
  }
}

///|
pub fn runtime_pressed_mouse_button_count() -> Int32 {
  match runtime_context.val {
    Some(ctx) => @glfw.pressed_mouse_button_count(ctx.window)
    None => 0
  }
}

///|
pub fn runtime_pressed_mouse_button_at(index : Int32) -> Int32 {
  if index < 0 {
    -1
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.pressed_mouse_button_at(ctx.window, index)
      None => -1
    }
  }
}

///|
#borrow(window)
extern "C" fn watch_presses(window : @glfw.GLFWwindow) = "kagura_watch_presses"

///|
extern "C" fn take_key(first : Int32) -> Int32 = "kagura_take_key"

///|
extern "C" fn take_button(first : Int32) -> Int32 = "kagura_take_button"

///|
fn take_all(take : (Int32) -> Int32) -> Array[Int32] {
  let taken : Array[Int32] = []
  for code = take(0); code >= 0; code = take(code + 1) {
    taken.push(code)
  }
  taken
}

///|
/// The keys that went down since the last call, also those that are up again.
pub fn runtime_take_key_presses() -> Array[Int32] {
  take_all(take_key)
}

///|
/// The same for the mouse buttons.
pub fn runtime_take_mouse_presses() -> Array[Int32] {
  take_all(take_button)
}

///|
pub fn runtime_touch_count() -> Int32 {
  match runtime_context.val {
    Some(ctx) => @glfw.touch_count(ctx.window)
    None => 0
  }
}

///|
pub fn runtime_touch_id_at(index : Int32) -> Int32 {
  if index < 0 {
    -1
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.touch_id_at(ctx.window, index)
      None => -1
    }
  }
}

///|
pub fn runtime_touch_x_at(index : Int32) -> Double {
  if index < 0 {
    0.0
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.touch_x_at(ctx.window, index)
      None => 0.0
    }
  }
}

///|
pub fn runtime_touch_y_at(index : Int32) -> Double {
  if index < 0 {
    0.0
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.touch_y_at(ctx.window, index)
      None => 0.0
    }
  }
}

///|
pub fn runtime_touch_type_at(index : Int32) -> Int32 {
  if index < 0 {
    3 // Unknown
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.touch_type_at(ctx.window, index)
      None => 3 // Unknown
    }
  }
}

///|
pub fn runtime_gamepad_count() -> Int32 {
  match runtime_context.val {
    Some(_) => @glfw.gamepad_count()
    None => 0
  }
}

///|
pub fn runtime_gamepad_id_at(index : Int32) -> Int32 {
  if index < 0 {
    -1
  } else {
    match runtime_context.val {
      Some(_) => @glfw.gamepad_id_at(index)
      None => -1
    }
  }
}

///|
pub fn runtime_gamepad_axis_count(index : Int32) -> Int32 {
  if index < 0 {
    0
  } else {
    match runtime_context.val {
      Some(_) =>
        if @glfw.gamepad_id_at(index) < 0 {
          0
        } else {
          @glfw.gamepad_axis_count(index)
        }
      None => 0
    }
  }
}

///|
pub fn runtime_gamepad_axis_at(
  gamepad_index : Int32,
  axis_index : Int32,
) -> Double {
  if gamepad_index < 0 || axis_index < 0 {
    0.0
  } else {
    match runtime_context.val {
      Some(_) =>
        if @glfw.gamepad_id_at(gamepad_index) < 0 {
          0.0
        } else {
          @glfw.gamepad_axis_at(gamepad_index, axis_index)
        }
      None => 0.0
    }
  }
}

///|
pub fn runtime_gamepad_pressed_button_count(index : Int32) -> Int32 {
  if index < 0 {
    0
  } else {
    match runtime_context.val {
      Some(_) =>
        if @glfw.gamepad_id_at(index) < 0 {
          0
        } else {
          @glfw.gamepad_pressed_button_count(index)
        }
      None => 0
    }
  }
}

///|
pub fn runtime_gamepad_pressed_button_at(
  gamepad_index : Int32,
  button_index : Int32,
) -> Int32 {
  if gamepad_index < 0 || button_index < 0 {
    -1
  } else {
    match runtime_context.val {
      Some(_) =>
        if @glfw.gamepad_id_at(gamepad_index) < 0 {
          -1
        } else {
          @glfw.gamepad_pressed_button_at(gamepad_index, button_index)
        }
      None => -1
    }
  }
}

///|
pub fn runtime_set_device_scale_factor(scale : Double) -> Double {
  runtime_device_scale_override.val = if scale <= 0.0 { 1.0 } else { scale }
  runtime_device_scale_override.val
}

///|
pub fn runtime_device_scale_factor(fallback : Double) -> Double {
  if runtime_device_scale_override.val > 0.0 {
    runtime_device_scale_override.val
  } else {
    match runtime_context.val {
      Some(ctx) => @glfw.get_window_content_scale(ctx.window)
      None => if fallback <= 0.0 { 1.0 } else { fallback }
    }
  }
}

///|
pub fn runtime_set_vsync_enabled(enabled : Bool) -> Bool {
  runtime_vsync_enabled.val = enabled
  if runtime_context.val is Some(ctx) {
    ctx.renderer.set_vsync(enabled) catch {
      error => report_failure("vsync could not be changed", error)
    }
  }
  enabled
}

///|
pub fn runtime_is_vsync_enabled() -> Bool {
  runtime_vsync_enabled.val
}

///|
pub fn runtime_request_close() -> Unit {
  match runtime_context.val {
    Some(ctx) => @glfw.set_window_should_close(ctx.window, true)
    None => ()
  }
}

///|
pub fn runtime_request_attention() -> Unit {
  match runtime_context.val {
    Some(ctx) => @glfw.request_window_attention(ctx.window)
    None => ()
  }
}

///|
/// `texels` holds the 16 channels of a 2x2 image, row by row.
pub fn runtime_register_source_image_palette(
  source_image_id : Int32,
  texels : Array[Int32],
) -> Unit {
  runtime_images.register_palette(source_image_id, texels)
}

///|
pub fn runtime_register_source_image_rgba8(
  source_image_id : Int32,
  width : Int32,
  height : Int32,
  rgba8_channels : Array[Int32],
) -> Unit {
  runtime_images.register(source_image_id, width, height, rgba8_channels)
}

///|
/// Update part of an image. `rgba8_channels` holds the whole image.
pub fn runtime_patch_source_image_rgba8(
  source_image_id : Int32,
  width : Int32,
  height : Int32,
  dirty_x : Int32,
  dirty_y : Int32,
  dirty_width : Int32,
  dirty_height : Int32,
  rgba8_channels : Array[Int32],
) -> Bool {
  runtime_images.patch(
    source_image_id,
    width,
    height,
    { x: dirty_x, y: dirty_y, width: dirty_width, height: dirty_height, },
    rgba8_channels,
  )
}

///|
pub fn runtime_clear_source_image_registry() -> Unit {
  runtime_images.clear()
}

///|
/// Promise that the arrays of a mesh do not change, so that frames can draw it
/// without sending it to the GPU again. Calling it before every draw is fine.
pub fn runtime_register_static_geometry(
  vertices : Array[Double],
  indices : Array[Int32],
) -> Unit {
  runtime_static_geometry.register(vertices, indices)
}

///|
/// Width and height of a registered image.
pub fn runtime_source_image_size(image_id : Int32) -> (Int32, Int32)? {
  runtime_images.find(image_id).map(image => (image.width, image.height))
}

///|
/// How often the image was registered or patched; 0 when it is unknown.
pub fn runtime_source_image_generation(image_id : Int32) -> Int32 {
  runtime_images.find(image_id).map_or(0, image => image.generation)
}

///|
/// The RGBA channels of one pixel of a registered image.
pub fn runtime_source_image_pixel(
  image_id : Int32,
  x : Int32,
  y : Int32,
) -> Array[Int32]? {
  guard runtime_images.find(image_id) is Some(image) &&
    x >= 0 &&
    y >= 0 &&
    x < image.width &&
    y < image.height else {
    return None
  }
  let base = (y * image.width + x) * 4
  Some(Array::makei(4, channel => image.pixels[base + channel].to_int()))
}

///|
/// Without `clear_enabled`, the frame starts with what the last one showed.
pub fn runtime_begin_frame(
  clear_color : @gfx.Color,
  clear_enabled~ : Bool = true,
) -> Unit {
  runtime_clear_color.val = clear_color
  runtime_clear_enabled.val = clear_enabled
  if runtime_context.val is Some(ctx) {
    ctx.renderer.begin()
  }
}

///|
pub fn runtime_record_draw(command : @gfx.DrawTrianglesCommand) -> Unit {
  guard runtime_context.val is Some(ctx) else { return }
  let plan = ctx.renderer.plan
  let before = plan.skipped
  plan.record(command)
  if before == 0 && plan.skipped > 0 {
    println(
      "native_runtime_hooks: a draw command with inconsistent geometry is skipped (shader \{command.shader.id}, \{command.vertex_stride_hint} floats per vertex)",
    )
  }
}

///|
/// Draw and show what was recorded since `runtime_begin_frame`. The surface
/// follows the window unless `follow_window` is false. False when nothing was
/// shown; there are no pixels to read then.
pub fn runtime_present_frame(follow_window~ : Bool = true) -> Bool {
  guard runtime_context.val is Some(ctx) else { return false }
  try {
    if follow_window {
      let size = @glfw.get_window_size(ctx.window)
      resize_surface(ctx, clamp_runtime_render_size(size.width, size.height))
    }
    ctx.renderer.present(
      runtime_clear_color.val,
      clear_enabled=runtime_clear_enabled.val,
    )
    last_reported_failure.val = ""
    true
  } catch {
    error => {
      report_failure("a frame could not be drawn", error)
      false
    }
  }
}

///|
/// RGBA channels of a part of the last frame, clipped to it. The first read of
/// a frame waits for the GPU.
pub fn runtime_read_pixels(
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
) -> Array[Int32]? {
  guard runtime_context.val is Some(ctx) else { return None }
  ctx.renderer.read_pixels(x, y, w, h)
}

///|
/// Wait until the GPU has finished every frame so far, to measure it.
pub fn runtime_wait_for_gpu() -> Unit {
  if runtime_context.val is Some(ctx) {
    ctx.renderer.device.poll(wait=true) |> ignore
  }
}

///|
/// `None` before the first frame.
pub fn runtime_frame_timing() -> FrameTiming? {
  runtime_context.val.bind(ctx => ctx.renderer.timing)
}

///|
/// Commands that could not be drawn since the context was created.
pub fn runtime_skipped_command_count() -> Int32 {
  runtime_context.val.map_or(0, ctx => ctx.renderer.plan.skipped)
}

///|
/// Render pipelines created since the context was created.
pub fn runtime_pipeline_count() -> Int32 {
  guard runtime_context.val is Some({ renderer, .. }) else { return 0 }
  let mut count = renderer.pipelines.length()
  for _, programs in renderer.plan.programs.by_id {
    for program in programs {
      count += program.pipelines.length()
    }
  }
  count
}

///|
/// How often a read had to wait for the GPU since the context was created.
pub fn runtime_readback_wait_count() -> Int32 {
  runtime_context.val.map_or(0, ctx => ctx.renderer.readback_waits)
}

///|
/// Name of the GPU in use.
pub fn runtime_adapter_name() -> String? {
  runtime_context.val.map(ctx => ctx.renderer.adapter.info_device())
}

///|
/// Whether the surface stores sRGB-encoded colors. Frames are then drawn into a
/// texture first, so that they look the same.
pub fn runtime_surface_is_srgb() -> Bool {
  runtime_context.val is Some(ctx) && is_srgb(ctx.renderer.format)
}

///|
/// Load font binary data from a file path. Returns Array[Int] of byte values, or None on failure.
pub fn runtime_load_font_data(path : String) -> Array[Int32]? {
  let size = load_font_file(path)
  if size <= 0 {
    return None
  }
  let data : Array[Int32] = Array::make(size, 0)
  for i in 0..<size {
    data[i] = font_file_byte_at(i)
  }
  font_file_release()
  Some(data)
}

///|
/// Close the window and forget the registered images.
pub fn shutdown_runtime_context() -> Unit {
  guard runtime_context.val is Some(ctx) else { return }
  runtime_context.val = None
  runtime_device_scale_override.val = 0.0
  runtime_images.clear()
  ctx.renderer.release()
  @glfw.destroy_window(ctx.window)
  @glfw.terminate()
}
