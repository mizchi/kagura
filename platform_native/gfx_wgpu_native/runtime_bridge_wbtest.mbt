///|
test "without a context there is no frame to draw or read" {
  assert_true(!has_runtime_context())
  runtime_begin_frame(@gfx.new_color(0.2, 0.3, 0.4, 1.0))
  runtime_record_draw(draw([255, 0, 0, 255]))
  assert_true(!runtime_present_frame())
  assert_eq(runtime_read_pixels(0, 0, 1, 1), None)
  assert_true(!save_screenshot("never-written.bmp"))
  assert_eq(runtime_skipped_command_count(), 0)
  assert_eq(runtime_pipeline_count(), 0)
  assert_eq(runtime_readback_wait_count(), 0)
}

///|
test "vsync chosen before the window opens is kept" {
  assert_true(!runtime_set_vsync_enabled(false))
  assert_true(!runtime_is_vsync_enabled())
  assert_true(runtime_set_vsync_enabled(true))
  assert_true(runtime_is_vsync_enabled())
}

///|
test "source images work without a context" {
  runtime_clear_source_image_registry()
  assert_eq(runtime_source_image_size(77), None)
  assert_eq(runtime_source_image_generation(77), 0)
  runtime_register_source_image_rgba8(77, 2, 2, Array::makei(16, i => i))
  assert_eq(runtime_source_image_size(77), Some((2, 2)))
  assert_eq(runtime_source_image_generation(77), 1)
  assert_eq(runtime_source_image_pixel(77, 1, 1), Some([12, 13, 14, 15]))
  assert_eq(runtime_source_image_pixel(77, 2, 0), None)
  assert_eq(runtime_source_image_pixel(77, 0, -1), None)
  runtime_clear_source_image_registry()
  assert_eq(runtime_source_image_size(77), None)
}

///|
test "a patch copies only its rectangle" {
  let images = Images::new()
  images.register(5, 2, 2, Array::makei(16, i => i))
  let whole = Array::make(16, 200)
  assert_true(
    images.patch(5, 2, 2, { x: 1, y: 0, width: 9, height: 1, }, whole),
  )
  guard images.find(5) is Some(image) else { fail("the image is gone") }
  assert_eq(image.pixels.iter().map(v => v.to_int()).to_array(), [
    0, 1, 2, 3, 200, 200, 200, 200, 8, 9, 10, 11, 12, 13, 14, 15,
  ])
  assert_eq(image.generation, 2)
}

///|
test "patches that fit no image change nothing" {
  let images = Images::new()
  let pixels = Array::make(16, 9)
  let rect : Rect = { x: 0, y: 0, width: 1, height: 1, }
  assert_true(!images.patch(5, 2, 2, rect, pixels))
  images.register(5, 2, 2, pixels)
  assert_true(!images.patch(5, 4, 1, rect, pixels))
  assert_true(!images.patch(5, 2, 2, rect, [1, 2, 3]))
  assert_true(!images.patch(5, 2, 2, { ..rect, x: 2, }, pixels))
  assert_eq(images.find(5).map(image => image.generation), Some(1))
}

///|
test "images without enough pixels and negative ids are ignored" {
  let images = Images::new()
  images.register(1, 2, 2, [1, 2, 3])
  images.register(-1, 1, 1, [1, 2, 3, 4])
  images.register_palette(1, [1, 2, 3, 4])
  images.register_palette(-1, Array::make(16, 1))
  assert_eq(images.sources.length() + images.palettes.length(), 0)
}

///|
test "channels are clamped and an image wins over a palette" {
  let images = Images::new()
  images.register_palette(
    3,
    Array::makei(16, i => if i % 2 == 0 { -5 } else { 300 }),
  )
  let red = (id : Int32) => {
    images
    .find(id)
    .map(image => {
      (image.width, image.pixels[0].to_int(), image.pixels[1].to_int())
    })
  }
  assert_eq(red(3), Some((2, 0, 255)))
  images.register(3, 1, 1, [7, 8, 9, 10])
  assert_eq(red(3), Some((1, 7, 8)))
}

///|
fn draw(
  rgba : Array[Int32],
  image~ : Int32 = -1,
  blend~ : @gfx.BlendMode = Alpha,
  stride~ : Int32 = 4,
) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    @gfx.new_image_handle(0, 1, 1),
    @gfx.new_shader_handle(1, @gfx.default_builtin_shader_source()),
    [],
    0,
    0,
    0,
    blend,
    [0.0, 0.5, 0.0, 0.0, -0.5, -0.5, 1.0, 0.0, 0.5, -0.5, 1.0, 1.0],
    [0, 1, 2],
    if image < 0 {
      []
    } else {
      [image]
    },
    rgba,
    vertex_stride_hint=stride,
  )
}

///|
test "commands share a batch until the image or the blending changes" {
  let plan = DrawPlan::new()
  plan.record(draw([255, 0, 0, 255]))
  plan.record(draw([0, 255, 0, 255]))
  plan.record(draw([0, 255, 0, 255], image=4))
  plan.record(draw([0, 255, 0, 255], image=4, blend=Add))
  assert_eq(
    plan.batches.map(batch => {
      let image = if batch.source is Flat(image) { image } else { -2 }
      (image, batch.first_index, batch.count)
    }),
    [(-1, 0, 6), (4, 6, 3), (4, 9, 3)],
  )
  assert_eq((plan.vertex_count, plan.index_count), (12, 12))
  // 32 bytes per vertex, as the pipeline declares.
  assert_eq(plan.vertices.byte_length(), 12 * 32)
  assert_eq(plan.indices.byte_length(), 12 * 4)
  plan.clear()
  assert_eq((plan.vertex_count, plan.batches.length()), (0, 0))
}

///|
test "3D vertices for the 2D shader are counted, not drawn" {
  let plan = DrawPlan::new()
  plan.record(draw([255, 0, 0, 255], stride=8))
  assert_eq((plan.skipped, plan.index_count), (1, 0))
}

///|
let mesh_shader : String =
  #|struct Input {
  #|  @location(0) position: vec3<f32>,
  #|  @location(1) normal: vec3<f32>,
  #|}
  #|@group(0) @binding(0) var<uniform> uniforms: Uniforms;
  #|@group(0) @binding(3) var smooth_sampler: sampler;
  #|@group(0) @binding(1)
  #|var albedo: texture_2d<f32>;
  #|@vertex fn vs_main(in: Input) -> @builtin(position) vec4<f32> {}

///|
test "a shader tells its vertex layout and what it binds" {
  let program = Program::new(@gfx.new_shader_handle(7, mesh_shader))
  assert_true(program.is_wgsl)
  assert_eq(program.stride, 8)
  assert_eq(
    program.resources.map(entry => (entry.0, entry.1 is SampledTexture)),
    [(1, true), (3, false)],
  )
  let builtin = @gfx.default_builtin_shader_source()
  assert_true(!Program::new(@gfx.new_shader_handle(1, builtin)).is_wgsl)
}

///|
fn mesh(
  vertices : Array[Double],
  indices : Array[Int32],
  first~ : Int32 = 0,
  uniforms~ : Array[Int32] = [],
) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    @gfx.new_image_handle(0, 1, 1),
    @gfx.new_shader_handle(7, mesh_shader),
    [],
    first,
    0,
    0,
    Copy,
    vertices,
    indices,
    [],
    uniforms,
    vertex_stride_hint=8,
  )
}

///|
test "meshes share vertices and keep their own aligned uniforms" {
  let plan = DrawPlan::new()
  let vertices = Array::make(3 * 8, 0.5)
  plan.record(mesh(vertices, [0, 1, 2], uniforms=[1, 2, 3, 4, 5]))
  plan.record(draw([255, 0, 0, 255]))
  plan.record(mesh(vertices, [0, 1, 2, 2, 1, 0], first=3))
  assert_eq(plan.mesh_vertices.byte_length(), 3 * 32)
  let draws = plan.batches.map(batch => {
    match batch.source {
      Shaded(draw) =>
        (batch.first_index, batch.count, draw.uniform_offset, draw.uniform_size)
      Flat(_) => (batch.first_index, batch.count, -1, -1)
    }
  })
  assert_eq(draws, [(0, 3, 0, 32), (3, 3, -1, -1), (6, 3, 256, 16)])
  assert_eq(plan.indices.byte_length(), 9 * 4)
}

///|
test "static meshes are not copied into the frame" {
  let geometry = StaticGeometry::new()
  let plan = DrawPlan::new(static_geometry=geometry)
  let vertices = Array::make(3 * 8, 0.5)
  let indices = [0, 1, 2, 2, 1, 0]
  geometry.register(vertices, indices)
  geometry.register(vertices, indices)
  assert_eq((geometry.vertices.length(), geometry.indices.length()), (1, 1))
  plan.record(mesh(vertices, indices, first=3))
  assert_eq((plan.mesh_vertices.byte_length(), plan.index_count), (0, 0))
  assert_eq((plan.batches[0].first_index, plan.batches[0].count), (3, 3))
  let broken = [0, 1, 3]
  geometry.register(vertices, broken)
  plan.record(mesh(vertices, broken))
  assert_eq((plan.skipped, plan.batches.length()), (1, 1))
}

///|
test "static meshes that a game dropped are forgotten" {
  let geometry = StaticGeometry::new()
  let kept = Array::make(3 * 8, 0.5)
  let kept_indices = [0, 1, 2]
  geometry.register(kept, kept_indices)
  geometry.register(Array::make(3 * 8, 1.0), [2, 1, 0])
  geometry.sweep()
  assert_eq((geometry.vertices.length(), geometry.indices.length()), (1, 1))
  assert_true(geometry.find(kept, kept_indices) is Some(_))
}

///|
test "a mesh that reads outside its data is counted, not drawn" {
  let plan = DrawPlan::new()
  let vertices = Array::make(3 * 8, 0.5)
  plan.record(mesh(vertices, [0, 1, 3]))
  plan.record(mesh(vertices, [0, 1, 2], first=4))
  plan.record(mesh(vertices, [0, -1, 2]))
  assert_eq((plan.skipped, plan.index_count), (3, 0))
  plan.record(mesh([], []))
  assert_eq((plan.skipped, plan.index_count), (3, 0))
}

///|
test "a BMP stores rows bottom up, blue first and padded" {
  let bmp = encode_bmp(1, 2, [1, 2, 3, 255, 4, 5, 6, 255])
  assert_eq(bmp.length(), 62)
  assert_eq(bmp[0:2].to_owned(), b"BM")
  assert_eq(
    (bmp[2], bmp[10], bmp[18], bmp[22], bmp[26], bmp[28]),
    (b'\x3e', b'\x36', b'\x01', b'\x02', b'\x01', b'\x18'),
  )
  assert_eq(bmp[54:].to_owned(), b"\x06\x05\x04\x00\x03\x02\x01\x00")
}

///|
test "runtime render size is clamped to positive values" {
  let (w, h) = clamp_runtime_render_size(0, -9)
  assert_eq(w, 1)
  assert_eq(h, 1)

  let (w2, h2) = clamp_runtime_render_size(640, 480)
  assert_eq(w2, 640)
  assert_eq(h2, 480)
}

///|
#borrow(window)
extern "C" fn note_key(
  window : FixedArray[Byte],
  key : Int32,
  scancode : Int32,
  action : Int32,
  mods : Int32,
) = "kagura_note_key"

///|
#borrow(window)
extern "C" fn note_button(
  window : FixedArray[Byte],
  button : Int32,
  action : Int32,
  mods : Int32,
) = "kagura_note_button"

///|
test "what went down is told once, also when it is up again" {
  // GLFW calls these with 1 for down, 0 for up and 2 for a repeat.
  let window : FixedArray[Byte] = [0]
  note_key(window, 65, 0, 1, 0)
  note_key(window, 65, 0, 0, 0)
  note_key(window, 32, 0, 1, 0)
  note_key(window, 66, 0, 2, 0)
  note_key(window, -1, 0, 1, 0)
  note_button(window, 1, 1, 0)
  note_button(window, 1, 0, 0)
  assert_eq(runtime_take_key_presses(), [32, 65])
  assert_eq(runtime_take_key_presses(), [])
  assert_eq(runtime_take_mouse_presses(), [1])
  assert_eq(runtime_take_mouse_presses(), [])
}

///|
test "runtime input getters return neutral values without context" {
  assert_eq(runtime_cursor_x().to_int(), 0)
  assert_eq(runtime_cursor_y().to_int(), 0)
  assert_eq(runtime_take_wheel_x().to_int(), 0)
  assert_eq(runtime_take_wheel_y().to_int(), 0)
  assert_eq(runtime_pressed_key_count(), 0)
  assert_eq(runtime_pressed_key_at(0), -1)
  assert_eq(runtime_pressed_key_at(-1), -1)
  assert_eq(runtime_pressed_mouse_button_count(), 0)
  assert_eq(runtime_pressed_mouse_button_at(0), -1)
  assert_eq(runtime_pressed_mouse_button_at(-1), -1)
  assert_eq(runtime_touch_count(), 0)
  assert_eq(runtime_touch_id_at(0), -1)
  assert_eq(runtime_touch_id_at(-1), -1)
  assert_eq(runtime_touch_x_at(0).to_int(), 0)
  assert_eq(runtime_touch_x_at(-1).to_int(), 0)
  assert_eq(runtime_touch_y_at(0).to_int(), 0)
  assert_eq(runtime_touch_y_at(-1).to_int(), 0)
  assert_eq(runtime_gamepad_count(), 0)
  assert_eq(runtime_gamepad_id_at(0), -1)
  assert_eq(runtime_gamepad_id_at(-1), -1)
  assert_eq(runtime_gamepad_axis_count(0), 0)
  assert_eq(runtime_gamepad_axis_count(-1), 0)
  assert_eq(runtime_gamepad_axis_at(0, 0).to_int(), 0)
  assert_eq(runtime_gamepad_axis_at(-1, 0).to_int(), 0)
  assert_eq(runtime_gamepad_axis_at(0, -1).to_int(), 0)
  assert_eq(runtime_gamepad_pressed_button_count(0), 0)
  assert_eq(runtime_gamepad_pressed_button_count(-1), 0)
  assert_eq(runtime_gamepad_pressed_button_at(0, 0), -1)
  assert_eq(runtime_gamepad_pressed_button_at(-1, 0), -1)
  assert_eq(runtime_gamepad_pressed_button_at(0, -1), -1)
}
