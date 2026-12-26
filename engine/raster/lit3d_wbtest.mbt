///|
/// Looks from +Z at the origin, 2 units across at the distance of the origin.
fn lit_view(width : Int32, height : Int32) -> @math3d.Mat4 {
  let camera = @camera3d.Camera3D::new_perspective(
    @math3d.Vec3::new(0.0, 0.0, 2.0),
    @math3d.Vec3::zero(),
    @math3d.Vec3::unit_y(),
    2.0 * @math.atan(0.5),
    width.to_double() / height.to_double(),
    0.1,
    10.0,
  )
  camera.view_projection_matrix()
}

///|
/// Only what the ambient light shows, unless the sun is asked for.
fn lit_light(sun~ : Double = 0.0) -> @light3d.LightingEnvironment {
  @light3d.LightingEnvironment::new(
    @light3d.DirectionalLight::new(
      @math3d.Vec3::new(0.0, 0.0, -1.0),
      @math3d.Vec3::one(),
      sun,
    ),
    @light3d.AmbientLight::new(@math3d.Vec3::one(), 0.5),
  )
}

///|
fn RasterTarget::draw_box(
  self : RasterTarget,
  model : @math3d.Mat4,
  color : @math3d.Vec4,
  sun? : Double,
  turned~ : Bool = false,
  images~ : Array[Int32] = [],
  shader~ : Int32 = 9,
) -> Unit {
  let box = @mesh3d.Mesh3D::cube(1.0)
  let mesh = if turned {
    let indices = box.indices.copy()
    indices.rev_in_place()
    @mesh3d.Mesh3D::new(box.vertex_data, indices)
  } else {
    box
  }
  let cmd = @draw3d.new_lit_colored_mesh_draw_command(
    @gfx.new_image_handle(1, self.width, self.height),
    @gfx.new_shader_handle(shader, @draw3d.shader3d_lit_colored_wgsl()),
    @gfx.new_dst_region(0, 0, self.width, self.height, mesh.indices.length()),
    0,
    0,
    0,
    @gfx.BlendMode::Alpha,
    mesh,
    model,
    lit_view(self.width, self.height),
    lit_light(sun?),
    color,
    images,
  )
  self.draw_command(cmd) |> ignore
}

///|
fn lit_target() -> RasterTarget {
  let target = RasterTarget::new(16, 16)
  target.clear(@gfx.new_color(0.0, 0.0, 1.0, 1.0))
  target
}

///|
let red : @math3d.Vec4 = @math3d.Vec4::new(1.0, 0.0, 0.0, 1.0)

///|
let green : @math3d.Vec4 = @math3d.Vec4::new(0.0, 1.0, 0.0, 1.0)

///|
test "a lit solid is drawn with its color and light" {
  let target = lit_target()
  target.draw_box(@math3d.Mat4::identity(), red)
  assert_eq(target.skipped_commands, 0)
  assert_eq(target.drawn_triangles, 2)
  assert_eq(pixel_at(target, 8, 8), (128, 0, 0, 255))
  assert_eq(pixel_at(target, 1, 1), (0, 0, 255, 255))
  // The sun shines straight at the front.
  let target = lit_target()
  target.draw_box(@math3d.Mat4::identity(), red, sun=0.25)
  assert_eq(pixel_at(target, 8, 8), (191, 0, 0, 255))
}

///|
test "the nearer solid hides the other in either order" {
  let near = @math3d.Mat4::translation(0.0, 0.0, 0.5)
  let far = @math3d.Mat4::translation(0.0, 0.0, -0.5)
  for
    order in (
      [[(near, red), (far, green)], [(far, green), (near, red)]] :
      Array[Array[(@math3d.Mat4, @math3d.Vec4)]]) {
    let target = lit_target()
    for box in order {
      target.draw_box(box.0, box.1)
    }
    assert_eq(pixel_at(target, 8, 8), (128, 0, 0, 255))
  }
}

///|
test "clearing the frame forgets how near the last one was" {
  let target = lit_target()
  target.draw_box(@math3d.Mat4::translation(0.0, 0.0, 0.5), red)
  target.clear(@gfx.new_color(0.0, 0.0, 1.0, 1.0))
  target.draw_box(@math3d.Mat4::translation(0.0, 0.0, -0.5), green)
  assert_eq(pixel_at(target, 8, 8), (0, 128, 0, 255))
}

///|
test "a frame that keeps the colors of the last one forgets the same" {
  let target = lit_target()
  target.draw_box(@math3d.Mat4::translation(0.0, 0.0, 0.5), red)
  target.begin(
    @gfx.new_render_pass_desc(@gfx.new_color(0.0, 0.0, 0.0, 1.0), false),
  )
  assert_eq(pixel_at(target, 8, 8), (128, 0, 0, 255))
  target.draw_box(@math3d.Mat4::translation(0.0, 0.0, -0.5), green)
  assert_eq(pixel_at(target, 8, 8), (0, 128, 0, 255))
}

///|
test "a shader without a texture takes no notice of one" {
  let target = lit_target()
  target.register_texture(5, 1, 1, [0, 255, 0, 0])
  target.draw_box(@math3d.Mat4::identity(), red, images=[5])
  assert_eq(pixel_at(target, 8, 8), (128, 0, 0, 255))
}

///|
test "only the faces towards the camera are drawn" {
  let target = lit_target()
  // Inside out, the front lets one see the far face from within. The sun, which
  // would light the front, does not reach that.
  target.draw_box(@math3d.Mat4::identity(), red, sun=0.25, turned=true)
  assert_eq(pixel_at(target, 8, 8), (128, 0, 0, 255))
}

///|
test "a game can change for its shader which faces are drawn" {
  let shown = (cull : @services.CullMode?) => {
    @services.set_shader_raster_state(7001, cull?)
    let target = lit_target()
    // The sun lights the front, and not the far face seen from within.
    target.draw_box(@math3d.Mat4::identity(), red, sun=0.25, shader=7001)
    pixel_at(target, 8, 8).0
  }
  // Without culling the nearer face wins, in whatever order they come.
  assert_eq(
    [
      None,
      Some(@services.CullBack),
      Some(@services.CullFront),
      Some(@services.CullNone),
    ].map(shown),
    [191, 191, 128, 191],
  )
}

///|
test "a game can change for its shader how depth hides" {
  let near = @math3d.Mat4::translation(0.0, 0.0, 0.5)
  let far = @math3d.Mat4::translation(0.0, 0.0, -0.5)
  let behind = (compare : @services.DepthCompare, model : @math3d.Mat4) => {
    @services.set_shader_raster_state(7002, depth_compare=compare)
    let target = lit_target()
    target.draw_box(near, red)
    target.draw_box(model, green, shader=7002)
    pixel_at(target, 8, 8) == (0, 128, 0, 255)
  }
  assert_eq([behind(Less, far), behind(LessEqual, far), behind(Always, far)], [
    false, false, true,
  ])
  assert_eq([behind(Less, near), behind(LessEqual, near)], [false, true])
  // What leaves no depth hides nothing that comes later.
  @services.set_shader_raster_state(7002, depth_write=false)
  let target = lit_target()
  target.draw_box(near, red, shader=7002)
  target.draw_box(far, green)
  assert_eq(pixel_at(target, 8, 8), (0, 128, 0, 255))
}

///|
test "a solid around the camera shows no part from behind it" {
  let target = lit_target()
  let long = @math3d.Mat4::translation(0.0, -1.0, 0.0).multiply(
    @math3d.Mat4::scaling(1.0, 1.0, 100.0),
  )
  target.draw_box(long, red)
  // A floor seen from above: in the lower half only.
  assert_eq(pixel_at(target, 8, 15), (128, 0, 0, 255))
  assert_eq(pixel_at(target, 8, 7), (0, 0, 255, 255))
  assert_eq(pixel_at(target, 8, 0), (0, 0, 255, 255))
}

///|
test "a picture on a solid keeps its perspective" {
  // A floor from under the camera to far away: its left half red, right green.
  let target = RasterTarget::new(16, 16)
  target.clear(@gfx.new_color(0.0, 0.0, 1.0, 1.0))
  target.register_texture(5, 2, 1, [255, 0, 0, 255, 0, 255, 0, 255])
  let floor = @mesh3d.Mesh3D::plane(4.0, 4.0)
  let cmd = @draw3d.new_lit_mesh_draw_command(
    @gfx.new_image_handle(1, 16, 16),
    @gfx.new_shader_handle(9, @draw3d.shader3d_lit_wgsl()),
    @gfx.new_dst_region(0, 0, 16, 16, floor.indices.length()),
    0,
    0,
    0,
    @gfx.BlendMode::Alpha,
    floor,
    @math3d.Mat4::translation(0.0, -0.5, 0.0),
    lit_view(16, 16),
    lit_light(),
    [5],
  )
  target.draw_command(cmd) |> ignore
  // The border between the colors is straight ahead at every distance.
  for y in 11..<16 {
    assert_eq(pixel_at(target, 7, y), (128, 0, 0, 255))
    assert_eq(pixel_at(target, 8, y), (0, 128, 0, 255))
  }
}
