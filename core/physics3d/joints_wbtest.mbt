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
