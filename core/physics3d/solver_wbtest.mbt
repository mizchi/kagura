///|
test "symmetric bounce - equal mass" {
  let a = {
    ..RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(-0.5, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
    ),
    velocity: @math3d.Vec3::new(1.0, 0.0, 0.0),
    restitution: 1.0,
  }
  let b = {
    ..RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.5, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
    ),
    velocity: @math3d.Vec3::new(-1.0, 0.0, 0.0),
    restitution: 1.0,
  }
  let contact : Contact = {
    body_a_id: 0,
    body_b_id: 1,
    normal: @math3d.Vec3::new(1.0, 0.0, 0.0),
    penetration: 1.0,
    contact_point: @math3d.Vec3::zero(),
  }
  let (a2, b2) = resolve_contact(a, b, contact)
  assert_true((a2.velocity.x - -1.0).abs() < 1.0e-6)
  assert_true((b2.velocity.x - 1.0).abs() < 1.0e-6)
}

///|
test "static floor bounce" {
  let ball = {
    ..RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(0.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
    ),
    velocity: @math3d.Vec3::new(0.0, -5.0, 0.0),
    restitution: 1.0,
  }
  let floor = RigidBody::new_static(
    1,
    @math3d.Vec3::new(0.0, -1.5, 0.0),
    AABBShape(
      half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
      offset=@math3d.Vec3::zero(),
    ),
  )
  let contact : Contact = {
    body_a_id: 0,
    body_b_id: 1,
    normal: @math3d.Vec3::new(0.0, -1.0, 0.0),
    penetration: 0.5,
    contact_point: @math3d.Vec3::new(0.0, -1.0, 0.0),
  }
  let (ball2, _) = resolve_contact(ball, floor, contact)
  assert_true(ball2.velocity.y > 0.0)
}

///|
test "both static - no change" {
  let a = RigidBody::new_static(
    0,
    @math3d.Vec3::zero(),
    AABBShape(half_extents=@math3d.Vec3::one(), offset=@math3d.Vec3::zero()),
  )
  let b = RigidBody::new_static(
    1,
    @math3d.Vec3::new(1.0, 0.0, 0.0),
    AABBShape(half_extents=@math3d.Vec3::one(), offset=@math3d.Vec3::zero()),
  )
  let contact : Contact = {
    body_a_id: 0,
    body_b_id: 1,
    normal: @math3d.Vec3::new(1.0, 0.0, 0.0),
    penetration: 1.0,
    contact_point: @math3d.Vec3::new(0.5, 0.0, 0.0),
  }
  let (a2, b2) = resolve_contact(a, b, contact)
  assert_true(a2.velocity.length() < 1.0e-9)
  assert_true(b2.velocity.length() < 1.0e-9)
}

///|
test "friction reduces tangential velocity" {
  let a = {
    ..RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(0.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
    ),
    velocity: @math3d.Vec3::new(3.0, -1.0, 0.0),
    restitution: 0.0,
    friction: 0.5,
  }
  let floor = {
    ..RigidBody::new_static(
      1,
      @math3d.Vec3::new(0.0, -1.5, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
    friction: 0.5,
  }
  let contact : Contact = {
    body_a_id: 0,
    body_b_id: 1,
    normal: @math3d.Vec3::new(0.0, -1.0, 0.0),
    penetration: 0.5,
    contact_point: @math3d.Vec3::new(0.0, -1.0, 0.0),
  }
  let (a2, _) = resolve_contact(a, floor, contact)
  assert_true(a2.velocity.x.abs() < 3.0)
}

///|
/// A floor whose top is at y = 0 and a column of balls above it, in rigid
/// contacts: `contact_hertz` is 0.
fn rigid_contact_world3d(
  heights : Array[Double],
  relax_iterations : Int32,
) -> PhysicsWorld {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 2.0, solver_config={
    ..SolverConfig3D::default(),
    contact_hertz: 0.0,
    relax_iterations,
  })
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -0.5, 0.0),
      AABBShape(
        offset=@math3d.Vec3::zero(),
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
      ),
    ),
  )
  for i, y in heights {
    world.add_body(
      RigidBody::new_dynamic(
        i + 1,
        @math3d.Vec3::new(i.to_double() * 0.05, y, 0.0),
        1.0,
        SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
      ),
    )
  }
  world
}

///|
test "contacts at 0 hertz are rigid and hold bodies up 3d" {
  for relax_iterations in [0, 1] {
    let world = rigid_contact_world3d([0.6, 1.7, 2.8], relax_iterations)
    for _ in 0..<300 {
      world.step(1.0 / 60.0)
      for body in world.bodies {
        // Also false for NaN.
        assert_true(body.position.y > -0.6 && body.position.y < 3.0)
        assert_true(body.velocity.length() < 10.0)
      }
    }
    for i in 1..<4 {
      assert_true(world.bodies[i].position.y > 0.4)
    }
  }
}

///|
test "contacts at 0 hertz do not push overlap out 3d" {
  let world = rigid_contact_world3d([0.4], 0)
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  assert_true((world.bodies[1].position.y - 0.4).abs() < 1.0e-9)
}
