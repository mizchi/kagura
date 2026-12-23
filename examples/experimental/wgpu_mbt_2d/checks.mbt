///|
/// Checks against the CPU rasterizer. The names follow the checks of the C
/// renderer in `examples/smoke/native_vrt`, which this renderer has to match.

///|
/// An image as the CPU rasterizer takes it: id, width, height, pixels.
type TestImage = (Int32, Int32, Int32, Array[Int32])

///|
let clear : @gfx.Color = @gfx.new_color(0.2, 0.4, 0.6, 1.0)

///|
let white : Array[Int32] = [255, 255, 255, 255]

///|
/// Fail when the last frame differs from `commands` drawn on the CPU by more
/// than `tolerance`. 8-bit rounding can differ by a step per blended layer.
fn expect_frame(
  renderer : Renderer,
  commands : Array[@gfx.DrawTrianglesCommand],
  images~ : Array[TestImage] = [],
  tolerance~ : Int32 = 1,
) -> Unit raise {
  let width = renderer.width
  let height = renderer.height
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
  guard renderer.read_pixels(0, 0, width, height) is Some(actual) else {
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
  renderer : Renderer,
  commands : Array[@gfx.DrawTrianglesCommand],
  images~ : Array[TestImage] = [],
  tolerance~ : Int32 = 1,
) -> Unit raise {
  renderer.render(commands, clear)
  expect_frame(renderer, commands, images~, tolerance~)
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
fn check_many_triangles(renderer : Renderer) -> Unit raise {
  check_scene(renderer, many_triangles())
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
fn check_blend_modes(renderer : Renderer) -> Unit raise {
  check_scene(renderer, blend_modes(), tolerance=2)
}

///|
/// Tinted and translucent texels keep their colors, an image nobody registered
/// is white, and an untextured command does not pick up image 0.
fn check_texture_colors(renderer : Renderer) -> Unit raise {
  let checker = [
    255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 128, 255, 255, 255, 0,
  ]
  let images : Array[TestImage] = [
    (0, 1, 1, [0, 0, 0, 255]),
    (41, 2, 2, checker),
  ]
  for image in images {
    let (id, width, height, pixels) = image
    renderer.images.register(id, width, height, pixels)
  }
  check_scene(
    renderer,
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
fn check_patches_accumulate(renderer : Renderer) -> Unit raise {
  let old = gradient(0)
  let new = gradient(50)
  let commands = [quad(40.0, 40.0, 160.0, 160.0, white, image=42)]
  renderer.images.register(42, 4, 4, old)
  check_scene(renderer, commands, images=[(42, 4, 4, old)])
  let expected = old.copy()
  for
    rect in ([(1, 0, 2, 1), (3, 2, 9, 9)] : Array[(Int32, Int32, Int32, Int32)]) {
    let (x, y, width, height) = rect
    assert_true(renderer.images.patch(42, 4, 4, { x, y, width, height, }, new))
    for row in y..<@cmp.minimum(y + height, 4) {
      for column in x..<@cmp.minimum(x + width, 4) {
        for channel in 0..<4 {
          let i = (row * 4 + column) * 4 + channel
          expected[i] = new[i]
        }
      }
    }
  }
  check_scene(renderer, commands, images=[(42, 4, 4, expected)])
}

///|
/// The same id shows a palette, then an image, then an image of another size,
/// then nothing.
fn check_images_replaced(renderer : Renderer) -> Unit raise {
  let commands = [quad(40.0, 40.0, 160.0, 160.0, white, image=43)]
  let palette = [
    10, 20, 30, 255, 200, 20, 30, 255, 10, 200, 30, 255, 10, 20, 200, 255,
  ]
  renderer.images.register_palette(43, palette)
  check_scene(renderer, commands, images=[(43, 2, 2, palette)])
  renderer.images.register(43, 4, 4, gradient(0))
  check_scene(renderer, commands, images=[(43, 4, 4, gradient(0))])
  // 65 texels wide, so that rows are not a multiple of 256 bytes.
  let wide = Array::makei(65 * 3 * 4, i => {
    if i % 4 == 3 {
      255
    } else {
      i * 7 % 256
    }
  })
  renderer.images.register(43, 65, 3, wide)
  // One screen pixel per texel, as sampling between texels may round either way.
  let x = grid_width.to_double() / renderer.width.to_double()
  let y = grid_height.to_double() / renderer.height.to_double()
  let texels = [quad(40.0 * x, 40.0 * y, 65.0 * x, 3.0 * y, white, image=43)]
  check_scene(renderer, texels, images=[(43, 65, 3, wide)])
  renderer.images.clear()
  check_scene(renderer, commands)
  assert_eq(renderer.textures.length(), 0)
  renderer.images.register(43, 65, 3, wide)
  check_scene(renderer, texels, images=[(43, 65, 3, wide)])
}

///|
/// Pipelines follow blend state, not color.
fn check_pipeline_count(renderer : Renderer) -> Unit raise {
  renderer.render([quad(0.0, 0.0, 10.0, 10.0, white)], clear)
  let before = renderer.pipelines.length()
  renderer.render(
    Array::makei(200, i => {
      quad(i.to_double(), 0.0, 1.0, 10.0, [i, 255 - i, 7, 255])
    }),
    clear,
  )
  assert_eq(renderer.pipelines.length(), before)
}

///|
/// Frames nobody reads never wait for the GPU; a read frame waits once.
fn check_readback_on_demand(renderer : Renderer) -> Unit raise {
  let before = renderer.readback_waits
  for i in 0..<10 {
    renderer.render([quad(0.0, 0.0, 320.0, 240.0, [i * 20, 0, 0, 255])], clear)
  }
  assert_eq(renderer.readback_waits, before)
  assert_eq(renderer.read_pixels(100, 100, 1, 1), Some([180, 0, 0, 255]))
  assert_eq(renderer.read_pixels(-5, 200, 1, 1), Some([180, 0, 0, 255]))
  assert_eq(renderer.readback_waits, before + 1)
  // Parts are clipped to the frame.
  let corner = renderer.read_pixels(renderer.width - 2, 0, 10, 1)
  assert_eq(corner.map(pixels => pixels.length()), Some(8))
  assert_eq(renderer.read_pixels(renderer.width, 0, 1, 1), None)
}

///|
/// 3D vertices are not readable as 2D: leave the frame alone and count them.
fn check_3d_commands_skipped(renderer : Renderer) -> Unit raise {
  let before = renderer.plan.skipped
  let mesh = quad(0.0, 0.0, 320.0, 240.0, [255, 0, 0, 255], stride=8)
  check_scene(renderer, [quad(10.0, 10.0, 50.0, 50.0, [255, 255, 0, 255]), mesh])
  assert_eq(renderer.plan.skipped, before + 1)
}

///|
/// Positions alone draw the image with fixed UVs, and triangles that reference
/// a missing vertex are left out.
fn check_incomplete_geometry(renderer : Renderer) -> Unit raise {
  let pixels = gradient(0)
  renderer.images.register(44, 4, 4, pixels)
  let corners = [0.0, 0.5, -0.5, -0.5, 0.5, -0.5]
  renderer.render(
    [
      command(corners, [0, 1, 2], white, image=44),
      command(corners, [0, 1, 3, -1, 1, 2], [255, 0, 0, 255]),
      command([], [], [255, 0, 0, 255]),
    ],
    clear,
  )
  expect_frame(
    renderer,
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
fn check_failed_frame(renderer : Renderer) -> Unit raise {
  let size = renderer.device.limits_max_texture_dimension_2d_u32() + 1U
  let width = size.reinterpret_as_int()
  renderer.images.register(45, width, 1, Array::make(width * 4, 255))
  let mut failed = false
  renderer.render([quad(0.0, 0.0, 10.0, 10.0, white, image=45)], clear) catch {
    _ => failed = true
  }
  assert_true(failed)
  assert_eq(renderer.read_pixels(0, 0, 1, 1), None)
  check_scene(renderer, [quad(0.0, 0.0, 10.0, 10.0, white)])
}

///|
fn check_vsync_toggle(renderer : Renderer) -> Unit raise {
  renderer.set_vsync(!renderer.vsync)
  check_scene(renderer, blend_modes(), tolerance=2)
  renderer.set_vsync(!renderer.vsync)
  check_scene(renderer, many_triangles())
}

///|
/// Run every check and return how many failed.
fn run_checks(renderer : Renderer, title : String) -> Int32 {
  let checks : Array[(String, (Renderer) -> Unit raise)] = [
    ("many_triangles", check_many_triangles),
    ("blend_modes", check_blend_modes),
    ("texture_colors", check_texture_colors),
    ("patches_accumulate", check_patches_accumulate),
    ("images_replaced", check_images_replaced),
    ("pipeline_count", check_pipeline_count),
    ("readback_on_demand", check_readback_on_demand),
    ("3d_commands_skipped", check_3d_commands_skipped),
    ("incomplete_geometry", check_incomplete_geometry),
    ("failed_frame", check_failed_frame),
    ("vsync_toggle", check_vsync_toggle),
  ]
  let mut failed = 0
  for check in checks {
    let (name, run) = check
    try {
      run(renderer)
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
