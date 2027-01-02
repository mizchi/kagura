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
  rods~ : Array[
    (Int32, Int32, Double, Double, Double, Double, Double, Double, Double),
  ] = [],
  pins~ : Array[(Int32, Int32, Double, Double, Double, Double, Double, Double)] = [],
  slabs~ : Array[(Double, Double, Double, Double, Double)] = [],
  crates~ : Array[
    (
      Double,
      Double,
      Double,
      Double,
      Double,
      Double,
      Double,
      Double,
      Double,
      Double,
    ),
  ] = [],
  movers~ : Array[(Int32, Double, Double, Double)] = [],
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
  for (x, y, hx, hy, angle) in slabs {
    let b = @physics2d.RigidBody2D::new_static(
      world.body_count(),
      v(x, y),
      OBBShape2D(v(hx, hy), zero),
    )
    world.add_body({ ..b, angle, })
  }
  for (x, y, vx, vy, hx, hy, mass, friction, spin, angle) in crates {
    let b = @physics2d.RigidBody2D::new_dynamic(
        world.body_count(),
        v(x, y),
        mass,
        OBBShape2D(v(hx, hy), zero),
      )
      .with_friction(friction)
      .with_velocity(v(vx, vy))
    world.add_body({ ..b, angle, angular_velocity: spin, })
  }
  for i in bullets {
    world.bodies[i] = world.bodies[i].with_bullet()
  }
  for (a, b, ax, ay, bx, by, rest_length, hertz, damping_ratio) in rods {
    world.add_distance_joint({
      body_a_id: a,
      body_b_id: b,
      local_anchor_a: v(ax, ay),
      local_anchor_b: v(bx, by),
      rest_length,
      hertz,
      damping_ratio,
    })
  }
  for (a, b, ax, ay, bx, by, hertz, damping_ratio) in pins {
    world.add_revolute_joint({
      body_a_id: a,
      body_b_id: b,
      local_anchor_a: v(ax, ay),
      local_anchor_b: v(bx, by),
      hertz,
      damping_ratio,
    })
  }
  for (i, vx, vy, spin) in movers {
    world.bodies[i] = {
      ..world.bodies[i],
      body_type: Kinematic,
      velocity: v(vx, vy),
      angular_velocity: spin,
    }
  }
  let origins = world.bodies.map(b => b.position)
  let frames = []
  for frame in 1..<=120 {
    // The solver does not move a kinematic body. The game does.
    for (i, vx, vy, spin) in movers {
      let b = world.bodies[i]
      let t = frame.to_double() / 60.0
      world.bodies[i] = {
        ..b,
        position: v(
          origins[i].x + (if frame < 90 { vx * t } else { vx * 1.5 }),
          origins[i].y + vy * t,
        ),
        angle: spin * t,
      }
    }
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
      Json(rods),
      Json(pins),
      Json(slabs),
      Json(crates),
      Json(movers),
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

///|
/// The anchors sit beside the centres, so every body turns and the solver needs
/// the sine and cosine of its angle.
fn joints() -> Unit {
  let floor = [(0.0, -0.5, 9.0, 0.5)]
  // A soft and a rigid rod on two pendulums, and a rod without length.
  let bobs = [
    (2.0, 5.0, 0.0, 0.0, 0.2, 1.0, 0.4, 0.0),
    (-2.0, 6.0, 0.0, 3.0, 0.3, 2.0, 0.4, 1.5),
    (-2.0, 6.0, 1.0, 0.0, 0.25, 0.5, 0.4, 0.0),
  ]
  simulate([(0.0, 5.0, 0.1, 0.1)], bobs, 30.0, rods=[
    (0, 1, 0.0, 0.0, 0.1, 0.05, 1.5, 4.0, 0.3),
    (0, 2, -0.1, 0.1, 0.0, -0.2, 2.0, 0.0, 0.0),
    (2, 3, 0.0, 0.0, 0.0, 0.0, 0.0, 8.0, 0.7),
  ])
  // A chain of planks between two posts falls onto a ball.
  let posts = [
    (0.0, -0.5, 9.0, 0.5),
    (-3.0, 3.0, 0.1, 0.1),
    (3.0, 3.0, 0.1, 0.1),
  ]
  let planks = Array::makei(6, i => {
    (-2.5 + i.to_double(), 3.0, 0.0, 0.0, 0.4, 0.1, 0.5, 0.3, 0.0)
  })
  let links = Array::makei(7, i => {
    let a = if i == 0 { 1 } else { i + 2 }
    let b = if i == 6 { 2 } else { i + 3 }
    let ax = if i == 0 { 0.0 } else { 0.5 }
    let bx = if i == 6 { 0.0 } else { -0.5 }
    (a, b, ax, 0.0, bx, 0.0, 0.0, 0.0)
  })
  let ball = [(0.3, 4.5, 0.0, -2.0, 0.4, 1.5, 0.4, 2.0)]
  for iterations in [(4, 1, 0), (3, 2, 1), (1, 4, 0)] {
    simulate(posts, ball, 30.0, moving_boxes=planks, pins=links, iterations~)
  }
  // Both kinds on the same bodies, with forces, another gravity and a bullet.
  let pair = [
    (-1.0, 2.0, 4.0, 0.0, 0.3, 0.3, 1.0, 0.3, -6.0),
    (1.0, 2.0, 0.0, 0.0, 0.5, 0.2, 2.0, 0.3, 9.0),
  ]
  for iterations in [(4, 1, 0), (4, 2, 2)] {
    simulate(
      floor,
      [(0.0, 3.0, 0.0, 0.0, 0.25, 0.7, 0.2, 0.0)],
      30.0,
      moving_boxes=pair,
      controls=true,
      bullets=[3],
      rods=[(1, 2, 0.3, 0.3, -0.5, 0.0, 1.2, 12.0, 0.5)],
      pins=[(3, 2, 0.0, -0.6, 0.5, 0.2, 20.0, 1.0)],
      iterations~,
    )
  }
  // Two bodies that cannot move.
  simulate(
    [(0.0, 0.0, 0.5, 0.5), (4.0, 0.0, 0.5, 0.5)],
    [],
    30.0,
    rods=[(0, 1, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0)],
    pins=[(0, 1, 0.5, 0.0, -0.5, 0.0, 5.0, 1.0)],
  )
}

///|
/// The limit of the reduction in Lyren is 2^19 quarter turns.
fn angles() -> Unit {
  let rng = @random.Rng::new(7)
  let quarter = @math.PI / 2.0
  let xs = [0.0, 1.0e-300, 1.0e-9, 7.450580596923828e-9, 0.3, 0.78125, 823549.6]
  for limit in [0.7853981633974483, 3.2, 20.0, 1000.0, 823549.0] {
    for _ in 0..<800 {
      xs.push(rng.between(0.0, limit))
    }
  }
  // Close to a multiple of a quarter turn the reduction needs more digits.
  for n in 1..<400 {
    let x = n.to_double() * quarter
    xs.push(x)
    xs.push(x * (1.0 + 1.0e-15))
    xs.push(x + 0.7853981633974483)
  }
  for n in [1000, 4096, 65535, 354, 103993, 208341, 312689, 524287] {
    xs.push(n.to_double() * quarter)
  }
  for i in 0..<xs.length() {
    xs.push(-xs[i])
  }
  example("angles", Json(xs), Json(xs.map(x => [@math.sin(x), @math.cos(x)])))
}

///|
fn rotated_boxes() -> Unit {
  let floor = [(0.0, -0.5, 9.0, 0.5)]
  let rng = @random.Rng::new(11)
  let crates = Array::makei(14, i => {
    (
      (i % 4).to_double() * 1.1 - 1.7 + rng.between(-0.1, 0.1),
      0.8 + (i / 4).to_double() * 1.2,
      rng.between(-1.0, 1.0),
      0.0,
      rng.between(0.2, 0.6),
      rng.between(0.2, 0.5),
      rng.between(0.5, 2.0),
      0.4,
      rng.between(-4.0, 4.0),
      rng.between(-7.0, 7.0),
    )
  })
  let balls = [
    (-3.0, 3.0, 3.0, 0.0, 0.4, 1.0, 0.3, 0.0),
    (0.4, 6.0, 0.0, -4.0, 0.3, 2.0, 0.1, 5.0),
  ]
  // A heap with other shapes among it. The wide floor exhausts the grid of Lyren.
  for width in [9.0, 2000.0] {
    for iterations in [(4, 1, 0), (2, 3, 1)] {
      simulate(
        [(0.0, -0.5, width, 0.5)],
        balls,
        30.0,
        crates~,
        moving_boxes=[(0.0, 7.0, 0.0, 0.0, 0.5, 0.3, 1.0, 0.4, 1.0)],
        iterations~,
      )
    }
  }
  // Two ramps, one turned by more than a whole turn.
  simulate(
    floor,
    [(-3.0, 5.0, 0.0, 0.0, 0.35, 1.0, 0.1, 0.0)],
    30.0,
    controls=true,
    slabs=[(-2.5, 2.5, 2.0, 0.15, -0.5), (2.5, 1.2, 2.0, 0.15, 6.8)],
    crates=[
      (-2.5, 4.0, 0.0, 0.0, 0.4, 0.25, 1.0, 0.2, 0.0, -0.5),
      (2.0, 4.0, 0.0, 0.0, 0.3, 0.3, 1.5, 0.05, 2.0, 0.7853981633974483),
    ],
  )
  // Crossed beams without a corner in each other, equal centres, and a ball inside.
  simulate(
    [],
    [
      (4.1, 0.05, 0.0, 0.0, 0.2, 1.0, 0.3, 0.0),
      (8.0, 0.0, 0.0, 0.0, 0.3, 1.0, 0.3, 0.0),
    ],
    30.0,
    crates=[
      (0.0, 0.0, 0.0, 0.0, 2.0, 0.1, 1.0, 0.3, 0.0, 0.2),
      (0.3, 0.05, 0.0, 0.0, 0.1, 2.0, 1.0, 0.3, 0.0, 0.3),
      (-5.0, 0.0, 0.0, 0.0, 0.5, 0.5, 1.0, 0.3, 0.0, 0.4),
      (-5.0, 0.0, 0.0, 0.0, 0.5, 0.5, 1.0, 0.3, 0.0, 1.1),
      (4.0, 0.0, 0.0, 0.0, 0.6, 0.4, 1.0, 0.3, 0.0, -0.9),
      (8.0, 0.0, 0.0, 0.0, 0.6, 0.6, 1.0, 0.3, 0.0, 0.0),
    ],
  )
  // Bullets against a thin slanted wall and a crate that turns.
  simulate(
    [],
    [
      (-3.0, 0.0, 900.0, 0.0, 0.1, 1.0, 0.2, 0.0),
      (-3.0, 4.0, 700.0, -20.0, 0.1, 1.0, 0.2, 0.0),
    ],
    30.0,
    bullets=[0, 1],
    slabs=[(0.0, 0.0, 0.02, 3.0, 0.6)],
    crates=[(1.0, 4.0, -5.0, 0.0, 0.5, 0.2, 3.0, 0.4, 9.0, 1.0)],
  )
  // A chain of crates, whose joints turn with them.
  simulate(
    [(0.0, 4.0, 0.1, 0.1), (0.0, 0.0, 6.0, 0.5)],
    [],
    30.0,
    crates=Array::makei(5, i => {
      (0.5 + i.to_double(), 4.0, 0.0, 0.0, 0.4, 0.15, 0.5, 0.3, 0.0, 0.0)
    }),
    pins=Array::makei(5, i => {
      let (a, ax) = if i == 0 { (0, 0.0) } else { (i + 1, 0.5) }
      (a, i + 2, ax, 0.0, -0.5, 0.0, 0.0, 0.0)
    }),
  )
}

///|
fn kinematics() -> Unit {
  let riders = [
    (0.0, 1.2, 0.0, 0.0, 0.4, 1.0, 0.6, 0.0),
    (5.5, 2.0, 0.0, 0.0, 0.3, 2.0, 0.5, 1.0),
  ]
  // A platform that stops moving but keeps its speed, as a conveyor belt does, and a lift.
  simulate(
    [(0.0, 0.0, 2.0, 0.5), (6.0, 0.0, 1.5, 0.5), (0.0, -6.0, 30.0, 0.5)],
    riders,
    30.0,
    crates=[(0.8, 1.4, 0.0, 0.0, 0.4, 0.3, 1.0, 0.7, 0.0, 0.3)],
    movers=[(0, 1.5, 0.0, 0.0), (1, 0.0, 0.8, 0.0)],
  )
  // A turning paddle with a pendulum on it.
  simulate(
    [(0.0, -3.0, 9.0, 0.5)],
    [
      (0.5, 2.0, 0.0, 0.0, 0.4, 1.0, 0.3, 0.0),
      (3.0, 2.0, 0.0, 0.0, 0.2, 1.0, 0.3, 0.0),
    ],
    30.0,
    slabs=[(0.0, 0.0, 2.0, 0.2, 0.0)],
    movers=[(3, 0.0, 0.0, 2.5)],
    rods=[(3, 2, 1.8, 0.0, 0.0, 0.0, 2.0, 0.0, 0.0)],
  )
}
