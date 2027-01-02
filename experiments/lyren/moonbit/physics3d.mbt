///|
type Point3 = (Double, Double, Double)

///|
/// Position, velocity, half size, mass, friction, rotation and spin of a box that turns.
type Crate3 = (
  Point3,
  Point3,
  Point3,
  Double,
  Double,
  @math3d.Quaternion,
  Point3,
)

///|
/// Two bodies and an anchor in each, then for a rod its length, and last hertz and damping.
type Rod3 = (Int32, Int32, Point3, Point3, Double, Double, Double)

///|
type Pin3 = (Int32, Int32, Point3, Point3, Double, Double)

///|
priv struct Scene3D {
  blocks : Array[(Point3, Point3)]
  rocks : Array[(Point3, Double)]
  /// Position, velocity, half size, mass and friction.
  crates : Array[(Point3, Point3, Point3, Double, Double)]
  /// Position, velocity, radius, mass, friction and spin.
  balls : Array[(Point3, Point3, Double, Double, Double, Point3)]
  slopes : Array[(Point3, Point3, @math3d.Quaternion)]
  turning : Array[Crate3]
  rods : Array[Rod3]
  pins : Array[Pin3]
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
  slopes~ : Array[(Point3, Point3, @math3d.Quaternion)] = [],
  turning~ : Array[Crate3] = [],
  rods~ : Array[Rod3] = [],
  pins~ : Array[Pin3] = [],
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
    slopes,
    turning,
    rods,
    pins,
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
fn turn(q : @math3d.Quaternion) -> Array[Double] {
  [q.x, q.y, q.z, q.w]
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
  let turning = half => {
    @physics3d.ColliderShape::BoxShape(half_extents=vec3(half), offset=zero)
  }
  for (p, half, rotation) in self.slopes {
    let b = @physics3d.RigidBody::new_static(
      world.body_count(),
      vec3(p),
      turning(half),
    )
    world.add_body({ ..b, rotation, })
  }
  for (p, v, half, mass, friction, rotation, spin) in self.turning {
    let b = @physics3d.RigidBody::new_dynamic(
        world.body_count(),
        vec3(p),
        mass,
        turning(half),
      )
      .with_friction(friction)
      .with_velocity(vec3(v))
    world.add_body({ ..b, rotation, angular_velocity: vec3(spin), })
  }
  for (a, b, at_a, at_b, rest_length, hertz, damping_ratio) in self.rods {
    world.add_distance_joint({
      body_a_id: a,
      body_b_id: b,
      local_anchor_a: vec3(at_a),
      local_anchor_b: vec3(at_b),
      rest_length,
      hertz,
      damping_ratio,
    })
  }
  for (a, b, at_a, at_b, hertz, damping_ratio) in self.pins {
    world.add_ball_joint({
      body_a_id: a,
      body_b_id: b,
      local_anchor_a: vec3(at_a),
      local_anchor_b: vec3(at_b),
      hertz,
      damping_ratio,
    })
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
      Json(self.slopes.map(b => [..flat(b.0), ..flat(b.1), ..turn(b.2)])),
      Json(
        self.turning.map(b => {
          [
            ..flat(b.0),
            ..flat(b.1),
            ..flat(b.2),
            b.3,
            b.4,
            ..turn(b.5),
            ..flat(b.6),
          ]
        }),
      ),
      Json(
        self.rods.map(j => {
          [
            j.0.to_double(),
            j.1.to_double(),
            ..flat(j.2),
            ..flat(j.3),
            j.4,
            j.5,
            j.6,
          ]
        }),
      ),
      Json(
        self.pins.map(j => {
          [j.0.to_double(), j.1.to_double(), ..flat(j.2), ..flat(j.3), j.4, j.5]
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

///|
let upright3 : @math3d.Quaternion = @math3d.Quaternion::identity()

///|
fn around(axis : Point3, angle : Double) -> @math3d.Quaternion {
  @math3d.Quaternion::from_axis_angle(vec3(axis).normalize(), angle)
}

///|
/// Boxes of random size and turn, some long and thin, thrown with balls and blocks into
/// a pit with a sloping rock in it.
fn tumble(seed : Int32, speed~ : Double, every~ : Int32 = 5) -> Unit {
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
  let size = () => {
    let x = r.between(0.1, 0.9)
    let y = r.between(0.1, 0.5)
    let z = r.between(0.1, 1.4)
    (x, y, z)
  }
  let turning = Array::makei(18, _ => {
    let (p, v, half, spin) = (above(), point(speed), size(), point(12.0))
    let rotation = around(point(1.0), r.between(-3.0, 3.0))
    let mass = r.between(0.2, 4.0)
    (p, v, half, mass, r.between(0.0, 1.0), rotation, spin)
  })
  let crates = Array::makei(4, _ => {
    let (p, v, half) = (above(), point(speed), size())
    (p, v, half, r.between(0.2, 4.0), r.between(0.0, 1.0))
  })
  let balls = Array::makei(8, _ => {
    let (p, v, spin) = (above(), point(speed), point(20.0))
    let radius = r.between(0.15, 0.7)
    (p, v, radius, r.between(0.2, 4.0), r.between(0.0, 1.0), spin)
  })
  Scene3D::new(
    blocks=[
      ((0.0, -0.5, 0.0), (5.0, 0.5, 5.0)),
      ((-4.5, 2.0, 0.0), (0.5, 2.0, 5.0)),
      ((4.5, 2.0, 0.0), (0.5, 2.0, 5.0)),
      ((0.0, 2.0, -4.5), (5.0, 2.0, 0.5)),
    ],
    slopes=[
      // The fourth wall leans, and a wedge stands on the floor.
      ((0.0, 2.0, 4.5), (5.0, 2.5, 0.5), around((1.0, 0.0, 0.0), 0.3)),
      ((1.0, 0.3, -1.0), (1.2, 0.3, 0.8), around((0.3, 0.2, 1.0), 0.6)),
    ],
    crates~,
    balls~,
    turning~,
    controls=seed % 2 == 0,
    every~,
  ).run()
}

///|
/// Boxes that fly to one point, where most of them touch most others at four points.
fn crush(speed : Double) -> Unit {
  let r = @random.Rng::new(11)
  let turning = Array::makei(24, _ => {
    let x = r.between(-4.0, 4.0)
    let y = r.between(-4.0, 4.0)
    let z = r.between(-4.0, 4.0)
    let rotation = around((x, z, y), r.between(-0.2, 0.2))
    let v = (-speed * x, -speed * y, -speed * z)
    ((x, y, z), v, (1.2, 1.0, 1.1), 1.0, 0.5, rotation, (0.0, 0.0, 0.0))
  })
  Scene3D::new(turning~, gravity=(0.0, 0.0, 0.0), cell=4.0, hertz=1.0, every=6).run()
}

///|
fn turning_worlds3d() -> Unit {
  let still = (0.0, 0.0, 0.0)
  let cube = (0.5, 0.5, 0.5)
  let floor = [((0.0, -0.5, 0.0), (12.0, 0.5, 12.0))]
  let crate = (p, half, rotation) => (p, still, half, 1.0, 0.4, rotation, still)
  // Dropped on a face, on an edge and on a corner. The last one is pushed.
  Scene3D::new(blocks=floor, controls=true, turning=[
    crate((-5.0, 1.0, 0.0), cube, upright3),
    crate((0.0, 2.0, 0.0), cube, around((0.0, 0.0, 1.0), 0.7)),
    crate((5.0, 2.0, 0.0), (0.8, 0.3, 0.5), around((1.0, 0.4, 0.7), 0.9)),
  ]).run()
  // Stacks: in line, turned on each other, and with other solver settings.
  let stack = (twist : Double) => {
    Array::makei(6, i => {
      let y = 0.5 + i.to_double()
      crate(
        (3.0 + 0.05 * (i % 2).to_double(), y, -2.0),
        cube,
        around((0.0, 1.0, 0.0), twist * i.to_double()),
      )
    })
  }
  Scene3D::new(blocks=floor, turning=stack(0.0)).run()
  Scene3D::new(blocks=floor, turning=stack(0.35)).run()
  Scene3D::new(
    blocks=floor,
    turning=stack(0.35),
    hertz=0.0,
    iterations=(3, 2, 1),
  ).run()
  // Down a slope: one slides, one tumbles, a ball rolls and a block only slides.
  Scene3D::new(
    blocks=floor,
    slopes=[((0.0, 1.5, 0.0), (4.0, 0.2, 4.0), around((0.0, 0.0, 1.0), 0.45))],
    balls=[((2.0, 4.0, 3.0), still, 0.4, 1.0, 0.6, still)],
    crates=[((2.0, 4.0, -3.0), still, cube, 1.0, 0.2)],
    turning=[
      ((2.0, 3.5, 0.0), still, cube, 1.0, 0.05, upright3, still),
      ((2.0, 4.5, 1.5), still, (0.3, 0.9, 0.3), 1.0, 0.9, upright3, still),
    ],
  ).run()
  // Crossed beams meet edge to edge.
  Scene3D::new(blocks=floor, turning=[
    crate((0.0, 1.0, 0.0), (2.0, 0.2, 0.2), around((1.0, 0.0, 0.0), 0.785)),
    crate((0.2, 2.0, 0.1), (0.2, 0.2, 2.0), around((0.0, 0.0, 1.0), 0.785)),
    crate((0.1, 3.0, 0.0), (1.5, 0.15, 0.15), around((1.0, 0.6, 0.0), 0.9)),
  ]).run()
  // A long beam comes down edge on edge on another. The two are as good as parallel, so
  // the crossed edges give no usable normal, though they overlap least.
  let lying = around((1.0, 0.0, 0.0), 0.7853981)
  for yaw in [0.0, 5.0e-4, 2.0e-3] {
    let above = lying.then(around((0.0, 1.0, 0.0), yaw))
    Scene3D::new(
      slopes=[((0.0, 0.0, 0.0), (300.0, 0.3, 0.3), lying)],
      turning=[crate((0.1, 0.9, 0.0), (280.0, 0.3, 0.3), above)],
      cell=50.0,
      every=3,
    ).run()
  }
  // A ball and a box come down on boxes that sleep by then.
  Scene3D::new(
    blocks=floor,
    balls=[((0.3, 14.0, 0.2), still, 0.5, 1.0, 0.3, still)],
    turning=[
      crate((0.0, 0.5, 0.0), cube, upright3),
      crate((6.0, 0.5, 0.0), cube, upright3),
      crate((6.6, 14.0, 0.3), cube, around((1.0, 0.0, 1.0), 0.4)),
    ],
  ).run()
  // One in the other, a ball in a box, and one that only spins.
  Scene3D::new(
    balls=[((0.3, 0.2, -0.6), still, 0.25, 1.0, 0.3, still)],
    turning=[
      crate((0.0, 0.0, 0.0), (1.0, 1.0, 1.0), around((1.0, 2.0, 0.5), 0.5)),
      crate((5.0, 0.0, 0.0), cube, upright3),
      crate((5.0, 0.0, 0.0), cube, upright3),
      ((-6.0, 1.0, 2.0), still, cube, 1.0, 0.3, upright3, (0.3, -2.0, 1.1)),
    ],
    gravity=still,
  ).run()
  for seed in 1..<=4 {
    tumble(seed, speed=3.0)
    tumble(seed + 4, speed=150.0)
  }
  // The memory grows while either of the two contact lists is the old one.
  for speed in [5.0, 6.0, 7.0] {
    crush(speed)
  }
}

///|
fn joints3d() -> Unit {
  let still = (0.0, 0.0, 0.0)
  let floor = [((0.0, -0.5, 0.0), (12.0, 0.5, 12.0))]
  let post = (x : Double) => ((x, 6.0, 0.0), 0.1)
  let ball = (x : Double, y : Double, z : Double, mass : Double) => {
    ((x, y, z), still, 0.3, mass, 0.4, still)
  }
  // From three posts: a rigid rod, a spring, and a rod that starts without a length.
  for iterations in [(4, 1, 0), (3, 2, 1)] {
    Scene3D::new(
      rocks=[post(-4.0), post(0.0), post(4.0)],
      balls=[
        ball(-2.0, 6.0, 0.5, 1.0),
        ball(0.5, 4.0, 1.0, 2.0),
        ball(4.0, 6.0, 0.0, 1.0),
      ],
      rods=[
        (0, 3, still, still, 2.0, 0.0, 0.0),
        (1, 4, still, (0.1, 0.3, -0.1), 2.0, 2.0, 0.3),
        (2, 5, still, still, 1.5, 4.0, 1.0),
      ],
      iterations~,
      controls=true,
    ).run()
    // Pins beside the centre, rigid and soft, with a light and a heavy body.
    Scene3D::new(
      rocks=[post(-4.0), post(0.0), post(4.0)],
      balls=[ball(-2.0, 6.0, 0.5, 0.05), ball(1.0, 5.0, 1.0, 8.0)],
      turning=[
        (
          (5.0, 5.0, 0.3),
          still,
          (0.9, 0.2, 0.4),
          1.0,
          0.4,
          around((1.0, 2.0, 0.3), 0.8),
          (1.0, -2.0, 3.0),
        ),
      ],
      pins=[
        (0, 3, still, (-2.0, 0.1, 0.0), 0.0, 0.0),
        (1, 4, (0.0, -0.3, 0.0), (-1.0, 0.5, -1.0), 3.0, 0.2),
        (2, 5, still, (-0.9, 0.2, 0.4), 0.0, 1.0),
      ],
      iterations~,
      controls=true,
    ).run()
  }
  // A rod and two pins that pull on the same bodies: the rods come first.
  Scene3D::new(
    rocks=[post(0.0), post(4.0)],
    balls=[ball(1.5, 5.0, 0.0, 1.0), ball(3.0, 4.5, 0.4, 0.3)],
    rods=[(2, 3, (0.1, 0.0, 0.2), still, 1.2, 0.0, 0.0)],
    pins=[
      (0, 2, still, (-1.5, 1.0, 0.0), 0.0, 0.0),
      (1, 3, still, (1.0, 1.5, -0.4), 0.0, 0.0),
    ],
  ).run()
  // A chain of boxes between two posts falls slack on a ball, and a loose one on the floor.
  let link = (i : Int32, y : Double, z : Double) => {
    (
      (i.to_double() * 0.9 - 3.15, y, z),
      still,
      (0.4, 0.1, 0.15),
      0.5,
      0.5,
      upright3,
      still,
    )
  }
  let hinge = (a : Int32) => {
    (a, a + 1, (0.45, 0.0, 0.0), (-0.45, 0.0, 0.0), 0.0, 0.0)
  }
  let chain = Array::makei(7, i => hinge(i + 4))
  Scene3D::new(
    blocks=floor,
    rocks=[((-3.6, 4.0, 0.0), 0.05), ((3.3, 4.0, 0.0), 0.05)],
    balls=[((0.2, 2.5, 0.1), still, 0.6, 1.0, 0.4, still)],
    turning=[
      ..Array::makei(8, i => link(i, 4.0, 0.0)),
      ..Array::makei(5, i => link(i, 2.0 + 0.3 * i.to_double(), 3.0)),
    ],
    pins=[
      (1, 4, still, (-0.45, 0.0, 0.0), 0.0, 0.0),
      ..chain,
      (11, 2, (0.45, 0.0, 0.0), still, 5.0, 0.7),
      ..Array::makei(4, i => hinge(i + 12)),
    ],
    every=3,
  ).run()
  // Joints that hold nothing or cannot turn what they hold: two fixed bodies, two blocks,
  // and a block on a ball. A pair that sleeps is pulled by a third body.
  Scene3D::new(
    blocks=floor,
    rocks=[((-8.0, 3.0, 0.0), 0.2), ((-7.0, 3.0, 0.0), 0.2)],
    crates=[
      ((-4.0, 1.5, 0.0), still, (0.4, 0.4, 0.4), 1.0, 0.3),
      ((-3.0, 2.5, 0.0), still, (0.3, 0.4, 0.3), 2.0, 0.3),
      ((0.0, 2.0, 0.0), still, (0.4, 0.2, 0.4), 1.0, 0.3),
    ],
    balls=[
      ball(0.0, 3.0, 0.2, 1.0),
      ball(5.0, 0.3, 0.0, 1.0),
      ball(6.0, 0.3, 0.0, 1.0),
      ((6.0, 9.0, 0.0), (1.0, 0.0, 0.5), 0.3, 3.0, 0.4, still),
    ],
    rods=[
      (1, 2, still, still, 1.5, 0.0, 0.0),
      (3, 4, (0.4, 0.4, 0.0), still, 1.0, 0.0, 0.0),
      (7, 8, still, still, 1.0, 0.0, 0.0),
      (8, 9, still, still, 8.0, 1.0, 0.1),
    ],
    pins=[
      (2, 1, (0.5, 0.0, 0.0), (-0.5, 0.0, 0.0), 0.0, 0.0),
      (5, 6, (0.0, 0.5, 0.0), (0.0, -0.5, 0.0), 0.0, 0.0),
    ],
    controls=true,
  ).run()
}
