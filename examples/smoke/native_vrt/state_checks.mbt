///|
/// Checks of clips, frames that start from the last one, and the settings in
/// `@services` for render targets and shaders.

///|
/// The command with other regions, each `x, y, w, h, index_count`.
fn clipped(
  command : @gfx.DrawTrianglesCommand,
  regions : Array[(Int32, Int32, Int32, Int32, Int32)],
  index_offset~ : Int32 = 0,
) -> @gfx.DrawTrianglesCommand {
  {
    ..command,
    index_offset,
    dst_regions: regions.map(region => {
      let (x, y, w, h, count) = region
      @gfx.new_dst_region(x, y, w, h, count)
    }),
  }
}

///|
/// One command with two regions, others with the same state around it, regions
/// that reach over the edge or lie outside, and a command that starts later in
/// its indices. The rasterizer takes regions as pixels, so the frame has to
/// have the size of the grid.
fn check_clipped_2d() -> Unit raise {
  let full = (0, 0, grid_width, grid_height, 6)
  let all = quad(0.0, 0.0, 320.0, 240.0, [255, 0, 0, 128])
  let commands = [
    clipped(quad(0.0, 0.0, 320.0, 240.0, [0, 0, 80, 255]), [
      (-20, 60, 100, 60, 6),
    ]),
    clipped(all, [(10, 20, 60, 40, 3), (40, 30, 90, 50, 3)]),
    clipped(quad(150.0, 20.0, 40.0, 40.0, white), [full]),
    clipped(quad(200.0, 20.0, 80.0, 80.0, white), [(220, 30, 30, 30, 6)]),
    clipped(
      quad(10.0, 140.0, 61.0, 44.0, [0, 255, 0, 255]),
      [(10, 140, 60, 40, 3)],
      index_offset=3,
    ),
    clipped(all, [(290, 200, 100, 100, 6)]),
    clipped(all, [(400, 0, 50, 50, 6)]),
    clipped(all, [(100, 100, 0, 0, 6)]),
    quad(100.0, 180.0, 40.0, 40.0, white),
  ]
  render(commands)
  if frame_size.val == (grid_width, grid_height) {
    expect_frame(commands)
  }
  expect_color(230, 40, [255, 255, 255, 255])
  expect_color(210, 40, background)
  expect_color(260, 40, background)
  expect_color(110, 110, background)
  expect_color(120, 200, [255, 255, 255, 255])
}

///|
/// The same for shaders, registered meshes and textures of another size. A last
/// command that is clipped away still says what the screen is.
fn check_clipped_mesh() -> Unit raise {
  let vertices = mesh_vertices(0.0, 0.0, 320.0, 240.0, 0.5)
  let kept = mesh_vertices(0.0, 0.0, 320.0, 240.0, 0.4)
  @wgpu_native.runtime_register_static_geometry(kept, front)
  let target = @gfx.new_image_handle(71, 64, 64)
  render([
    clipped(mesh(vertices, front, red), [(20, 20, 40, 40, 6)]),
    clipped(mesh(kept, front, green), [(100, 20, 40, 40, 6)]),
    clipped(mesh(vertices, front, blue, target~), [(0, 0, 32, 64, 6)]),
    quad(180.0, 20.0, 100.0, 100.0, white, image=71),
  ])
  expect_color(40, 40, [255, 0, 0, 255])
  expect_color(70, 40, background)
  expect_color(120, 40, [0, 255, 0, 255])
  expect_color(150, 40, background)
  expect_color(200, 70, [0, 0, 255, 255])
  expect_color(260, 70, background)
  let window = @gfx.new_image_handle(9, grid_width, grid_height)
  render([
    mesh(vertices, front, red, target=window),
    clipped(mesh(vertices, front, blue, target=window), [(400, 0, 9, 9, 6)]),
  ])
  expect_color(160, 120, [255, 0, 0, 255])
}

///|
/// Colors stay without drift and new ones are blended over them, but depth
/// starts anew.
fn check_kept_frame() -> Unit raise {
  let near = mesh_vertices(20.0, 20.0, 60.0, 60.0, 0.2)
  let far = mesh_vertices(50.0, 20.0, 60.0, 60.0, 0.8)
  render([mesh(near, front, [0.2, 0.4, 0.6, 1.0])])
  for i in 0..<20 {
    let x = 120.0 + 5.0 * i.to_double()
    render([quad(x, 120.0, 5.0, 40.0, white)], clear_enabled=false)
  }
  expect_color(30, 30, [51, 102, 153, 255])
  expect_color(122, 140, [255, 255, 255, 255])
  expect_color(217, 140, [255, 255, 255, 255])
  expect_color(230, 140, background)
  render([mesh(far, front, green)], clear_enabled=false)
  expect_color(60, 40, [0, 255, 0, 255])
  render([], clear_enabled=false)
  expect_color(60, 40, [0, 255, 0, 255])
  render([])
  expect_color(60, 40, background)
}

///|
/// A texture that commands add to frame by frame, with and without MSAA. Its
/// first frame has nothing to keep, so it is cleared.
fn check_kept_target() -> Unit raise {
  let show = quad(0.0, 0.0, 320.0, 240.0, white, image=72)
  for msaa in [false, true] {
    @services.set_render_target_msaa(72, msaa)
    let target = @gfx.new_image_handle(72, 64, 48)
    let left = mesh_vertices(0.0, 0.0, 100.0, 240.0, 0.5)
    let right = mesh_vertices(200.0, 0.0, 120.0, 240.0, 0.5)
    render([mesh(left, front, red, target~), show], clear_enabled=false)
    expect_color(160, 120, background)
    render([mesh(right, front, green, target~), show], clear_enabled=false)
    expect_color(50, 120, [255, 0, 0, 255])
    expect_color(160, 120, background)
    expect_color(260, 120, [0, 255, 0, 255])
    render([mesh(right, front, green, target~), show])
    expect_color(50, 120, background)
  }
}

///|
/// Shows a quarter of a texture's values.
let quarter_source : String = textured_source.replace(
  old="textureSample(second, second_sampler, in.uv);",
  new="0.0 * textureSample(second, second_sampler, in.uv);",
)

///|
fn quarter(image : Int32) -> @gfx.DrawTrianglesCommand {
  {
    ..textured(0.0, 0.0, 320.0, 240.0, [image, image]),
    shader: @gfx.new_shader_handle(204, quarter_source),
    uniform_dwords: float_bits([0.25, 0.25, 0.25, 1.0]),
  }
}

///|
/// Values above 1.0 survive only in the HDR format, also with MSAA and after a
/// change of the format.
fn check_hdr_target() -> Unit raise {
  let target = @gfx.new_image_handle(73, 64, 64)
  let bright = mesh(
    mesh_vertices(0.0, 0.0, 320.0, 240.0, 0.5),
    front,
    [2.0, 4.0, 0.4, 1.0],
    target~,
  )
  render([bright, quarter(73)])
  expect_color(160, 120, [64, 64, 26, 255])
  @services.set_render_target_format(73, Rgba16Float)
  for msaa in [false, true] {
    @services.set_render_target_msaa(73, msaa)
    render([bright, quarter(73)])
    expect_color(160, 120, [128, 255, 26, 255])
    // The 2D shader draws into it, too.
    let flat = { ..quad(0.0, 0.0, 320.0, 240.0, white), dst: target, }
    render([flat, quarter(73)])
    expect_color(160, 120, [64, 64, 64, 255])
  }
  @services.set_render_target_msaa(73, false)
  @services.set_render_target_format(73, Rgba8Unorm)
  render([bright, quarter(73)])
  expect_color(160, 120, [64, 64, 26, 255])
}

///|
/// An edge through the middle of a texel is mixed with MSAA and hard without.
/// Depth works with it.
fn check_msaa_target() -> Unit raise {
  let target = @gfx.new_image_handle(74, 4, 1)
  // Up to 1.5 of 4 texels, and behind it everywhere.
  let commands = [
    mesh(mesh_vertices(0.0, 0.0, 120.0, 240.0, 0.2), front, red, target~),
    mesh(mesh_vertices(0.0, 0.0, 320.0, 240.0, 0.8), front, blue, target~),
    quad(0.0, 0.0, 320.0, 240.0, white, image=74),
  ]
  for msaa in [true, false] {
    @services.set_render_target_msaa(74, msaa)
    render(commands)
    expect_color(20, 120, [255, 0, 0, 255])
    expect_color(280, 120, [0, 0, 255, 255])
    guard @wgpu_native.runtime_read_pixels(
        120 * frame_size.val.0 / grid_width,
        10,
        1,
        1,
      )
      is Some([r, _, b, _]) else {
      fail("the frame could not be read")
    }
    let mixed = r > 100 && r < 155 && b > 100 && b < 155
    guard mixed == msaa else { fail("msaa \{msaa}: red \{r}, blue \{b}") }
  }
}

///|
/// Culling, comparing and writing depth, each changed for one shader. Changing
/// it again takes effect.
fn check_raster_state() -> Unit raise {
  let at = z => mesh_vertices(20.0, 20.0, 80.0, 80.0, z)
  let changed = (z, indices, color) => mesh(at(z), indices, color, shader=205)
  let expect = (commands, color) => {
    render(commands)
    expect_color(60, 60, color)
  }
  let red_pixel = [255, 0, 0, 255]
  let green_pixel = [0, 255, 0, 255]
  let blue_pixel = [0, 0, 255, 255]
  expect([changed(0.5, back, red)], background)
  @services.set_shader_raster_state(205, cull=CullFront)
  expect([changed(0.5, back, red)], red_pixel)
  expect([changed(0.5, front, red)], background)
  @services.set_shader_raster_state(205, cull=CullNone)
  expect([changed(0.5, front, red)], red_pixel)
  expect([changed(0.4, back, green), changed(0.5, front, red)], green_pixel)
  let same = [mesh(at(0.5), front, red), changed(0.5, front, green)]
  expect(same, red_pixel)
  @services.set_shader_raster_state(205, depth_compare=LessEqual)
  expect(same, green_pixel)
  @services.set_shader_raster_state(205, depth_compare=Always)
  expect([mesh(at(0.2), front, red), changed(0.8, front, green)], green_pixel)
  @services.set_shader_raster_state(205, depth_write=false)
  expect([changed(0.2, front, green), mesh(at(0.8), front, blue)], blue_pixel)
  @services.set_shader_raster_state(205)
  expect([changed(0.2, front, green), mesh(at(0.8), front, blue)], green_pixel)
}
