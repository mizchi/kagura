///|
/// How a renderer draws into an image or runs a shader, for renderers that
/// support it. Settings stay until they are set again and may come before there
/// is a window.
#derive(Eq, Debug)
pub(all) enum RenderTargetFormat {
  Rgba8Unorm
  /// Keeps values above 1.0 and small steps, for HDR lighting.
  Rgba16Float
}

///|
/// Which triangles to leave out. Front faces are counterclockwise on screen.
#derive(Eq, Debug)
pub(all) enum CullMode {
  CullNone
  CullFront
  CullBack
}

///|
/// Which pixels to draw, compared to the depth already there.
#derive(Eq, Debug)
pub(all) enum DepthCompare {
  Less
  LessEqual
  Always
}

///|
/// `None` keeps what the renderer does by default. The depth fields only apply
/// to 3D vertices.
#derive(Eq, Debug)
pub(all) struct RasterState {
  cull : CullMode?
  depth_compare : DepthCompare?
  depth_write : Bool?
}

///|
let render_target_formats : Map[Int32, RenderTargetFormat] = Map([])

///|
let render_target_msaa : Map[Int32, Bool] = Map([])

///|
let smooth_images : Map[Int32, Bool] = Map([])

///|
let shader_raster_states : Map[Int32, RasterState] = Map([])

///|
/// The screen has id 0 and keeps its own format and one sample per pixel.
pub fn set_render_target_format(
  image_id : Int32,
  format : RenderTargetFormat,
) -> Unit {
  guard image_id > 0 else { abort("a render target needs a positive image id") }
  render_target_formats[image_id] = format
}

///|
/// Draw into the image with four samples per pixel to smooth edges. Shaders
/// that read the image get the average.
pub fn set_render_target_msaa(image_id : Int32, enabled : Bool) -> Unit {
  guard image_id > 0 else { abort("a render target needs a positive image id") }
  render_target_msaa[image_id] = enabled
}

///|
/// Blend neighboring pixels of a source image when it is drawn larger or
/// smaller than it is, instead of repeating the nearest one. For painted
/// pictures; pixel art and glyphs stay sharp without it. Set it before the
/// image is registered.
pub fn set_image_smoothing(image_id : Int32, enabled : Bool) -> Unit {
  guard image_id > 0 else { abort("an image needs a positive id") }
  smooth_images[image_id] = enabled
}

///|
/// Replaces what was set for the shader before.
pub fn set_shader_raster_state(
  shader_id : Int32,
  cull? : CullMode,
  depth_compare? : DepthCompare,
  depth_write? : Bool,
) -> Unit {
  guard shader_id > 0 else { abort("a shader needs a positive id") }
  shader_raster_states[shader_id] = { cull, depth_compare, depth_write, }
}

///|
pub fn render_target_format(image_id : Int32) -> RenderTargetFormat {
  render_target_formats.get(image_id).unwrap_or(Rgba8Unorm)
}

///|
pub fn is_render_target_msaa(image_id : Int32) -> Bool {
  render_target_msaa.get(image_id).unwrap_or(false)
}

///|
pub fn is_image_smooth(image_id : Int32) -> Bool {
  smooth_images.get(image_id).unwrap_or(false)
}

///|
pub fn shader_raster_state(shader_id : Int32) -> RasterState? {
  shader_raster_states.get(shader_id)
}
