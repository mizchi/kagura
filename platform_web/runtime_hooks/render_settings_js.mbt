///|
/// `kagura-gfx.js` reads these. They are not kept on the GPU state, which may
/// not exist yet.
extern "js" fn js_set_render_setting(
  kind : String,
  id : Int32,
  value : String,
) -> Unit =
  #| (kind, id, value) => {
  #|   const settings = globalThis.__kaguraRenderSettings ??= {};
  #|   (settings[kind] ??= new Map()).set(id, JSON.parse(value));
  #| }

///|
fn publish_render_target_format(
  image_id : Int32,
  format : @services.RenderTargetFormat,
) -> Unit {
  let name = match format {
    Rgba8Unorm => "rgba8unorm"
    Rgba16Float => "rgba16float"
  }
  js_set_render_setting("formats", image_id, "\"\{name}\"")
}

///|
fn publish_render_target_msaa(image_id : Int32, enabled : Bool) -> Unit {
  js_set_render_setting("samples", image_id, if enabled { "4" } else { "1" })
}

///|
fn publish_source_image_smoothing(image_id : Int32, enabled : Bool) -> Unit {
  let name = if enabled { "linear" } else { "nearest" }
  js_set_render_setting("filters", image_id, "\"\{name}\"")
}

///|
fn publish_shader_raster_state(
  shader_id : Int32,
  state : @services.RasterState,
) -> Unit {
  let fields = []
  if state.cull is Some(cull) {
    let name = match cull {
      CullNone => "none"
      CullFront => "front"
      CullBack => "back"
    }
    fields.push("\"cullMode\":\"\{name}\"")
  }
  if state.depth_compare is Some(compare) {
    let name = match compare {
      Less => "less"
      LessEqual => "less-equal"
      Always => "always"
    }
    fields.push("\"depthCompare\":\"\{name}\"")
  }
  if state.depth_write is Some(write) {
    fields.push("\"depthWriteEnabled\":\{write}")
  }
  js_set_render_setting("rasters", shader_id, "{\{fields.join(",")}}")
}
