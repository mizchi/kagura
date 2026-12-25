// The MoonBit half of the comparison in `../README.md`: the same commands and the same
// output as `../native`, over the published packages.

///|
fn main {
  let args = @env.args()
  match args[args.length() - 1] {
    "fingerprint" => fingerprint()
    "bench" => bench()
    _ => println("usage: moonbit fingerprint|bench")
  }
}

///|
fn fingerprint() -> Unit {
  for scene in fingerprint_scenes {
    let mut world = build(scene.kind, scene.count)
    for frame in 0..<scene.frames {
      world = drive(world, scene.kind, frame)
      world.step(dt)
      if (frame + 1) % 30 == 0 {
        let contacts = world.contact_cache.length()
        let asleep = sleeping_count(world)
        println(
          "\{scene.name} frame=\{frame + 1} contacts=\{contacts} asleep=\{asleep} \{hex(hash_world(world))}",
        )
      }
    }
  }
  println("random \{hex(hash_random())}")
  println("timestep \{hex(hash_timestep())}")
}

///|
fn hash_random() -> UInt64 {
  let mut h = hash_start
  for seed in -20..<20 {
    let rng = @random.Rng::new(seed * 7919)
    let items : Array[Int32] = Array::makei(10, i => i)
    for _ in 0..<50 {
      h = mix_int(h, rng.below(1000))
      h = mix_int(h, rng.range(3, 90))
      h = mix(h, rng.unit().reinterpret_as_uint64())
      h = mix(h, rng.between(-2.0, 7.5).reinterpret_as_uint64())
      h = mix_bool(h, rng.chance(0.3))
      h = mix_bool(h, rng.percent(40))
      h = mix_int(h, rng.weighted([1, 0, 5, 2]))
      h = mix_int(h, rng.pick(items))
      rng.shuffle(items)
      for item in items {
        h = mix_int(h, item)
      }
    }
  }
  h
}

///|
/// Frame times from smooth to stalled, some of them negative.
fn hash_timestep() -> UInt64 {
  let mut h = hash_start
  let rng = @random.Rng::new(42)
  let mut state = @core.initial_fixed_step_state()
  for i in 0..<2000 {
    let mut elapsed = rng.between(-5.0, 40.0)
    if i % 97 == 0 {
      elapsed = 900.0
    }
    let config = if i % 3 != 0 {
      @core.new_fixed_step_config(60, 5)
    } else {
      @core.new_fixed_step_config(0, 0)
    }
    let result = @core.step_fixed_timestep(state, elapsed, config)
    state = result.next_state
    h = mix_int(h, result.updates)
    h = mix(h, result.alpha.reinterpret_as_uint64())
    h = mix_int(h, state.tick)
  }
  h
}

///|
/// Long enough for a JavaScript engine to finish compiling: it starts out several times
/// slower than it ends up. All versions wait equally long.
let warm_up_us = 200000.0

///|
let samples = 7

///|
let sample_time_us = 10000.0

///|
/// Microseconds for one reset and step, as the median of `samples`.
fn bench() -> Unit {
  for scene in bench_scenes {
    let world = build(scene.kind, scene.count)
    for _ in 0..<scene.frames {
      world.step(dt)
    }
    let start = world.bodies.copy()
    let run = fn(iterations : Int32) -> Double {
      let began = @bench.monotonic_clock_start()
      for _ in 0..<iterations {
        for i in 0..<start.length() {
          world.bodies[i] = start[i]
        }
        world.step(dt)
      }
      @bench.monotonic_clock_end(began)
    }
    let mut warm = 0.0
    while warm < warm_up_us {
      warm += run(1)
    }
    let mut iterations = 1
    for ;; {
      let took = run(iterations)
      if took >= sample_time_us {
        break
      }
      let scaled = (iterations.to_double() *
      sample_time_us /
      (if took < 0.001 { 0.001 } else { took })).to_int()
      iterations = if scaled > iterations * 2 { scaled } else { iterations * 2 }
    }
    let times = Array::makei(samples, _ => {
      run(iterations) / iterations.to_double()
    })
    times.sort()
    println("\{scene.name} \{times[samples / 2]}")
  }
}
