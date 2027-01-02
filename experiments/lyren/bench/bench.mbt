///|
#export_name("bench_rng")
pub fn bench_rng(seed : Int32) -> Int32 {
  let rng = @random.Rng::new(seed)
  let mut sum = 0
  for _ in 0..<10000 {
    sum += rng.below(100)
  }
  sum
}

///|
#export_name("bench_path")
pub fn bench_path(goal : Int32) -> Int32 {
  let grid = @terrain.Grid2D::make(128, 128, Floor)
  let path = @pathfind.find_path(grid, { x: 0, y: 0, }, {
    x: goal % 128,
    y: goal / 128,
  }).unwrap_or([])
  let mut sum = 0
  for p in path {
    sum += p.y * 128 + p.x
  }
  sum
}

///|
/// Match the 8 × 8 pile in core/physics2d/bench_fixtures.mbt.
#export_name("bench_pile")
pub fn bench_pile(frames : Int32) -> Double {
  let v = @vector.Vec2::new
  let zero = @vector.Vec2::zero()
  let world = @physics2d.PhysicsWorld2D::new(v(0.0, -9.8), 1.0)
  let half = 8.0 * 0.98 * 0.5
  for
    (x, y, hx, hy) in [
      (0.0, -0.5, half + 2.0, 0.5),
      (-half - 0.5, half, 0.5, half),
      (half + 0.5, half, 0.5, half),
    ] {
    world.add_body(
      @physics2d.RigidBody2D::new_static(
        world.body_count(),
        v(x, y),
        AABBShape2D(v(hx, hy), zero),
      ),
    )
  }
  let mut state = 0x5eed2d01U
  let jitter = () => {
    state = state * 1664525U + 1013904223U
    ((state >> 8).to_double() / 8388608.0 - 1.0) * 0.02
  }
  for i in 0..<64 {
    let x = ((i % 8).to_double() - 3.5) * 0.98 + jitter()
    let y = 0.5 + (i / 8).to_double() * 0.98 + jitter()
    world.add_body(
      @physics2d.RigidBody2D::new_dynamic(
        world.body_count(),
        v(x, y),
        1.0,
        CircleShape(zero, 0.5),
      ).with_friction(0.4),
    )
  }
  let mut sum = 0.0
  for _ in 0..<frames {
    world.step(1.0 / 60.0)
    sum += world.bodies[66].position.y
  }
  sum
}
