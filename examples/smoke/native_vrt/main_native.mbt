///|
let vrt_width : Int32 = grid_width

///|
let vrt_height : Int32 = grid_height

///|
let max_diff_ratio : Double = 0.01

///|
struct VrtResult {
  passed : Bool
  diff_ratio : Double
  message : String
}

///|
/// Read the full readback framebuffer as an Array[Int] (RGBA).
fn read_full_framebuffer() -> Array[Int32]? {
  @wgpu_native.runtime_read_pixels(0, 0, vrt_width, vrt_height)
}

///|
fn baseline_path(name : String) -> String {
  "baselines/" + name + ".png"
}

///|
/// Load a baseline from the baselines/ directory.
fn load_baseline(name : String) -> @image.ImageData? {
  match @wgpu_native.read_file_bytes(baseline_path(name)) {
    None => None
    Some(data) => Some(@image.decode_png(data)) catch { _ => None }
  }
}

///|
/// Save the current readback to the baselines/ directory.
///
/// PNG rather than BMP so the baselines are directly consumable by the image
/// tooling (`vlmkit diff png`, `check palette`, `scripts/ui-integrity-gate.mjs`
/// alongside a snapshot) instead of needing a conversion step first.
fn save_baseline(name : String) -> Bool {
  match read_full_framebuffer() {
    None => false
    Some(pixels) =>
      match @capture.encode_rgba8_png(vrt_width, vrt_height, pixels) {
        Some(png) => @wgpu_native.write_file_bytes(baseline_path(name), png)
        None => false
      }
  }
}

///|
/// Compare rendered framebuffer against baseline.
fn compare_snapshot(name : String, pixels : Array[Int32]) -> VrtResult {
  let baseline = load_baseline(name)
  match baseline {
    None =>
      {
        passed: false,
        diff_ratio: 1.0,
        message: "baseline not found: " + baseline_path(name),
      }
    Some(img) => {
      if img.width != vrt_width || img.height != vrt_height {
        return {
          passed: false,
          diff_ratio: 1.0,
          message: "baseline size mismatch: expected " +
          vrt_width.to_string() +
          "x" +
          vrt_height.to_string() +
          ", got " +
          img.width.to_string() +
          "x" +
          img.height.to_string(),
        }
      }
      // pixelmatch 0.4 changed `Image.data` to `FixedArray[Int]` so the native
      // path can hand the buffer straight to C; both sides are packed here.
      let baseline_pixels : FixedArray[Int32] = FixedArray::make(
        img.width * img.height * 4,
        0,
      )
      for i in 0..<baseline_pixels.length() {
        baseline_pixels[i] = img.data[i].to_int()
      }
      let captured_pixels : FixedArray[Int32] = FixedArray::make(
        pixels.length(),
        0,
      )
      for i in 0..<pixels.length() {
        captured_pixels[i] = pixels[i]
      }
      let img1 : @pixelmatch.Image = {
        width: vrt_width,
        height: vrt_height,
        data: captured_pixels,
      }
      let img2 : @pixelmatch.Image = {
        width: vrt_width,
        height: vrt_height,
        data: baseline_pixels,
      }
      let opts = @pixelmatch.Options::default()
      let ratio = @pixelmatch.match_ratio(img1, img2, opts)
      let diff_ratio = 1.0 - ratio
      if diff_ratio <= max_diff_ratio {
        { passed: true, diff_ratio, message: "OK", }
      } else {
        let report = @pixelmatch.diff_report(img1, img2, opts)
        {
          passed: false,
          diff_ratio,
          message: "diff " +
          (diff_ratio * 100.0).to_string() +
          "% exceeds threshold\n" +
          report.to_compact(),
        }
      }
    }
  }
}

///|
/// Draw a stored image's scene and compare it, or store it when `update` is set.
fn check_baseline(
  name : String,
  background : @gfx.Color,
  commands : Array[@gfx.DrawTrianglesCommand],
  update : Bool,
) -> Bool {
  let drawn = @native_hooks.render_frame_from_commands(
    commands,
    background.r,
    background.g,
    background.b,
    background.a,
  )
  if !drawn {
    println("FAIL \{name}: the frame was not drawn")
    return false
  }
  if update {
    let saved = save_baseline(name)
    println("\{if saved { "updated" } else { "FAIL" }} \{baseline_path(name)}")
    return saved
  }
  guard read_full_framebuffer() is Some(pixels) else {
    println("FAIL \{name}: readback failed")
    return false
  }
  let result = compare_snapshot(name, pixels)
  if result.passed {
    println("PASS \{name} (diff=\{result.diff_ratio * 100.0}%)")
  } else {
    println("FAIL \{name}: \{result.message}")
  }
  result.passed
}

///|
/// How many of the stored images differ.
fn check_baselines(update : Bool) -> Int32 {
  let mut failed = 0
  for
    case in (
      [
        ("clear_red", @gfx.new_color(0.8, 0.2, 0.1, 1.0), []),
        (
          "triangle",
          @gfx.new_color(0.0, 0.0, 0.0, 1.0),
          [
            command([0.0, 0.5, -0.5, -0.5, 0.5, -0.5], [0, 1, 2], [
              255, 0, 0, 255,
            ]),
          ],
        ),
      ] : Array[(String, @gfx.Color, Array[@gfx.DrawTrianglesCommand])]) {
    let (name, background, commands) = case
    if !check_baseline(name, background, commands, update) {
      failed += 1
    }
  }
  failed
}

///|
fn open_hidden(srgb~ : Bool = false) -> Unit raise {
  guard @wgpu_native.ensure_headless_runtime_context(
    grid_width,
    grid_height,
    srgb~,
  ) else {
    fail("the hidden window could not be opened")
  }
  println(
    "adapter: \{@wgpu_native.runtime_adapter_name().unwrap_or("unknown")}",
  )
}

///|
/// The format used where the surface offers no other. Blending happens in linear
/// light there, so only opaque colors match.
fn check_srgb_surface() -> Int32 raise {
  open_hidden(srgb=true)
  let failed = if !@wgpu_native.runtime_surface_is_srgb() {
    println("SKIP hidden srgb_surface: the surface has no sRGB format")
    0
  } else {
    try {
      check_scene(many_triangles(), tolerance=2)
      println("PASS hidden srgb_surface")
      0
    } catch {
      error => {
        println("FAIL hidden srgb_surface: \{error}")
        1
      }
    }
  }
  @native_hooks.shutdown_context()
  failed
}

///|
/// The window system applies a resize later, so wait for it.
fn resize_window(width : Int32, height : Int32) -> Unit raise {
  @wgpu_native.runtime_set_window_size(width, height)
  let start = @bench.monotonic_clock_start()
  while @bench.monotonic_clock_end(start) < 2000000.0 {
    @native_hooks.poll_events()
    if @wgpu_native.runtime_window_size(0, 0) == (width, height) {
      frame_size.val = (width, height)
      return
    }
  }
  fail("the window did not become \{width}x\{height}")
}

///|
/// The same checks in a visible window after a resize. Keeps the last scene on
/// screen, so that a screenshot of the display shows what was presented and not
/// only what was rendered.
fn check_visible_window() -> Int32 raise {
  open_visible()
  // Rows are not a multiple of 256 bytes, and multiples of 32 keep the edges of
  // the scenes off pixel centers, where the rasterizers may round differently.
  resize_window(352, 288)
  let failed = run_checks("352x288")
  println("showing blend_modes")
  let start = @bench.monotonic_clock_start()
  while @bench.monotonic_clock_end(start) < 6000000.0 {
    @native_hooks.poll_events()
    render(blend_modes())
  }
  @native_hooks.shutdown_context()
  failed
}

///|
fn open_visible() -> Unit raise {
  guard @native_hooks.initialize_context(grid_width, grid_height, "native_vrt") else {
    fail("the window could not be opened")
  }
}

///|
fn run() -> Unit raise {
  let args = @env.args()
  if args.contains("--bench") {
    @wgpu_native.runtime_set_vsync_enabled(!args.contains("--no-vsync"))
    |> ignore
    open_visible()
    report_frame_times()
    @native_hooks.shutdown_context()
    return
  }
  // `just native-vrt-update` leaves this file.
  let update = @wgpu_native.read_file_bytes(".update_baselines") != None
  // Registered before there is a window, as games do while loading.
  @wgpu_native.runtime_register_source_image_rgba8(40, 4, 4, gradient(0))
  open_hidden()
  let mut failed = check_baselines(update)
  if !update {
    check_scene([quad(40.0, 40.0, 160.0, 160.0, white, image=40)], images=[
      (40, 4, 4, gradient(0)),
    ])
    failed += run_checks("hidden")
  }
  @native_hooks.shutdown_context()
  if !update {
    failed += check_srgb_surface()
    if args.contains("--window") {
      failed += check_visible_window()
    }
  }
  if failed > 0 {
    fail("\{failed} checks failed")
  }
  println("ok")
}

///|
fn main {
  run() catch {
    error => abort("native_vrt: \{error}")
  }
}
