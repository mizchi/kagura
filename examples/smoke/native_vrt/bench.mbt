///|
fn median(times : Array[Double]) -> Double {
  times.sort()
  times[times.length() / 2]
}

///|
fn in_ms(value : Double) -> String {
  ((value * 1000.0).round() / 1000.0).to_string()
}

///|
/// Print the median cost of a frame. `cpu` leaves out waiting for the display,
/// which some systems do even without vsync. `gpu` is the shortest time
/// from submitting a frame until the GPU is done, as many of them also wait for
/// the display. It is measured on its own, since waiting changes the CPU times.
fn report_case(
  name : String,
  commands : Array[@gfx.DrawTrianglesCommand],
) -> Unit raise {
  let interval = []
  let cpu = []
  let record = []
  let prepare = []
  let encode = []
  let gpu = []
  for wait in [false, true] {
    let start = @bench.monotonic_clock_start()
    // The first frames create buffers and pipelines.
    for frame = 0
        frame < 15 || @bench.monotonic_clock_end(start) < 600000.0
        frame = frame + 1 {
      @native_hooks.poll_events()
      let begin = @bench.monotonic_clock_start()
      render(commands)
      if wait {
        @wgpu_native.runtime_wait_for_gpu()
      }
      let elapsed = @bench.monotonic_clock_end(begin) / 1000.0
      guard @wgpu_native.runtime_frame_timing() is Some(timing) else {
        fail("the frame has no timing")
      }
      if frame >= 5 {
        if wait {
          gpu.push(@services.now_ms() - timing.submitted_at)
        } else {
          interval.push(elapsed)
          cpu.push(timing.record + timing.prepare + timing.encode)
          record.push(timing.record)
          prepare.push(timing.prepare)
          encode.push(timing.encode)
        }
      }
    }
  }
  gpu.sort()
  println(
    "bench \{name}: cpu \{in_ms(median(cpu))} ms (record \{in_ms(median(record))}, prepare \{in_ms(median(prepare))}, encode \{in_ms(median(encode))}), gpu \{in_ms(gpu[0])} ms, frame \{in_ms(median(interval))} ms, \{cpu.length()} frames",
  )
}

///|
/// `count` meshes of `quads` quads each, small on the screen.
fn many_meshes(
  count : Int32,
  quads : Int32,
  register~ : Bool,
) -> Array[@gfx.DrawTrianglesCommand] {
  Array::makei(count, i => {
    let vertices = []
    let indices = []
    for _ in 0..<quads {
      let x = (i % 10).to_double() * 30.0
      let y = (i / 10 % 10).to_double() * 20.0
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
  report_case("mesh-vertices=200000", many_meshes(100, 500, register=false))
  report_case(
    "static-mesh-vertices=200000",
    many_meshes(100, 500, register=true),
  )
  // Little to draw, so this is the cost of a command.
  report_case("static-mesh-commands=2000", many_meshes(2000, 1, register=true))
}
