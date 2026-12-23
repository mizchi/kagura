///|
/// Frame times of one native renderer. `native_vrt` and `wgpu_mbt_2d` hold the
/// same copy of this file, because their wgpu-native versions cannot be linked
/// into one executable; `scripts/native-bench.test.mjs` keeps them equal.
///
/// Per case it reports a frame that is only submitted, as games do, and one
/// that also waits for the GPU. The case without triangles is the cost of
/// showing a frame: subtract it to compare drawing.
fn report_frame_times(
  name : String,
  poll_events : () -> Unit,
  render : (Array[@gfx.DrawTrianglesCommand]) -> Unit raise,
  wait_for_gpu : () -> Unit raise,
) -> Unit raise {
  for quads in [0, 2000, 20000] {
    let commands = Array::makei(quads, i => {
      quad(
        (i % 80).to_double() * 4.0,
        (i / 80 % 60).to_double() * 4.0,
        4.0,
        4.0,
        [i % 100 * 2, 80, 120, 255],
      )
    })
    for wait in [false, true] {
      let times = []
      let start = @bench.monotonic_clock_start()
      // The first frames create buffers and pipelines.
      for frame = 0
          frame < 15 || @bench.monotonic_clock_end(start) < 1500000.0
          frame = frame + 1 {
        poll_events()
        let begin = @bench.monotonic_clock_start()
        render(commands)
        if wait {
          wait_for_gpu()
        }
        if frame >= 5 {
          times.push(@bench.monotonic_clock_end(begin) / 1000.0)
        }
      }
      times.sort()
      let kind = if wait { "gpu-finished" } else { "submitted" }
      println(
        "bench \{name} triangles=\{quads * 2} \{kind}: median \{times[times.length() / 2]} ms, p95 \{times[times.length() * 95 / 100]} ms, \{times.length()} frames",
      )
    }
  }
}
