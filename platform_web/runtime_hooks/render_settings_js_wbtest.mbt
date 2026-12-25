///|
extern "js" fn test_render_setting(kind : String, id : Int32) -> String =
  #| (kind, id) => JSON.stringify(globalThis.__kaguraRenderSettings[kind].get(id))

///|
test "render settings reach the browser renderer" {
  set_render_target_format(9001, Rgba16Float)
  set_render_target_msaa(9001, true)
  set_shader_raster_state(9002, cull=CullFront, depth_compare=LessEqual)
  set_shader_raster_state(9003, depth_write=false)
  set_source_image_smoothing(9004, true)
  assert_eq(test_render_setting("filters", 9004), "\"linear\"")
  assert_eq(test_render_setting("formats", 9001), "\"rgba16float\"")
  assert_eq(test_render_setting("samples", 9001), "4")
  assert_eq(
    test_render_setting("rasters", 9002),
    "{\"cullMode\":\"front\",\"depthCompare\":\"less-equal\"}",
  )
  assert_eq(
    test_render_setting("rasters", 9003),
    "{\"depthWriteEnabled\":false}",
  )
  set_render_target_msaa(9001, false)
  assert_eq(test_render_setting("samples", 9001), "1")
}
