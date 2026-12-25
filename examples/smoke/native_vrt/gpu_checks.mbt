///|
/// Checks of the native 2D path against the CPU rasterizer. Both get the same
/// commands, so a wrong color, blend, texture or a dropped triangle shows up as
/// a pixel difference without a stored image. Commands with their own shader,
/// which the CPU cannot draw, are in mesh_checks.mbt.

///|
/// An image as the CPU rasterizer takes it: id, width, height, pixels.
type TestImage = (Int32, Int32, Int32, Array[Int32])

///|
/// Scenes are laid out on this grid and stretched over the frame.
let grid_width = 320

///|
let grid_height = 240

///|
let builtin_shader : @gfx.ShaderHandle = @gfx.new_shader_handle(
  1,
  @gfx.default_builtin_shader_source(),
)

///|
fn command(
  vertex_data : Array[Double],
  indices : Array[Int32],
  rgba : Array[Int32],
  blend~ : @gfx.BlendMode = Alpha,
  image~ : Int32 = -1,
  stride~ : Int32 = 4,
) -> @gfx.DrawTrianglesCommand {
  @gfx.new_draw_triangles_command(
    @gfx.new_image_handle(0, grid_width, grid_height),
    builtin_shader,
    [],
    0,
    0,
    0,
    blend,
    vertex_data,
    indices,
    if image >= 0 {
      [image]
    } else {
      []
    },
    rgba,
    vertex_stride_hint=stride,
  )
}

///|
fn quad(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rgba : Array[Int32],
  blend~ : @gfx.BlendMode = Alpha,
  image~ : Int32 = -1,
  stride~ : Int32 = 4,
) -> @gfx.DrawTrianglesCommand {
  let left = x / grid_width.to_double() * 2.0 - 1.0
  let right = (x + w) / grid_width.to_double() * 2.0 - 1.0
  let top = 1.0 - y / grid_height.to_double() * 2.0
  let bottom = 1.0 - (y + h) / grid_height.to_double() * 2.0
  command(
    [
      left, top, 0.0, 0.0, right, top, 1.0, 0.0, right, bottom, 1.0, 1.0, left, bottom,
      0.0, 1.0,
    ],
    [0, 1, 2, 0, 2, 3],
    rgba,
    blend~,
    image~,
    stride~,
  )
}

///|
let clear : @gfx.Color = @gfx.new_color(0.2, 0.4, 0.6, 1.0)

///|
let white : Array[Int32] = [255, 255, 255, 255]

///|
/// Size of the frame that is being checked.
let frame_size : Ref[(Int32, Int32)] = Ref((grid_width, grid_height))

///|
fn try_render(
  commands : Array[@gfx.DrawTrianglesCommand],
  clear_enabled? : Bool,
) -> Bool {
  @wgpu_native.runtime_begin_frame(clear, clear_enabled?)
  for command in commands {
    @wgpu_native.runtime_record_draw(command)
  }
  @wgpu_native.runtime_present_frame()
}

///|
fn render(
  commands : Array[@gfx.DrawTrianglesCommand],
  clear_enabled? : Bool,
) -> Unit raise {
  guard try_render(commands, clear_enabled?) else {
    fail("the frame was not drawn")
  }
}

///|
/// Fail when the last frame differs from `commands` drawn on the CPU by more
/// than `tolerance`. 8-bit rounding can differ by a step per blended layer.
fn expect_frame(
  commands : Array[@gfx.DrawTrianglesCommand],
  images~ : Array[TestImage] = [],
  tolerance~ : Int32 = 1,
) -> Unit raise {
  let (width, height) = frame_size.val
  let target = @raster.RasterTarget::new(width, height)
  for image in images {
    let (id, w, h, pixels) = image
    target.register_texture(id, w, h, pixels)
  }
  target.clear(clear)
  for command in commands {
    target.draw_command(command) |> ignore
  }
  let expected = target.read_rect(0, 0, width, height)
  guard @wgpu_native.runtime_read_pixels(0, 0, width, height) is Some(actual) else {
    fail("the frame could not be read")
  }
  assert_eq(actual.length(), expected.length())
  let mut different = 0
  let mut first = ""
  for pixel in 0..<(width * height) {
    let base = pixel * 4
    for channel in 0..<4 {
      if (actual[base + channel] - expected[base + channel]).abs() > tolerance {
        if different == 0 {
          let gpu = actual[base:base + 4].iter().map(v => v.to_string())
          let cpu = expected[base:base + 4].iter().map(v => v.to_string())
          first = "first at \{pixel % width},\{pixel / width}: gpu \{gpu.join(",")} cpu \{cpu.join(",")}"
        }
        different += 1
        break
      }
    }
  }
  if different > 0 {
    fail("\{different} pixels differ from the CPU rasterizer, \{first}")
  }
}

///|
fn check_scene(
  commands : Array[@gfx.DrawTrianglesCommand],
  images~ : Array[TestImage] = [],
  tolerance~ : Int32 = 1,
) -> Unit raise {
  render(commands)
  expect_frame(commands, images~, tolerance~)
}

///|
/// 9,600 triangles whose color changes per quad.
fn many_triangles() -> Array[@gfx.DrawTrianglesCommand] {
  Array::makei(80 * 60, i => {
    let column = i % 80
    let row = i / 80
    quad(column.to_double() * 4.0, row.to_double() * 4.0, 4.0, 4.0, [
      column * 3,
      row * 4,
      (column + row) * 37 % 256,
      255,
    ])
  })
}

///|
fn check_many_triangles() -> Unit raise {
  check_scene(many_triangles())
}

///|
fn blend_modes() -> Array[@gfx.DrawTrianglesCommand] {
  let maximum : @gfx.BlendMode = Custom({
    src_factor_rgb: One,
    dst_factor_rgb: One,
    op_rgb: Max,
    src_factor_alpha: One,
    dst_factor_alpha: One,
    op_alpha: Max,
  })
  let modes : Array[@gfx.BlendMode] = [Copy, Alpha, Add, Multiply, maximum]
  let commands = []
  for i, mode in modes {
    let x = i.to_double() * 60.0 + 10.0
    commands.push(quad(x, 20.0, 40.0, 80.0, [200, 80, 40, 255]))
    commands.push(quad(x, 60.0, 40.0, 120.0, [90, 160, 220, 128], blend=mode))
  }
  commands
}

///|
fn check_blend_modes() -> Unit raise {
  check_scene(blend_modes(), tolerance=2)
}

///|
/// Edges through pixel centers, where the top-left rule decides who draws the
/// pixel: rects that meet on their edges, and a diamond of four triangles whose
/// slanted edges run through centers. Placed in pixels of the frame, whatever
/// its size.
fn edges_on_pixel_centers() -> Array[@gfx.DrawTrianglesCommand] {
  let (width, height) = frame_size.val
  let x = px => px / width.to_double() * 2.0 - 1.0
  let y = py => 1.0 - py / height.to_double() * 2.0
  let shape = (points : Array[(Double, Double)], indices) => {
    let vertices = []
    for point in points {
      vertices.append([x(point.0), y(point.1), 0.0, 0.0])
    }
    command(vertices, indices, [255, 255, 255, 128])
  }
  let commands = []
  for top in [20.5, 30.5] {
    for left in [20.5, 30.5] {
      commands.push(
        shape(
          [
            (left, top),
            (left + 10.0, top),
            (left + 10.0, top + 10.0),
            (left, top + 10.0),
          ],
          [0, 1, 2, 0, 2, 3],
        ),
      )
    }
  }
  commands.push(
    shape(
      [(80.5, 40.5), (80.5, 20.5), (100.5, 40.5), (80.5, 60.5), (60.5, 40.5)],
      [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 1],
    ),
  )
  commands
}

///|
fn check_edges_on_pixel_centers() -> Unit raise {
  check_scene(edges_on_pixel_centers())
}

///|
/// Tinted and translucent texels keep their colors, an image nobody registered
/// is white, and an untextured command does not pick up image 0.
fn check_texture_colors() -> Unit raise {
  let checker = [
    255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 128, 255, 255, 255, 0,
  ]
  let images : Array[TestImage] = [
    (0, 1, 1, [0, 0, 0, 255]),
    (41, 2, 2, checker),
  ]
  for image in images {
    let (id, width, height, pixels) = image
    @wgpu_native.runtime_register_source_image_rgba8(id, width, height, pixels)
  }
  check_scene(
    [
      quad(20.0, 20.0, 80.0, 80.0, white, image=41),
      quad(120.0, 20.0, 80.0, 80.0, [255, 128, 64, 200], image=41),
      quad(220.0, 20.0, 80.0, 80.0, [30, 200, 120, 255], image=9999),
      quad(20.0, 120.0, 80.0, 80.0, [30, 200, 120, 255]),
    ],
    images~,
    tolerance=2,
  )
}

///|
/// A 4x4 image whose texels all differ.
fn gradient(shift : Int32) -> Array[Int32] {
  Array::makei(4 * 4 * 4, i => {
    if i % 4 == 3 {
      255
    } else {
      (i * 3 + shift) % 256
    }
  })
}

///|
/// Two patches between frames: the first must not be lost. Texels outside the
/// patches stay as they were, although the caller passes the whole image.
fn check_patches_accumulate() -> Unit raise {
  let old = gradient(0)
  let new = gradient(50)
  let commands = [quad(40.0, 40.0, 160.0, 160.0, white, image=42)]
  @wgpu_native.runtime_register_source_image_rgba8(42, 4, 4, old)
  check_scene(commands, images=[(42, 4, 4, old)])
  let expected = old.copy()
  for
    rect in ([(1, 0, 2, 1), (3, 2, 9, 9)] : Array[(Int32, Int32, Int32, Int32)]) {
    let (x, y, width, height) = rect
    assert_true(
      @wgpu_native.runtime_patch_source_image_rgba8(
        42, 4, 4, x, y, width, height, new,
      ),
    )
    for row in y..<@cmp.minimum(y + height, 4) {
      for column in x..<@cmp.minimum(x + width, 4) {
        for channel in 0..<4 {
          let i = (row * 4 + column) * 4 + channel
          expected[i] = new[i]
        }
      }
    }
  }
  check_scene(commands, images=[(42, 4, 4, expected)])
}

///|
/// The same id shows a palette, then an image, then an image of another size,
/// then nothing.
fn check_images_replaced() -> Unit raise {
  let commands = [quad(40.0, 40.0, 160.0, 160.0, white, image=43)]
  let palette = [
    10, 20, 30, 255, 200, 20, 30, 255, 10, 200, 30, 255, 10, 20, 200, 255,
  ]
  @wgpu_native.runtime_register_source_image_palette(43, palette)
  check_scene(commands, images=[(43, 2, 2, palette)])
  @wgpu_native.runtime_register_source_image_rgba8(43, 4, 4, gradient(0))
  check_scene(commands, images=[(43, 4, 4, gradient(0))])
  // 65 texels wide, so that rows are not a multiple of 256 bytes.
  let wide = Array::makei(65 * 3 * 4, i => {
    if i % 4 == 3 {
      255
    } else {
      i * 7 % 256
    }
  })
  @wgpu_native.runtime_register_source_image_rgba8(43, 65, 3, wide)
  let (width, height) = frame_size.val
  // One screen pixel per texel, as sampling between texels may round either way.
  let x = grid_width.to_double() / width.to_double()
  let y = grid_height.to_double() / height.to_double()
  let texels = [quad(40.0 * x, 40.0 * y, 65.0 * x, 3.0 * y, white, image=43)]
  check_scene(texels, images=[(43, 65, 3, wide)])
  @wgpu_native.runtime_clear_source_image_registry()
  check_scene(commands)
  @wgpu_native.runtime_register_source_image_rgba8(43, 65, 3, wide)
  check_scene(texels, images=[(43, 65, 3, wide)])
}

///|
/// Pipelines follow blend state, not color.
fn check_pipeline_count() -> Unit raise {
  render([quad(0.0, 0.0, 10.0, 10.0, white)])
  let before = @wgpu_native.runtime_pipeline_count()
  render(
    Array::makei(200, i => {
      quad(i.to_double(), 0.0, 1.0, 10.0, [i, 255 - i, 7, 255])
    }),
  )
  assert_eq(@wgpu_native.runtime_pipeline_count(), before)
}

///|
/// Frames nobody reads never wait for the GPU; a read frame waits once.
fn check_readback_on_demand() -> Unit raise {
  let before = @wgpu_native.runtime_readback_wait_count()
  for i in 0..<10 {
    render([quad(0.0, 0.0, 320.0, 240.0, [i * 20, 0, 0, 255])])
  }
  assert_eq(@wgpu_native.runtime_readback_wait_count(), before)
  assert_eq(
    @wgpu_native.runtime_read_pixels(100, 100, 1, 1),
    Some([180, 0, 0, 255]),
  )
  assert_eq(
    @wgpu_native.runtime_read_pixels(-5, 200, 1, 1),
    Some([180, 0, 0, 255]),
  )
  assert_eq(@wgpu_native.runtime_readback_wait_count(), before + 1)
  // Parts are clipped to the frame.
  let corner = @wgpu_native.runtime_read_pixels(frame_size.val.0 - 2, 0, 10, 1)
  assert_eq(corner.map(pixels => pixels.length()), Some(8))
  assert_eq(@wgpu_native.runtime_read_pixels(frame_size.val.0, 0, 1, 1), None)
}

///|
/// The 2D shader cannot read 3D vertices: leave the frame alone and count them.
fn check_unreadable_vertices() -> Unit raise {
  let before = @native_hooks.skipped_draw_command_count()
  let mesh = quad(0.0, 0.0, 320.0, 240.0, [255, 0, 0, 255], stride=8)
  check_scene([quad(10.0, 10.0, 50.0, 50.0, [255, 255, 0, 255]), mesh])
  assert_eq(@native_hooks.skipped_draw_command_count(), before + 1)
}

///|
/// Positions alone draw the image with fixed UVs, and triangles that reference
/// a missing vertex are left out.
fn check_incomplete_geometry() -> Unit raise {
  let pixels = gradient(0)
  @wgpu_native.runtime_register_source_image_rgba8(44, 4, 4, pixels)
  let corners = [0.0, 0.5, -0.5, -0.5, 0.5, -0.5]
  render([
    command(corners, [0, 1, 2], white, image=44),
    command(corners, [0, 1, 3, -1, 1, 2], [255, 0, 0, 255]),
    command([], [], [255, 0, 0, 255]),
  ])
  expect_frame(
    [
      command(
        [0.0, 0.5, 0.0, 0.0, -0.5, -0.5, 1.0, 0.0, 0.5, -0.5, 1.0, 1.0],
        [0, 1, 2],
        white,
        image=44,
      ),
    ],
    images=[(44, 4, 4, pixels)],
  )
}

///|
/// A frame that cannot be drawn is reported and leaves no pixels to mistake
/// for it; the next one works again.
fn check_failed_frame() -> Unit raise {
  let width = 40000 // more than any GPU accepts
  @wgpu_native.runtime_register_source_image_rgba8(
    45,
    width,
    1,
    Array::make(width * 4, 255),
  )
  assert_true(!try_render([quad(0.0, 0.0, 10.0, 10.0, white, image=45)]))
  assert_eq(@wgpu_native.runtime_read_pixels(0, 0, 1, 1), None)
  check_scene([quad(0.0, 0.0, 10.0, 10.0, white)])
}

///|
fn check_vsync_toggle() -> Unit raise {
  let before = @wgpu_native.runtime_is_vsync_enabled()
  @wgpu_native.runtime_set_vsync_enabled(!before) |> ignore
  check_scene(blend_modes(), tolerance=2)
  @wgpu_native.runtime_set_vsync_enabled(before) |> ignore
  check_scene(many_triangles())
}

///|
/// Run every check and return how many failed.
fn run_checks(title : String) -> Int32 {
  let checks : Array[(String, () -> Unit raise)] = [
    ("many_triangles", check_many_triangles),
    ("blend_modes", check_blend_modes),
    ("edges_on_pixel_centers", check_edges_on_pixel_centers),
    ("texture_colors", check_texture_colors),
    ("patches_accumulate", check_patches_accumulate),
    ("images_replaced", check_images_replaced),
    ("pipeline_count", check_pipeline_count),
    ("readback_on_demand", check_readback_on_demand),
    ("unreadable_vertices", check_unreadable_vertices),
    ("incomplete_geometry", check_incomplete_geometry),
    ("failed_frame", check_failed_frame),
    ("vsync_toggle", check_vsync_toggle),
    ("depth_and_culling", check_depth_and_culling),
    ("mesh_textures", check_mesh_textures),
    ("render_target", check_render_target),
    ("instances", check_instances),
    ("static_mesh", check_static_mesh),
    ("broken_shader", check_broken_shader),
    ("clipped_2d", check_clipped_2d),
    ("clipped_mesh", check_clipped_mesh),
    ("kept_frame", check_kept_frame),
    ("kept_target", check_kept_target),
    ("hdr_target", check_hdr_target),
    ("msaa_target", check_msaa_target),
    ("raster_state", check_raster_state),
  ]
  let mut failed = 0
  for check in checks {
    let (name, run) = check
    try {
      run()
      println("PASS \{title} \{name}")
    } catch {
      error => {
        failed += 1
        println("FAIL \{title} \{name}: \{error}")
      }
    }
  }
  failed
}
