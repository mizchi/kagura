///|
/// Scenes are laid out on this grid and stretched over the surface.
let grid_width = 320

///|
let grid_height = 240

///|
fn quad(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rgba : Array[Int32],
  blend~ : @gfx.BlendMode = Alpha,
  image~ : Int32 = 0,
) -> @gfx.DrawTrianglesCommand {
  let left = x / grid_width.to_double() * 2.0 - 1.0
  let right = (x + w) / grid_width.to_double() * 2.0 - 1.0
  let top = 1.0 - y / grid_height.to_double() * 2.0
  let bottom = 1.0 - (y + h) / grid_height.to_double() * 2.0
  @gfx.new_draw_triangles_command(
    @gfx.new_image_handle(0, grid_width, grid_height),
    @gfx.new_shader_handle(1, @gfx.default_builtin_shader_source()),
    [],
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
    vertex_stride_hint=4,
  )
}

///|
let checker : Array[Int32] = [
  255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 128, 255, 255, 255, 0,
]

///|
fn scene(name : String) -> Array[@gfx.DrawTrianglesCommand] {
  let commands = []
  match name {
    "many_triangles" =>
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
    "blend_modes" => {
      let maximum : @gfx.BlendMode = Custom({
        src_factor_rgb: One,
        dst_factor_rgb: One,
        op_rgb: Max,
        src_factor_alpha: One,
        dst_factor_alpha: One,
        op_alpha: Max,
      })
      for
        i, mode in (
          [Copy, Alpha, Add, Multiply, maximum] : Array[@gfx.BlendMode]) {
        let x = i.to_double() * 60.0 + 10.0
        commands.push(quad(x, 20.0, 40.0, 80.0, [200, 80, 40, 255]))
        commands.push(
          quad(x, 60.0, 40.0, 120.0, [90, 160, 220, 128], blend=mode),
        )
      }
    }
    _ => {
      commands.push(
        quad(20.0, 20.0, 80.0, 80.0, [255, 255, 255, 255], image=41),
      )
      commands.push(
        quad(120.0, 20.0, 80.0, 80.0, [255, 128, 64, 200], image=41),
      )
      commands.push(
        quad(220.0, 20.0, 80.0, 80.0, [30, 200, 120, 255], image=9999),
      )
    }
  }
  commands
}

///|
/// Pixels that differ from the CPU rasterizer by more than `tolerance`.
fn differing_pixels(
  actual : Array[Int32],
  width : Int32,
  height : Int32,
  commands : Array[@gfx.DrawTrianglesCommand],
  tolerance : Int32,
) -> Int32 {
  let target = @raster.RasterTarget::new(width, height)
  target.register_texture(41, 2, 2, checker)
  target.clear(@gfx.new_color(0.2, 0.4, 0.6, 1.0))
  for command in commands {
    target.draw_command(command) |> ignore
  }
  let expected = target.read_rect(0, 0, width, height)
  let mut different = 0
  for pixel in 0..<(width * height) {
    for channel in 0..<4 {
      let i = pixel * 4 + channel
      if (actual[i] - expected[i]).abs() > tolerance {
        different += 1
        break
      }
    }
  }
  different
}

///|
#borrow(window)
extern "C" fn set_window_size(
  window : @glfw.GLFWwindow,
  width : Int32,
  height : Int32,
) = "glfwSetWindowSize"

///|
/// The window system applies a resize later, so wait for it.
fn wait_for_size(
  window : @glfw.GLFWwindow,
  width : Int32,
  height : Int32,
) -> Unit raise {
  let start = @bench.monotonic_clock_start()
  while @bench.monotonic_clock_end(start) < 2000000.0 {
    @glfw.poll_events()
    let size = @glfw.get_framebuffer_size(window)
    if size.width == width && size.height == height {
      return
    }
  }
  fail("the window did not become \{width}x\{height}")
}

///|
fn run() -> Unit raise {
  guard @glfw.glfw_init() else { fail("glfwInit failed") }
  let window = @glfw.create_window(grid_width, grid_height, "wgpu_mbt 2D")
  let renderer = Renderer::new(window, grid_width, grid_height)
  println(
    "adapter: \{renderer.adapter.info_device()} backend=\{renderer.adapter.info_backend_type_u32()}",
  )
  renderer.register_texture(41, 2, 2, checker)
  let clear : Array[Float] = [0.2, 0.4, 0.6, 1.0]
  let mut failed = 0
  for size in [(grid_width, grid_height), (448, 300)] {
    let (width, height) = size
    if width != grid_width {
      set_window_size(window, width, height)
      wait_for_size(window, width, height)
      renderer.resize(width, height)
    }
    for name in ["many_triangles", "texture_colors", "blend_modes"] {
      let commands = scene(name)
      let pixels = renderer.render(commands, clear, read=true)
      let different = differing_pixels(pixels, width, height, commands, 2)
      println(
        "\{name} \{width}x\{height}: \{different} pixels differ from the CPU rasterizer",
      )
      if different > 0 {
        failed += 1
      }
    }
  }
  for colors in [1, 100] {
    let commands = Array::makei(2000, i => {
      quad((i % 80).to_double() * 4.0, (i / 80).to_double() * 4.0, 4.0, 4.0, [
        i % colors * 2,
        80,
        120,
        255,
      ])
    })
    renderer.render(commands, clear) |> ignore
    let start = @bench.monotonic_clock_start()
    for _ in 0..<120 {
      @glfw.poll_events()
      renderer.render(commands, clear) |> ignore
    }
    let elapsed = @bench.monotonic_clock_end(start) / 1000.0
    println("4000 triangles, \{colors} colors: \{elapsed / 120.0} ms/frame")
  }
  // Keep the last scene on screen so that a screenshot of the display shows
  // what was presented, not what was rendered.
  let commands = scene("blend_modes")
  println("showing blend_modes")
  let start = @bench.monotonic_clock_start()
  while @bench.monotonic_clock_end(start) < 6000000.0 {
    @glfw.poll_events()
    renderer.render(commands, clear) |> ignore
  }
  @glfw.destroy_window(window)
  @glfw.terminate()
  if failed > 0 {
    fail("\{failed} scenes differ")
  }
  println("ok")
}

///|
fn main {
  run() catch {
    error => {
      println("error: \{error}")
      panic()
    }
  }
}
