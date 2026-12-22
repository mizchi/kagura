///|
let web_canvas_selector : Ref[String] = Ref("#app")

///|
let web_hooks_installed : Ref[Bool] = Ref(false)

///|
fn bridge_web_poll(active : Bool) -> Unit {
  if active && web_hooks_installed.val {
    js_ensure_window_state(web_canvas_selector.val)
  }
}

///|
fn bridge_web_should_close() -> Bool {
  js_should_close_state()
}

///|
fn bridge_web_outside_size(width : Int32, height : Int32) -> @core.OutsideSize {
  let _ = sync_surface_info(width, height)
  @core.new_outside_size(
    js_surface_width(width).to_double(),
    js_surface_height(height).to_double(),
  )
}

///|
fn bridge_web_current_surface(
  _canvas_selector : String,
  options : @platform.WindowOptions,
) -> @gfx.SurfaceToken {
  let _ = sync_surface_info(options.width, options.height)
  let width = js_surface_width(options.width)
  let height = js_surface_height(options.height)
  let dpr = js_surface_dpr()
  let id = js_surface_id()
  @gfx.create_webgpu_surface_token(id, width, height, dpr)
}

///|
pub fn install(canvas_selector : String) -> Unit {
  let already_installed = web_hooks_installed.val
  web_canvas_selector.val = canvas_selector
  web_hooks_installed.val = true
  if !already_installed {
    clear_source_image_cache()
    clear_synced_source_generations()
    clear_gpu_texture_dirty()
    js_release_webgpu_resources()
  }
  js_ensure_window_state(canvas_selector)
  js_set_should_close(false)
  let _ = js_set_vsync_enabled(true)
  @platform_web.install(
    @platform.new_web_canvas_hooks(
      bridge_web_try_initialize,
      bridge_web_poll,
      bridge_web_should_close,
      bridge_web_outside_size,
      bridge_web_current_surface,
      bridge_web_capture_input,
      bridge_web_set_fullscreen,
      bridge_web_is_fullscreen,
      bridge_web_set_cursor_mode,
      bridge_web_cursor_mode,
      bridge_web_set_device_scale_factor,
      bridge_web_device_scale_factor,
      bridge_web_set_vsync_enabled,
      bridge_web_is_vsync_enabled,
      bridge_web_close_window,
      bridge_web_request_attention,
      fn(_s, _a, _e) { () },
      fn(_s, _a) { false },
      fn(_s, _a, c) { c },
      fn(_s, _a, c) { c },
    ),
  )
  @gfx.set_web_graphics_hooks(
    @gfx.new_web_graphics_hooks(
      bridge_web_gfx_try_initialize, bridge_web_gfx_on_begin, bridge_web_gfx_on_end,
      bridge_web_gfx_on_draw, bridge_web_gfx_on_resize,
    ),
  )
  @text.set_font_load_hooks(@text.new_font_load_hooks(bridge_load_font_data))
  @audio.set_audio_output_hooks(
    @audio.new_audio_output_hooks_full(
      bridge_audio_try_initialize, bridge_audio_write_frames, bridge_audio_suspend,
      bridge_audio_resume, bridge_audio_close, js_audio_output_latency,
    ),
  )
}

///|
pub fn uninstall() -> Unit {
  web_hooks_installed.val = false
  clear_pointer_inputs()
  clear_source_image_cache()
  clear_synced_source_generations()
  clear_gpu_texture_dirty()
  js_ensure_window_state(web_canvas_selector.val)
  js_release_webgpu_resources()
  js_clear_gpu_error()
  js_set_should_close(false)
  @gfx.reset_web_graphics_hooks()
  @platform_web.uninstall()
  @text.reset_font_load_hooks()
  @audio.reset_audio_output_hooks()
}

///|
pub fn is_ready() -> Bool {
  web_hooks_installed.val
}

///|
pub fn shutdown() -> Unit {
  uninstall()
}

///|
extern "js" fn js_request_animation_frame(f : () -> Unit) -> Unit =
  #| (f) => { requestAnimationFrame(f); }

///|
pub fn request_animation_frame(f : () -> Unit) -> Unit {
  js_request_animation_frame(f)
}

///|
fn init {
  @host_services.install()
  @engine.set_lifecycle_hooks(
    {
      on_start: fn(canvas, _title) { install(canvas) },
      on_stop: fn() { shutdown() },
    },
    readiness=web_startup_readiness,
  )
}

///|
extern "js" fn js_startup_status() -> String =
  #| () => {
  #|   const state = globalThis.__kaguraWebRuntime;
  #|   const gpu = state?.webgpu;
  #|   if (gpu?.lastError) return gpu.lastError;
  #|   if (gpu?.device) return "ready";
  #|   if (gpu?.pending) return "pending";
  #|   if (!state?.canvas) return "Canvas is unavailable";
  #|   return "WebGPU is unavailable";
  #| }

///|
fn web_startup_readiness() -> @engine.StartupReadiness {
  match js_startup_status() {
    "ready" => @engine.Ready
    "pending" => @engine.Pending
    message => @engine.Unavailable(message)
  }
}

///|
extern "js" fn js_clear_gpu_error() -> Unit =
  #| () => { const gpu = globalThis.__kaguraWebRuntime?.webgpu; if (gpu) gpu.lastError = ""; }
