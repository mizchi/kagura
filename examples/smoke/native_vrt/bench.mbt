///|
/// Print how long `commands` take per frame: once only submitted, as games do,
/// and once also waiting for the GPU.
fn report_case(
  name : String,
  commands : Array[@gfx.DrawTrianglesCommand],
) -> Unit raise {
  for wait in [false, true] {
    let times = []
    let start = @bench.monotonic_clock_start()
    // The first frames create buffers and pipelines.
    for frame = 0
        frame < 15 || @bench.monotonic_clock_end(start) < 1500000.0
        frame = frame + 1 {
      @native_hooks.poll_events()
      let begin = @bench.monotonic_clock_start()
      render(commands)
      if wait {
        @wgpu_native.runtime_wait_for_gpu()
      }
      if frame >= 5 {
        times.push(@bench.monotonic_clock_end(begin) / 1000.0)
      }
    }
    times.sort()
    let kind = if wait { "gpu-finished" } else { "submitted" }
    println(
      "bench \{name} \{kind}: median \{times[times.length() / 2]} ms, p95 \{times[times.length() * 95 / 100]} ms, \{times.length()} frames",
    )
  }
}

///|
/// 100 meshes of 2,000 vertices each, small on the screen.
fn many_meshes(register~ : Bool) -> Array[@gfx.DrawTrianglesCommand] {
  Array::makei(100, i => {
    let vertices = []
    let indices = []
    for _ in 0..<500 {
      let x = (i % 10).to_double() * 30.0
      let y = (i / 10).to_double() * 20.0
      let first = vertices.length() / 8
      vertices.append(mesh_vertices(x, y, 4.0, 4.0, 0.5))
      indices.append(front.map(index => first + index))
    }
    if register {
      @wgpu_native.runtime_register_static_geometry(vertices, indices)
    }
    mesh(vertices, indices, green)
  })
}

///|
/// The case without triangles is the cost of showing a frame: subtract it to
/// compare drawing.
fn report_frame_times() -> Unit raise {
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
    report_case("triangles=\{quads * 2}", commands)
  }
  report_case("mesh-vertices=200000", many_meshes(register=false))
  report_case("static-mesh-vertices=200000", many_meshes(register=true))
}
