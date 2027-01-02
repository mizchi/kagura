///|
/// A pile with the spacing, walls and jitter of core/physics2d/bench_fixtures.mbt.
fn pile(columns : Int32, hertz : Double) -> Unit {
  let span = columns.to_double() * 0.98
  let half = span * 0.5
  let boxes = [
    (0.0, -0.5, half + 2.0, 0.5),
    (-half - 0.5, half, 0.5, half),
    (half + 0.5, half, 0.5, half),
  ]
  let mut state = 0x5eed2d01U
  let jitter = () => {
    state = state * 1664525U + 1013904223U
    ((state >> 8).to_double() / 8388608.0 - 1.0) * 0.02
  }
  let circles = Array::makei(columns * columns, i => {
    let x = ((i % columns).to_double() - (columns - 1).to_double() * 0.5) * 0.98 +
      jitter()
    let y = 0.5 + (i / columns).to_double() * 0.98 + jitter()
    (x, y, 0.0, 0.0, 0.5, 1.0, 0.4, 0.0)
  })
  simulate(boxes, circles, hertz)
}

///|
fn simulate(
  boxes : Array[(Double, Double, Double, Double)],
  circles : Array[
    (Double, Double, Double, Double, Double, Double, Double, Double),
  ],
  hertz : Double,
  moving_boxes~ : Array[
    (Double, Double, Double, Double, Double, Double, Double, Double, Double),
  ] = [],
  bullets~ : Array[Int32] = [],
  controls~ : Bool = false,
  iterations~ : (Int32, Int32, Int32) = (4, 1, 0),
) -> Unit {
  let v = @vector.Vec2::new
  let zero = @vector.Vec2::zero()
  let (substeps, velocity_iterations, relax_iterations) = iterations
  let mut world = @physics2d.PhysicsWorld2D::new(v(0.0, -9.8), 1.0, solver_config={
    ..@physics2d.SolverConfig2D::default(),
    contact_hertz: hertz,
    substeps,
    velocity_iterations,
    relax_iterations,
  })
  for (x, y, hx, hy) in boxes {
    world.add_body(
      @physics2d.RigidBody2D::new_static(
        world.body_count(),
        v(x, y),
        AABBShape2D(v(hx, hy), zero),
      ),
    )
  }
  for (x, y, vx, vy, hx, hy, mass, friction, spin) in moving_boxes {
    let b = @physics2d.RigidBody2D::new_dynamic(
        world.body_count(),
        v(x, y),
        mass,
        AABBShape2D(v(hx, hy), zero),
      )
      .with_friction(friction)
      .with_velocity(v(vx, vy))
    world.add_body({ ..b, angular_velocity: spin, })
  }
  for (x, y, vx, vy, radius, mass, friction, spin) in circles {
    let b = @physics2d.RigidBody2D::new_dynamic(
        world.body_count(),
        v(x, y),
        mass,
        CircleShape(zero, radius),
      )
      .with_friction(friction)
      .with_velocity(v(vx, vy))
    world.add_body({ ..b, angular_velocity: spin, })
  }
  for i in bullets {
    world.bodies[i] = world.bodies[i].with_bullet()
  }
  let frames = []
  for frame in 1..<=120 {
    if controls {
      let i = world.body_count() - 1
      match frame {
        1 => {
          world.apply_force(i, v(25.0, 42.0))
          world.apply_force(i, v(-5.0, 1.0))
          world.bodies[i] = { ..world.bodies[i], torque: 3.5, }
        }
        4 => world.apply_impulse(i, v(-0.25, 1.2))
        20 => world.apply_force(i, v(500.0, 1000.0))
        70 => world = { ..world, gravity: v(2.0, 4.0), }
        82 => world.bodies[i] = world.bodies[i].with_velocity(v(-3.0, 1.5))
        _ => ()
      }
    }
    if frame == 20 {
      world.step(0.0)
    }
    world.step(1.0 / 60.0)
    frames.push(
      world.bodies.map(b => {
        [
          if b.is_sleeping {
            1.0
          } else {
            0.0
          },
          b.position.x,
          b.position.y,
          b.velocity.x,
          b.velocity.y,
          b.angle,
          b.angular_velocity,
        ]
      }),
    )
  }
  example(
    "world2d",
    [
      Json(boxes),
      Json(circles),
      Json(hertz),
      Json(moving_boxes),
      Json(bullets),
      Json(controls),
      Json(iterations),
    ],
    Json(frames),
  )
}

///|
fn moving_bodies() -> Unit {
  let floor = [(0.0, -0.5, 9.0, 0.5)]
  let boxes = [
    (0.0, 0.6, 0.0, 0.0, 0.75, 0.5, 2.0, 0.35, 0.0),
    (-0.2, 2.0, 0.3, -1.0, 0.4, 0.65, 1.3, 0.1, 0.8),
  ]
  let ball = [(1.4, 2.5, -1.2, -0.8, 0.45, 0.8, 0.4, -2.0)]
  simulate(floor, ball, 30.0, moving_boxes=boxes)
  simulate(floor, ball, 22.0, moving_boxes=boxes, iterations=(3, 2, 1))
  simulate(floor, [], 30.0, moving_boxes=boxes, controls=true)
  simulate(
    floor,
    [(0.0, 0.5, 0.0, 0.0, 0.5, 1.0, 0.0, 0.0)],
    30.0,
    controls=true,
  )
  let wall = [(0.0, 0.0, 0.02, 5.0)]
  let shot = (-3.0, 0.0, 900.0, 0.0, 0.1, 1.0, 0.2, 0.0)
  let target = (0.0, 0.16, -10.0, 1.0, 0.5, 5.0, 0.4, 0.0)
  simulate(wall, [shot], 30.0, bullets=[1])
  simulate([], [shot, target], 30.0, bullets=[0])
  simulate([], [target, shot], 30.0, bullets=[1])
}
