///|
/// Checks of the native 2D path against the CPU rasterizer. Both get the same
/// commands, so a wrong color, blend, texture or a dropped triangle shows up as
/// a pixel difference without a stored image.

///|
let screen_dst : @gfx.ImageHandle = @gfx.new_image_handle(
  0, vrt_width, vrt_height,
)

///|
let builtin_shader : @gfx.ShaderHandle = @gfx.new_shader_handle(
  1,
  @gfx.default_builtin_shader_source(),
)

///|
fn check(name : String, passed : Bool, message : String) -> VrtResult {
  { name, passed, diff_ratio: if passed { 0.0 } else { 1.0 }, message, }
}

///|
/// An axis-aligned quad in pixels, tinted with 0-255 channels.
fn quad(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rgba : Array[Int32],
  blend~ : @gfx.BlendMode = Alpha,
  image~ : Int32 = 0,
  stride~ : Int32 = 4,
) -> @gfx.DrawTrianglesCommand {
  let left = x / vrt_width.to_double() * 2.0 - 1.0
  let right = (x + w) / vrt_width.to_double() * 2.0 - 1.0
  let top = 1.0 - y / vrt_height.to_double() * 2.0
  let bottom = 1.0 - (y + h) / vrt_height.to_double() * 2.0
  @gfx.new_draw_triangles_command(
    screen_dst,
    builtin_shader,
    [@gfx.new_dst_region(0, 0, vrt_width, vrt_height, 6)],
    0,
    0,
    0,
    blend,
    [
      left, top, 0.0, 0.0, right, top, 1.0, 0.0, right, bottom, 1.0, 1.0, left, bottom,
      0.0, 1.0,
    ],
    [0, 1, 2, 0, 2, 3],
    if image > 0 {
      [image]
    } else {
      []
    },
    rgba,
    vertex_stride_hint=stride,
  )
}

///|
fn render(commands : Array[@gfx.DrawTrianglesCommand]) -> Unit {
  let _ = @native_hooks.render_frame_from_commands(commands, 0.2, 0.4, 0.6, 1.0)
}

///|
fn render_cpu(
  commands : Array[@gfx.DrawTrianglesCommand],
  textures : Array[(Int32, Int32, Int32, Array[Int32])],
) -> Array[Int32] {
  let target = @raster.RasterTarget::new(vrt_width, vrt_height)
  for texture in textures {
    let (id, width, height, pixels) = texture
    target.register_texture(id, width, height, pixels)
  }
  target.clear(@gfx.new_color(0.2, 0.4, 0.6, 1.0))
  for command in commands {
    let _ = target.draw_command(command)
  }
  target.read_rect(0, 0, vrt_width, vrt_height)
}

///|
/// Compare the GPU frame with the CPU one. 8-bit rounding may differ by a step
/// per blended layer, so callers pass the tolerance they need.
fn compare_with_cpu(
  name : String,
  commands : Array[@gfx.DrawTrianglesCommand],
  textures~ : Array[(Int32, Int32, Int32, Array[Int32])] = [],
  tolerance~ : Int32 = 1,
) -> VrtResult {
  render(commands)
  let expected = render_cpu(commands, textures)
  match read_full_framebuffer() {
    None => check(name, false, "readback failed")
    Some(actual) => {
      let mut different = 0
      let mut first = ""
      for pixel in 0..<(vrt_width * vrt_height) {
        let base = pixel * 4
        let mut worst = 0
        for channel in 0..<4 {
          let delta = (actual[base + channel] - expected[base + channel]).abs()
          if delta > worst {
            worst = delta
          }
        }
        if worst > tolerance {
          if different == 0 {
            first = "first at \{pixel % vrt_width},\{pixel / vrt_width}: gpu \{actual[base]},\{actual[base + 1]},\{actual[base + 2]},\{actual[base + 3]} cpu \{expected[base]},\{expected[base + 1]},\{expected[base + 2]},\{expected[base + 3]}"
          }
          different = different + 1
        }
      }
      check(
        name,
        different == 0,
        "\{different} pixels differ from the CPU rasterizer, \{first}",
      )
    }
  }
}

///|
/// 9,600 triangles over a 4 px grid: more than the old fixed queue of 4,096,
/// with the color changing per quad.
fn test_many_triangles() -> VrtResult {
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  for row in 0..<60 {
    for column in 0..<80 {
      commands.push(
        quad(column.to_double() * 4.0, row.to_double() * 4.0, 4.0, 4.0, [
          column * 3,
          row * 4,
          (column + row) * 37 % 256,
          255,
        ]),
      )
    }
  }
  compare_with_cpu("many_triangles", commands)
}

///|
fn test_blend_modes() -> VrtResult {
  let under = [200, 80, 40, 255]
  let over = [90, 160, 220, 128]
  let maximum : @gfx.BlendMode = Custom({
    src_factor_rgb: One,
    dst_factor_rgb: One,
    op_rgb: Max,
    src_factor_alpha: One,
    dst_factor_alpha: One,
    op_alpha: Max,
  })
  let modes : Array[@gfx.BlendMode] = [Copy, Alpha, Add, Multiply, maximum]
  let commands : Array[@gfx.DrawTrianglesCommand] = []
  for i, mode in modes {
    let x = i.to_double() * 60.0 + 10.0
    commands.push(quad(x, 20.0, 40.0, 80.0, under))
    commands.push(quad(x, 60.0, 40.0, 120.0, over, blend=mode))
  }
  compare_with_cpu("blend_modes", commands, tolerance=2)
}

///|
/// The texture's own colors must survive, tinted and translucent texels
/// included, and an image nobody registered samples as white.
fn test_texture_colors() -> VrtResult {
  let pixels = [
    255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 128, 255, 255, 255, 0,
  ]
  @wgpu_native.runtime_register_source_image_rgba8(41, 2, 2, pixels)
  compare_with_cpu(
    "texture_colors",
    [
      quad(20.0, 20.0, 80.0, 80.0, [255, 255, 255, 255], image=41),
      quad(120.0, 20.0, 80.0, 80.0, [255, 128, 64, 200], image=41),
      quad(220.0, 20.0, 80.0, 80.0, [30, 200, 120, 255], image=9999),
    ],
    textures=[(41, 2, 2, pixels)],
    tolerance=2,
  )
}

///|
/// Two patches between frames: the first must not be lost.
fn test_patches_accumulate() -> VrtResult {
  let pixels = Array::make(4 * 4 * 4, 255)
  @wgpu_native.runtime_register_source_image_rgba8(42, 4, 4, pixels)
  let commands = [
    quad(40.0, 40.0, 160.0, 160.0, [255, 255, 255, 255], image=42),
  ]
  render(commands)
  for corner in [0, 15] {
    pixels[corner * 4 + 1] = 0
    pixels[corner * 4 + 2] = 0
    let _ = @wgpu_native.runtime_patch_source_image_rgba8(
      42,
      4,
      4,
      corner % 4,
      corner / 4,
      1,
      1,
      pixels,
    )
  }
  compare_with_cpu("patches_accumulate", commands, textures=[(42, 4, 4, pixels)])
}

///|
/// Pipelines follow blend state, not color.
fn test_pipeline_count() -> VrtResult {
  render([quad(0.0, 0.0, 10.0, 10.0, [1, 2, 3, 255])])
  let before = @wgpu_native.planned_pipeline_create_count()
  render(
    Array::makei(200, i => {
      quad(i.to_double(), 0.0, 1.0, 10.0, [i, 255 - i, 7, 255])
    }),
  )
  let created = @wgpu_native.planned_pipeline_create_count() - before
  check(
    "pipeline_count",
    created == 0,
    "200 colors compiled \{created} new pipelines",
  )
}

///|
/// Frames nobody reads never wait for the GPU; a read waits once.
fn test_readback_on_demand() -> VrtResult {
  let before = @wgpu_native.readback_resolve_count()
  for i in 0..<10 {
    render([quad(0.0, 0.0, 320.0, 240.0, [i * 20, 0, 0, 255])])
  }
  let idle = @wgpu_native.readback_resolve_count() - before
  let first = @wgpu_native.runtime_read_pixels(100, 100, 1, 1)
  let second = @wgpu_native.runtime_read_pixels(200, 100, 1, 1)
  let waits = @wgpu_native.readback_resolve_count() - before
  check(
    "readback_on_demand",
    idle == 0 &&
    waits == 1 &&
    first == Some([180, 0, 0, 255]) &&
    second == Some([180, 0, 0, 255]),
    "waits without a read: \{idle}, after two reads: \{waits}",
  )
}

///|
/// 3D vertices are not readable as 2D: leave the frame alone and count them.
fn test_3d_commands_are_skipped() -> VrtResult {
  let before = @native_hooks.skipped_draw_command_count()
  let visible = quad(10.0, 10.0, 50.0, 50.0, [255, 255, 0, 255])
  let mesh = quad(0.0, 0.0, 320.0, 240.0, [255, 0, 0, 255], stride=8)
  let result = compare_with_cpu("3d_commands_skipped", [visible, mesh])
  let skipped = @native_hooks.skipped_draw_command_count() - before
  if skipped != 1 {
    check(result.name, false, "counted \{skipped} skipped commands, expected 1")
  } else {
    result
  }
}
