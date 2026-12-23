///|
/// Scenes are laid out on this grid and stretched over the surface.
let grid_width = 320

///|
let grid_height = 240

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
    @gfx.new_shader_handle(1, @gfx.default_builtin_shader_source()),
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
fn run_bench(vsync : Bool) -> Unit raise {
  let window = @glfw.create_window(grid_width, grid_height, "wgpu_mbt 2D")
  let renderer = Renderer::new(
    window,
    grid_width,
    grid_height,
    Images::new(),
    vsync~,
  )
  print_adapter(renderer)
  report_frame_times(
    "wgpu_mbt",
    @glfw.poll_events,
    commands => renderer.render(commands, clear),
    () => renderer.device.poll(wait=true) |> ignore,
  )
  renderer.release()
  @glfw.destroy_window(window)
}

///|
fn print_adapter(renderer : Renderer) -> Unit {
  println(
    "adapter: \{renderer.adapter.info_device()} backend=\{renderer.adapter.info_backend_type_u32()}",
  )
}

///|
/// Checks that need no display: the window stays hidden.
fn run_hidden_checks() -> Int32 raise {
  let window = @glfw.create_hidden_window(grid_width, grid_height)
  // Registered before the renderer exists, as games do while loading.
  let images = Images::new()
  images.register(40, 4, 4, gradient(0))
  let renderer = Renderer::new(window, grid_width, grid_height, images)
  print_adapter(renderer)
  check_scene(renderer, [quad(40.0, 40.0, 160.0, 160.0, white, image=40)], images=[
    (40, 4, 4, gradient(0)),
  ])
  let mut failed = run_checks(renderer, "hidden")
  renderer.release()
  let renderer = Renderer::new(
    window,
    grid_width,
    grid_height,
    Images::new(),
    srgb=true,
  )
  if is_srgb(renderer.format) {
    try {
      // Blending happens in linear light there, so only opaque colors match.
      check_scene(renderer, many_triangles(), tolerance=2)
      println("PASS hidden srgb_surface")
    } catch {
      error => {
        failed += 1
        println("FAIL hidden srgb_surface: \{error}")
      }
    }
  } else {
    println("SKIP hidden srgb_surface: the surface has no sRGB format")
  }
  renderer.release()
  @glfw.destroy_window(window)
  failed
}

///|
fn run() -> Unit raise {
  guard @glfw.glfw_init() else { fail("glfwInit failed") }
  let args = @env.args()
  if args.contains("--bench") {
    run_bench(!args.contains("--no-vsync"))
    @glfw.terminate()
    return
  }
  let mut failed = run_hidden_checks()
  let window = @glfw.create_window(grid_width, grid_height, "wgpu_mbt 2D")
  let renderer = Renderer::new(window, grid_width, grid_height, Images::new())
  // Rows are not a multiple of 256 bytes, and multiples of 32 keep the edges of
  // the scenes off pixel centers, where the rasterizers may round differently.
  let (width, height) = (352, 288)
  set_window_size(window, width, height)
  wait_for_size(window, width, height)
  renderer.resize(width, height)
  failed += run_checks(renderer, "\{width}x\{height}")
  // Keep the last scene on screen so that a screenshot of the display shows
  // what was presented, not what was rendered.
  println("showing blend_modes")
  let start = @bench.monotonic_clock_start()
  while @bench.monotonic_clock_end(start) < 6000000.0 {
    @glfw.poll_events()
    renderer.render(blend_modes(), clear)
  }
  renderer.release()
  @glfw.destroy_window(window)
  @glfw.terminate()
  if failed > 0 {
    fail("\{failed} checks failed")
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
