///|
type Point3 = (Double, Double, Double)

///|
priv struct Scene3D {
  blocks : Array[(Point3, Point3)]
  rocks : Array[(Point3, Double)]
  /// Position, velocity, half size, mass and friction.
  crates : Array[(Point3, Point3, Point3, Double, Double)]
  /// Position, velocity, radius, mass, friction and spin.
  balls : Array[(Point3, Point3, Double, Double, Double, Point3)]
  gravity : Point3
  cell : Double
  hertz : Double
  /// Substeps, then velocity and relax iterations.
  iterations : (Int32, Int32, Int32)
  controls : Bool
  /// Compare every frame, or only each of this many.
  every : Int32
}

///|
fn Scene3D::new(
  blocks~ : Array[(Point3, Point3)] = [],
  rocks~ : Array[(Point3, Double)] = [],
  crates~ : Array[(Point3, Point3, Point3, Double, Double)] = [],
  balls~ : Array[(Point3, Point3, Double, Double, Double, Point3)] = [],
  gravity~ : Point3 = (0.0, -9.8, 0.0),
  cell~ : Double = 1.0,
  hertz~ : Double = 30.0,
  iterations~ : (Int32, Int32, Int32) = (4, 1, 0),
  controls~ : Bool = false,
  every~ : Int32 = 1,
) -> Scene3D {
  {
    blocks,
    rocks,
    crates,
    balls,
    gravity,
    cell,
    hertz,
    iterations,
    controls,
    every,
  }
}

///|
fn vec3(p : Point3) -> @math3d.Vec3 {
  @math3d.Vec3::new(p.0, p.1, p.2)
}

///|
fn flat(p : Point3) -> Array[Double] {
  [p.0, p.1, p.2]
}

///|
fn Scene3D::world(self : Scene3D) -> @physics3d.PhysicsWorld {
  let (substeps, velocity_iterations, relax_iterations) = self.iterations
  let zero = @math3d.Vec3::zero()
  let box = half => {
    @physics3d.ColliderShape::AABBShape(half_extents=vec3(half), offset=zero)
  }
  let sphere = radius => {
    @physics3d.ColliderShape::SphereShape(offset=zero, radius~)
  }
  let world = @physics3d.PhysicsWorld::new(vec3(self.gravity), self.cell, solver_config={
    ..@physics3d.SolverConfig3D::default(),
    contact_hertz: self.hertz,
    substeps,
    velocity_iterations,
    relax_iterations,
  })
  for (p, half) in self.blocks {
    world.add_body(
      @physics3d.RigidBody::new_static(world.body_count(), vec3(p), box(half)),
    )
  }
  for (p, radius) in self.rocks {
    world.add_body(
      @physics3d.RigidBody::new_static(
        world.body_count(),
        vec3(p),
        sphere(radius),
      ),
    )
  }
  for (p, v, half, mass, friction) in self.crates {
    world.add_body(
      @physics3d.RigidBody::new_dynamic(
        world.body_count(),
        vec3(p),
        mass,
        box(half),
      )
      .with_friction(friction)
      .with_velocity(vec3(v)),
    )
  }
  for (p, v, radius, mass, friction, spin) in self.balls {
    let b = @physics3d.RigidBody::new_dynamic(
        world.body_count(),
        vec3(p),
        mass,
        sphere(radius),
      )
      .with_friction(friction)
      .with_velocity(vec3(v))
    world.add_body({ ..b, angular_velocity: vec3(spin), })
  }
  world
}

///|
fn Scene3D::run(self : Scene3D) -> Unit {
  let mut world = self.world()
  let last = world.body_count() - 1
  let frames = []
  for frame in 1..<=180 {
    if self.controls {
      match frame {
        1 => {
          world.apply_force(last, vec3((25.0, 42.0, -8.0)))
          world.apply_force(last, vec3((-5.0, 1.0, 3.0)))
          world.bodies[last] = {
            ..world.bodies[last],
            torque: vec3((3.5, -1.0, 2.0)),
          }
          world.bodies[last - 1] = {
            ..world.bodies[last - 1],
            angular_velocity: vec3((0.6, 0.0, 0.2)),
          }
        }
        4 => world.apply_impulse(last, vec3((-0.25, 1.2, 0.5)))
        20 => world.apply_force(last, vec3((500.0, 1000.0, 1.0)))
        130 => world = { ..world, gravity: vec3((2.0, 4.0, -1.0)), }
        142 =>
          world.bodies[last] = world.bodies[last].with_velocity(
            vec3((-3.0, 1.5, 2.0)),
          )
        _ => ()
      }
    }
    if frame == 20 {
      world.step(0.0)
    }
    world.step(1.0 / 60.0)
    if frame % self.every == 0 {
      frames.push(
        world.bodies.map(b => {
          let { position: p, velocity: v, rotation: q, angular_velocity: w, .. } = b
          let asleep = if b.is_sleeping { 1.0 } else { 0.0 }
          [
            asleep,
            p.x,
            p.y,
            p.z,
            v.x,
            v.y,
            v.z,
            q.x,
            q.y,
            q.z,
            q.w,
            w.x,
            w.y,
            w.z,
          ]
        }),
      )
    }
  }
  let (substeps, velocity, relax) = self.iterations
  example(
    "world3d",
    [
      Json(self.blocks.map(b => [..flat(b.0), ..flat(b.1)])),
      Json(self.rocks.map(b => [..flat(b.0), b.1])),
      Json(
        self.crates.map(b => [..flat(b.0), ..flat(b.1), ..flat(b.2), b.3, b.4]),
      ),
      Json(
        self.balls.map(b => {
          [..flat(b.0), ..flat(b.1), b.2, b.3, b.4, ..flat(b.5)]
        }),
      ),
      [
        Json(flat(self.gravity)),
        Json(self.cell),
        Json(self.hertz),
        Json(substeps),
        Json(velocity),
        Json(relax),
      ],
      Json(self.controls),
      Json(self.every),
    ],
    Json(frames),
  )
}

///|
/// The pile of core/physics3d/bench_fixtures.mbt: balls that slightly overlap between
/// four walls.
fn pile3d(
  side : Int32,
  every~ : Int32 = 1,
  hertz~ : Double = 30.0,
  iterations~ : (Int32, Int32, Int32) = (4, 1, 0),
) -> Unit {
  let span = side.to_double() * 0.98
  let (height, edge) = (span * 0.5 + 1.0, span * 0.5 + 0.5)
  let mut state = 0x5eed3d01U
  let jitter = () => {
    state = state * 1664525U + 1013904223U
    ((state >> 8).to_double() / 8388608.0 - 1.0) * 0.02
  }
  let start = -(side - 1).to_double() * 0.5
  let balls = Array::makei(side * side * side, i => {
    let x = (start + (i % side).to_double()) * 0.98 + jitter()
    let y = 0.5 + (i / (side * side)).to_double() * 0.98 + jitter()
    let z = (start + (i / side % side).to_double()) * 0.98 + jitter()
    ((x, y, z), (0.0, 0.0, 0.0), 0.5, 1.0, 0.4, (0.0, 0.0, 0.0))
  })
  Scene3D::new(
    blocks=[
      ((0.0, -0.5, 0.0), (span * 0.5 + 2.0, 0.5, span * 0.5 + 2.0)),
      ((-edge, height, 0.0), (0.5, height, edge)),
      ((edge, height, 0.0), (0.5, height, edge)),
      ((0.0, height, -edge), (edge, height, 0.5)),
      ((0.0, height, edge), (edge, height, 0.5)),
    ],
    balls~,
    hertz~,
    iterations~,
    every~,
  ).run()
}

///|
/// Balls and crates of random size thrown into a pit.
fn rubble(seed : Int32, cell~ : Double, speed~ : Double) -> Unit {
  let r = @random.Rng::new(seed)
  let point = (size : Double) => {
    let x = r.between(-size, size)
    let y = r.between(-size, size)
    let z = r.between(-size, size)
    (x, y, z)
  }
  let above = () => {
    let (x, y, z) = point(3.0)
    (x, y + 4.0, z)
  }
  let crates = Array::makei(12, _ => {
    let (p, v) = (above(), point(speed))
    let hx = r.between(0.2, 0.9)
    let hy = r.between(0.2, 0.9)
    let hz = r.between(0.2, 0.9)
    let mass = r.between(0.2, 4.0)
    (p, v, (hx, hy, hz), mass, r.between(0.0, 1.0))
  })
  let balls = Array::makei(24, _ => {
    let (p, v, spin) = (above(), point(speed), point(25.0))
    let radius = r.between(0.15, 0.8)
    let mass = r.between(0.2, 4.0)
    (p, v, radius, mass, r.between(0.0, 1.0), spin)
  })
  Scene3D::new(
    blocks=[
      ((0.0, -0.5, 0.0), (5.0, 0.5, 5.0)),
      ((-4.5, 2.0, 0.0), (0.5, 2.0, 5.0)),
      ((4.5, 2.0, 0.0), (0.5, 2.0, 5.0)),
      ((0.0, 2.0, -4.5), (5.0, 2.0, 0.5)),
      ((0.0, 2.0, 4.5), (5.0, 2.0, 0.5)),
    ],
    rocks=[((1.0, 0.2, -0.7), 0.8), ((-1.5, 0.0, 1.2), 1.1)],
    crates~,
    balls~,
    cell~,
    controls=seed % 2 == 0,
    every=5,
  ).run()
}

///|
/// Balls that fly to one point. All of them overlap at once there, far more pairs than
/// the host makes room for at first.
fn swarm(speed : Double) -> Unit {
  let r = @random.Rng::new(7)
  let balls = Array::makei(60, _ => {
    let x = r.between(-4.0, 4.0)
    let y = r.between(-4.0, 4.0)
    let z = r.between(-4.0, 4.0)
    (
      (x, y, z),
      (-speed * x, -speed * y, -speed * z),
      1.5,
      1.0,
      0.5,
      (0.0, 0.0, 0.0),
    )
  })
  Scene3D::new(balls~, gravity=(0.0, 0.0, 0.0), cell=4.0, hertz=1.0, every=6).run()
}

///|
fn worlds3d() -> Unit {
  let still = (0.0, 0.0, 0.0)
  let floor = [((0.0, -0.5, 0.0), (12.0, 0.5, 12.0))]
  pile3d(1)
  pile3d(3, every=3)
  pile3d(3, hertz=0.0, iterations=(2, 3, 0), every=3)
  pile3d(3, iterations=(4, 2, 1), every=3)
  pile3d(5, every=10)
  // The memory grows while either of the two contact lists is the old one.
  for speed in [5.0, 6.0, 7.0] {
    swarm(speed)
  }
  for seed in 1..<=4 {
    rubble(seed, cell=1.0, speed=3.0)
    // Fast enough to pass the walls in one substep.
    rubble(seed + 4, cell=0.7, speed=150.0)
  }
  // A stack off the centre of a large floor, and one body that is pushed.
  Scene3D::new(
    blocks=floor,
    crates=[
      ((5.0, 0.5, -6.0), still, (0.5, 0.5, 0.5), 1.0, 0.3),
      ((5.1, 1.5, -6.1), still, (0.5, 0.5, 0.5), 1.0, 0.3),
      ((4.9, 2.5, -5.9), still, (0.5, 0.5, 0.5), 1.0, 0.3),
      ((-4.0, 0.4, 3.0), still, (0.6, 0.4, 0.5), 2.0, 0.5),
    ],
    controls=true,
  ).run()
  // Two balls come down next to others that sleep by then, and wake them.
  Scene3D::new(blocks=floor, balls=[
    ((0.3, 14.0, 0.2), still, 0.5, 1.0, 0.3, still),
    ((0.0, 0.5, 0.0), still, 0.5, 1.0, 0.3, still),
    ((6.0, 0.5, 0.0), still, 0.5, 1.0, 0.3, still),
    ((6.9, 14.0, 0.8), still, 0.5, 1.0, 0.3, still),
  ]).run()
  // Rolling, spinning on the spot, and sliding over the seam of two floors.
  Scene3D::new(
    blocks=[
      ((-5.0, -0.5, 0.0), (5.0, 0.5, 5.0)),
      ((5.0, -0.5, 0.0), (5.0, 0.5, 5.0)),
    ],
    crates=[((-3.0, 0.5, 2.0), (80.0, 0.0, 0.0), (0.5, 0.5, 0.5), 1.0, 0.0)],
    balls=[
      ((-3.0, 0.5, 0.0), (4.0, 0.0, 1.0), 0.5, 1.0, 0.6, still),
      ((2.0, 0.3, -2.0), still, 0.3, 2.0, 0.9, (0.0, 30.0, 0.0)),
      ((0.0, 0.4, -4.0), still, 0.4, 1.0, 0.5, (0.0, 0.0, -15.0)),
    ],
  ).run()
  // Same centre, a ball in a box, a ball without gravity that only spins.
  Scene3D::new(
    blocks=[((0.0, 0.0, 0.0), (1.0, 1.0, 1.0))],
    balls=[
      ((0.3, 0.2, -0.6), still, 0.25, 1.0, 0.3, still),
      ((4.0, 0.0, 0.0), still, 0.5, 1.0, 0.3, still),
      ((4.0, 0.0, 0.0), still, 0.5, 1.0, 0.3, still),
      ((-6.0, 1.0, 2.0), still, 0.5, 1.0, 0.3, (0.3, -2.0, 1.1)),
    ],
    gravity=still,
  ).run()
}
