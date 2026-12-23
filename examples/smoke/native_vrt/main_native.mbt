///|
let vrt_width : Int32 = 320

///|
let vrt_height : Int32 = 240

///|
let max_diff_ratio : Double = 0.01

///|
struct VrtResult {
  name : String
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
        name,
        passed: false,
        diff_ratio: 1.0,
        message: "baseline not found: " + baseline_path(name),
      }
    Some(img) => {
      if img.width != vrt_width || img.height != vrt_height {
        return {
          name,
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
        { name, passed: true, diff_ratio, message: "OK", }
      } else {
        let report = @pixelmatch.diff_report(img1, img2, opts)
        {
          name,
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
fn test_clear_color() -> VrtResult {
  let name = "clear_red"
  let _ = @wgpu_native.runtime_render_frame_with_plan(0.8, 0.2, 0.1, 1.0, 0)
  match read_full_framebuffer() {
    None =>
      { name, passed: false, diff_ratio: 1.0, message: "readback failed", }
    Some(pixels) => compare_snapshot(name, pixels)
  }
}

///|
fn test_triangle() -> VrtResult {
  let name = "triangle"
  let _ = @wgpu_native.runtime_render_frame_with_plan(0.0, 0.0, 0.0, 1.0, 1)
  match read_full_framebuffer() {
    None =>
      { name, passed: false, diff_ratio: 1.0, message: "readback failed", }
    Some(pixels) => compare_snapshot(name, pixels)
  }
}

///|
fn run_bench() -> Unit {
  if !@native_hooks.initialize_context(
      vrt_width, vrt_height, "native_vrt bench",
    ) {
    abort("native_vrt: context initialization failed")
  }
  report_frame_times(
    "c",
    @native_hooks.poll_events,
    commands => render(commands),
    () => {
      // Reading a pixel is the only wait this renderer offers. It also copies
      // the frame out, which the no-triangle case includes.
      guard @wgpu_native.runtime_read_pixels(0, 0, 1, 1) is Some(_) else {
        fail("readback failed")
      }
    },
  ) catch {
    error => abort("native_vrt: \{error}")
  }
  @native_hooks.shutdown_context()
}

///|
fn main {
  if @env.args().contains("--bench") {
    run_bench()
    return
  }
  // Check for update mode: touch .update_baselines to regenerate
  let update = @wgpu_native.read_file_bytes(".update_baselines") != None
  if !@native_hooks.initialize_headless_context(vrt_width, vrt_height) {
    abort("native_vrt: headless context initialization failed")
  }
  let baseline_tests : Array[() -> VrtResult] = [
    test_clear_color, test_triangle,
  ]
  let mut failed = 0
  if update {
    println("Updating baselines...")
    for test_fn in baseline_tests {
      let result = test_fn()
      if save_baseline(result.name) {
        println("  updated: " + baseline_path(result.name))
      } else {
        println("  FAIL: could not save " + baseline_path(result.name))
      }
    }
    println("Done. Remove .update_baselines to run tests.")
  } else {
    let tests = baseline_tests +
      [
        test_many_triangles, test_blend_modes, test_texture_colors, test_patches_accumulate,
        test_pipeline_count, test_readback_on_demand, test_3d_commands_are_skipped,
      ]
    let mut passed = 0
    let results : Array[VrtResult] = []
    for test_fn in tests {
      let result = test_fn()
      results.push(result)
      if result.passed {
        passed += 1
      } else {
        failed += 1
      }
    }
    println("")
    for result in results {
      if result.passed {
        println(
          "  PASS: " +
          result.name +
          " (diff=" +
          (result.diff_ratio * 100.0).to_string() +
          "%)",
        )
      } else {
        println("  FAIL: " + result.name + " - " + result.message)
      }
    }
    println("")
    println(
      "Results: " +
      passed.to_string() +
      " passed, " +
      failed.to_string() +
      " failed",
    )
  }
  @native_hooks.shutdown_context()
  if failed > 0 {
    abort("native_vrt: \{failed} check(s) failed")
  }
}
