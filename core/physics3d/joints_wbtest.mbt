///|
/// A fixed body at the origin and a ball at `position`.
fn hanging_world3d(
  position : @math3d.Vec3,
  mass : Double,
  relax_iterations : Int32,
) -> PhysicsWorld {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 2.0, solver_config={
    ..SolverConfig3D::default(),
    relax_iterations,
  })
  let ball = SphereShape(offset=@math3d.Vec3::zero(), radius=0.1)
  world.add_body(RigidBody::new_static(0, @math3d.Vec3::zero(), ball))
  world.add_body(RigidBody::new_dynamic(1, position, mass, ball))
  world
}

///|
test "a distance joint at 0 hertz is rigid 3d" {
  // Rigid joints do not stretch under a heavy body, soft ones do.
  for mass in [1.0, 100.0] {
    for relax_iterations in [0, 1] {
      // Starts 1 too far away.
      let world = hanging_world3d(
        @math3d.Vec3::new(3.0, 0.0, 0.0),
        mass,
        relax_iterations,
      )
      world.add_distance_joint({
        body_a_id: 0,
        body_b_id: 1,
        local_anchor_a: @math3d.Vec3::zero(),
        local_anchor_b: @math3d.Vec3::zero(),
        rest_length: 2.0,
        hertz: 0.0,
        damping_ratio: 1.0,
      })
      for frame in 0..<600 {
        world.step(1.0 / 60.0)
        if frame >= 30 {
          let length = world.bodies[1].position.length()
          assert_true(
            (length - 2.0).abs() < 0.02,
            msg="mass \{mass}, relax \{relax_iterations}, frame \{frame}: length \{length}",
          )
        }
      }
    }
  }
}

///|
test "a ball joint at 0 hertz is rigid 3d" {
  let anchor = @math3d.Vec3::new(0.0, -1.0, 0.0)
  for mass in [1.0, 100.0] {
    for relax_iterations in [0, 1] {
      // Starts beside the point it is tied to.
      let world = hanging_world3d(
        @math3d.Vec3::new(0.5, -1.0, 0.3),
        mass,
        relax_iterations,
      )
      world.add_ball_joint({
        body_a_id: 0,
        body_b_id: 1,
        local_anchor_a: anchor,
        local_anchor_b: @math3d.Vec3::zero(),
        hertz: 0.0,
        damping_ratio: 1.0,
      })
      for frame in 0..<600 {
        world.step(1.0 / 60.0)
        if frame >= 30 {
          let gap = world.bodies[1].position.sub(anchor).length()
          assert_true(
            gap < 0.001,
            msg="mass \{mass}, relax \{relax_iterations}, frame \{frame}: gap \{gap}",
          )
        }
      }
    }
  }
}

///|
test "a ball joint holds light bodies on long arms 3d" {
  let zero = @math3d.Vec3::zero()
  // Askew, so that every axis takes part.
  let arm = @math3d.Vec3::new(0.6, 0.1, 0.45)
  // The lighter a body turns, the further it gets within a substep.
  for item in [(0.05, 0.6), (0.2, 0.1), (0.5, 0.03)] {
    let (radius, limit) = item
    for hertz in [30.0, 0.0] {
      for relax_iterations in [0, 1] {
        let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 2.0, solver_config={
          ..SolverConfig3D::default(),
          relax_iterations,
        })
        world.add_body(
          RigidBody::new_static(0, zero, SphereShape(offset=zero, radius=0.01)),
        )
        // Two links.
        for i in 1..<3 {
          world.add_body(
            RigidBody::new_dynamic(
              i,
              arm.scale(2.0 * i.to_double() - 1.0),
              1.0,
              SphereShape(offset=zero, radius~),
            ),
          )
          world.add_ball_joint({
            body_a_id: i - 1,
            body_b_id: i,
            local_anchor_a: if i == 1 {
              zero
            } else {
              arm
            },
            local_anchor_b: arm.negate(),
            hertz,
            damping_ratio: 1.0,
          })
        }
        let anchor = (i : Int32, offset : @math3d.Vec3) => {
          let body = world.bodies[i]
          body.position.add(body.rotation.rotate_vec3(offset))
        }
        for frame in 0..<600 {
          world.step(1.0 / 60.0)
          let gap = anchor(1, arm.negate())
            .length()
            .max(anchor(2, arm.negate()).sub(anchor(1, arm)).length())
          assert_true(
            gap < limit,
            msg="radius \{radius}, hertz \{hertz}, relax \{relax_iterations}, frame \{frame}: gap \{gap}",
          )
        }
      }
    }
  }
}

///|
test "one rigid solve stops the anchors of a ball joint from parting 3d" {
  let v = @math3d.Vec3::new
  let shape = SphereShape(offset=@math3d.Vec3::zero(), radius=0.2)
  let bodies = [
    {
      ..RigidBody::new_dynamic(0, v(0.3, -0.2, 0.7), 2.0, shape),
      velocity: v(1.0, -2.0, 0.5),
      rotation: @math3d.Quaternion::from_axis_angle(v(1.0, 2.0, 3.0), 0.7),
      angular_velocity: v(3.0, -1.0, 2.0),
    },
    {
      ..RigidBody::new_dynamic(1, v(-0.5, 0.9, 0.1), 0.7, shape),
      velocity: v(-0.5, 4.0, -3.0),
      rotation: @math3d.Quaternion::from_axis_angle(v(-2.0, 1.0, 0.5), 1.9),
      angular_velocity: v(-5.0, 0.5, 4.0),
    },
  ]
  let index = BodyIndex3D::new()
  index.ensure(bodies)
  let joint : BallJoint3D = {
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: v(0.8, 0.5, -0.6),
    local_anchor_b: v(-0.3, 1.1, 0.4),
    hertz: 30.0,
    damping_ratio: 1.0,
  }
  let c = precompute_ball_joint3d(joint, bodies, index, 1.0 / 240.0).unwrap()
  let vel = VelocityState3D::new()
  vel.load(bodies)
  solve_ball_joint3d([c], 0, bodies, vel, false)
  vel.store(bodies)
  let at = (body : RigidBody, r : @math3d.Vec3) => {
    body.velocity.add(body.angular_velocity.cross(r))
  }
  assert_true(at(bodies[1], c.r_b).sub(at(bodies[0], c.r_a)).length() < 1.0e-9)
}

///|
test "a ball joint between static bodies does nothing 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 2.0)
  let ball = SphereShape(offset=@math3d.Vec3::zero(), radius=0.1)
  for i in 0..<2 {
    let position = @math3d.Vec3::new(i.to_double(), 0.0, 0.0)
    world.add_body(RigidBody::new_static(i, position, ball))
  }
  world.add_ball_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: @math3d.Vec3::zero(),
    local_anchor_b: @math3d.Vec3::zero(),
    hertz: 0.0,
    damping_ratio: 1.0,
  })
  world.step(1.0 / 60.0)
  assert_eq(world.bodies[1].velocity.length(), 0.0)
  assert_eq(world.bodies[1].angular_velocity.length(), 0.0)
}
