///|
/// Choose the texture format of an image that commands draw into. Works in the
/// browser and on native, also before the renderer has started.
pub fn set_render_target_format(
  image_id : Int32,
  format : @services.RenderTargetFormat,
) -> Unit {
  @services.set_render_target_format(image_id, format)
  publish_render_target_format(image_id, format)
}

///|
/// Draw into an image with four samples per pixel to smooth edges.
pub fn set_render_target_msaa(image_id : Int32, enabled : Bool) -> Unit {
  @services.set_render_target_msaa(image_id, enabled)
  publish_render_target_msaa(image_id, enabled)
}

///|
/// Blend neighboring pixels of a source image when it is drawn larger or
/// smaller than it is, instead of repeating the nearest one. For painted
/// pictures; pixel art and glyphs stay sharp without it. Set it before the
/// image is registered.
pub fn set_source_image_smoothing(image_id : Int32, enabled : Bool) -> Unit {
  @services.set_image_smoothing(image_id, enabled)
  publish_source_image_smoothing(image_id, enabled)
}

///|
/// Change culling and depth for the commands of a shader. What is left out
/// keeps the default: 3D draws front faces that are nearer than what is there.
pub fn set_shader_raster_state(
  shader_id : Int32,
  cull? : @services.CullMode,
  depth_compare? : @services.DepthCompare,
  depth_write? : Bool,
) -> Unit {
  @services.set_shader_raster_state(
    shader_id,
    cull?,
    depth_compare?,
    depth_write?,
  )
  publish_shader_raster_state(shader_id, { cull, depth_compare, depth_write, })
}
