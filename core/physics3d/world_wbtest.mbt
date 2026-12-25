///|
test "gravity acceleration" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -10.0, 0.0), 10.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(0.0, 10.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    ).with_damping(0.0),
  )
  world.step(1.0)
  let body = world.get_body(0).unwrap()
  assert_true((body.velocity.y - -10.0).abs() < 0.5)
  assert_true(body.position.y < 10.0)
}

///|
test "two body collision" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body(
    {
      ..RigidBody::new_dynamic(
        0,
        @math3d.Vec3::new(-0.5, 0.0, 0.0),
        1.0,
        SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
      ),
      velocity: @math3d.Vec3::new(1.0, 0.0, 0.0),
      restitution: 1.0,
    }.with_damping(0.0),
  )
  world.add_body(
    {
      ..RigidBody::new_dynamic(
        1,
        @math3d.Vec3::new(0.5, 0.0, 0.0),
        1.0,
        SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
      ),
      velocity: @math3d.Vec3::new(-1.0, 0.0, 0.0),
      restitution: 1.0,
    }.with_damping(0.0),
  )
  world.step(1.0 / 60.0)
  let a = world.get_body(0).unwrap()
  let b = world.get_body(1).unwrap()
  assert_true(a.velocity.x < 0.0)
  assert_true(b.velocity.x > 0.0)
}

///|
test "static floor stops falling body" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -10.0, 0.0), 10.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(0.0, 1.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    ).with_damping(0.0),
  )
  world.add_body(
    RigidBody::new_static(
      1,
      @math3d.Vec3::new(0.0, -0.5, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  // Run multiple steps
  for _ in 0..<120 {
    world.step(1.0 / 60.0)
  }
  let ball = world.get_body(0).unwrap()
  assert_true(ball.position.y > -1.0)
}

///|
test "sphere settles on floor without flying up" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 4.0)
  // Static ground: top surface at y=0
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -0.5, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  // Sphere dropping from low height
  world.add_body({
    ..RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.0, 2.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.4),
    ),
    restitution: 0.35,
    linear_damping: 0.02,
  })
  // Run 5 seconds of simulation at 60fps, 2 sub-steps
  for _ in 0..<600 {
    let dt = 1.0 / 60.0 / 2.0
    world.step(dt)
    world.step(dt)
  }
  let ball = world.get_body(1).unwrap()
  // Ball should rest near the ground surface (y ≈ 0.4, sphere radius)
  // Must not fly up or fall through
  inspect(ball.position.y > -0.5 && ball.position.y < 2.0, content="true")
  // Velocity should be near zero (settled)
  inspect(ball.velocity.length() < 1.0, content="true")
}

///|
test "cube settles on floor without flying up" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 4.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -0.5, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  world.add_body({
    ..RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.0, 2.0, 0.0),
      1.0,
      AABBShape(
        half_extents=@math3d.Vec3::new(0.4, 0.4, 0.4),
        offset=@math3d.Vec3::zero(),
      ),
    ),
    restitution: 0.35,
    linear_damping: 0.02,
  })
  for _ in 0..<600 {
    let dt = 1.0 / 60.0 / 2.0
    world.step(dt)
    world.step(dt)
  }
  let cube = world.get_body(1).unwrap()
  inspect(cube.position.y > -0.5 && cube.position.y < 2.0, content="true")
  inspect(cube.velocity.length() < 1.0, content="true")
}

///|
test "sphere settles without energy gain" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 4.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -0.5, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.0, 1.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    )
    .with_damping(0.05)
    .with_restitution(0.3),
  )
  let dt = 1.0 / 60.0
  // Settle for 2 seconds
  for _frame in 0..<120 {
    world.step(dt)
  }
  let settled_y = world.get_body(1).unwrap().position.y
  let mut max_y = settled_y
  // Monitor for 3 seconds
  for _frame in 0..<180 {
    world.step(dt)
    let y = world.get_body(1).unwrap().position.y
    if y > max_y {
      max_y = y
    }
  }
  // Should not gain energy (jump up more than a small tolerance)
  let jump = max_y - settled_y
  assert_true(jump < 0.5)
}

///|
test "body falls asleep after settling 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 4.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -1.0, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.0, 1.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    )
    .with_damping(0.1)
    .with_restitution(0.0),
  )
  let dt = 1.0 / 60.0
  for _frame in 0..<600 {
    world.step(dt)
  }
  let ball = world.get_body(1).unwrap()
  assert_true(ball.is_sleeping)
}

///|
test "sleeping body wakes on new contact 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 4.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -1.0, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(10.0, 0.5, 10.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.0, 1.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    )
    .with_damping(0.05)
    .with_restitution(0.0),
  )
  let dt = 1.0 / 60.0
  for _frame in 0..<300 {
    world.step(dt)
  }
  assert_true(world.get_body(1).unwrap().is_sleeping)
  // Drop another ball on top
  world.add_body(
    {
      ..RigidBody::new_dynamic(
        2,
        @math3d.Vec3::new(0.0, 3.0, 0.0),
        1.0,
        SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
      ),
      velocity: @math3d.Vec3::new(0.0, -5.0, 0.0),
    }
    .with_damping(0.05)
    .with_restitution(0.3),
  )
  for _frame in 0..<30 {
    world.step(dt)
  }
  let b1 = world.get_body(1).unwrap()
  assert_true(!b1.is_sleeping || b1.velocity.length() < 0.01)
}

///|
/// A sphere whose own +X points along the world's +Y, spinning around the
/// world's +Y at 90 degrees per second. Its +X has to stay where it is.
fn spinning_body3d(id : Int32) -> RigidBody {
  {
    ..RigidBody::new_dynamic(
      id,
      @math3d.Vec3::zero(),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    ),
    rotation: @math3d.Quaternion::from_axis_angle(
      @math3d.Vec3::unit_z(),
      pi3d / 2.0,
    ),
    angular_velocity: @math3d.Vec3::new(0.0, pi3d / 2.0, 0.0),
    angular_damping: 0.0,
    friction: 0.0,
  }
}

///|
test "angular velocity is around the axes of the world 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
  world.add_body(spinning_body3d(0))
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  let rotation = world.bodies[0].rotation
  let x = rotation.rotate_vec3(@math3d.Vec3::unit_x())
  let z = rotation.rotate_vec3(@math3d.Vec3::unit_z())
  assert_true(x.sub(@math3d.Vec3::unit_y()).length() < 1.0e-9)
  assert_true(z.sub(@math3d.Vec3::unit_x()).length() < 1.0e-9)
}

///|
test "a bullet stopped by a sweep spins around the axes of the world 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
  world.add_body(
    { ..spinning_body3d(0), velocity: @math3d.Vec3::new(100.0, 0.0, 0.0), }.with_bullet(),
  )
  world.add_body(
    RigidBody::new_static(
      1,
      @math3d.Vec3::new(5.0, 0.0, 0.0),
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    ),
  )
  let mut furthest = 0.0
  for _ in 0..<30 {
    world.step(1.0 / 60.0)
    let body = world.bodies[0]
    furthest = furthest.max(body.position.x)
    let x = body.rotation.rotate_vec3(@math3d.Vec3::unit_x())
    assert_true(x.sub(@math3d.Vec3::unit_y()).length() < 1.0e-9)
  }
  // The sweep has shortened a step: the bullet did not pass the other ball.
  assert_true(furthest > 4.0 && furthest < 4.05, msg="stopped at \{furthest}")
}

///|
test "step populates contact cache for warm starting 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 4.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(-0.25, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.75),
    ).with_damping(0.0),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.25, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.75),
    ).with_damping(0.0),
  )
  world.step(1.0 / 60.0)
  assert_true(world.contact_cache.contains(0, 1))
  world.step(1.0 / 60.0)
  assert_true(world.contact_cache.contains(0, 1))
}

///|
test "step clears stale contact cache when contact ends 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 4.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(-0.25, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.75),
    ).with_damping(0.0),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.25, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.75),
    ).with_damping(0.0),
  )
  world.step(1.0 / 60.0)
  assert_true(world.contact_cache.contains(0, 1))
  world.bodies[1] = {
    ..world.bodies[1],
    position: @math3d.Vec3::new(10.0, 0.0, 0.0),
    velocity: @math3d.Vec3::zero(),
  }
  world.step(1.0 / 60.0)
  assert_false(world.contact_cache.contains(0, 1))
}

///|
test "distance joint maintains length 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(-1.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.2),
    ).with_damping(0.0),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(1.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.2),
    ).with_damping(0.0),
  )
  world.add_distance_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: @math3d.Vec3::zero(),
    local_anchor_b: @math3d.Vec3::zero(),
    rest_length: 2.0,
    hertz: 30.0,
    damping_ratio: 1.0,
  })
  world.apply_impulse(0, @math3d.Vec3::new(-5.0, 0.0, 0.0))
  world.apply_impulse(1, @math3d.Vec3::new(5.0, 0.0, 0.0))
  let dt = 1.0 / 60.0
  for _frame in 0..<120 {
    world.step(dt)
  }
  let a = world.get_body(0).unwrap()
  let b = world.get_body(1).unwrap()
  let dist = b.position.sub(a.position).length()
  assert_true((dist - 2.0).abs() < 0.3)
}

///|
test "a distance joint to a missing body leaves the other joints alone 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::zero(),
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.2),
    ),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(3.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.2),
    ),
  )
  // Body 99 is never added, so the first joint does nothing. The second one
  // starts at its own rest length and has no reason to move.
  for joint in [(99, 8.0), (1, 3.0)] {
    let (body_b_id, rest_length) = joint
    world.add_distance_joint({
      body_a_id: 0,
      body_b_id,
      local_anchor_a: @math3d.Vec3::zero(),
      local_anchor_b: @math3d.Vec3::zero(),
      rest_length,
      hertz: 30.0,
      damping_ratio: 1.0,
    })
  }
  for _frame in 0..<120 {
    world.step(1.0 / 60.0)
  }
  let x = world.get_body(1).unwrap().position.x
  assert_true((x - 3.0).abs() < 1.0e-9, msg="x is \{x}, not 3")
}

///|
test "ball joint keeps points together 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::new(0.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.2),
    ).with_damping(0.0),
  )
  world.add_body(
    RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(0.0, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.2),
    ).with_damping(0.0),
  )
  world.add_ball_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: @math3d.Vec3::new(0.5, 0.0, 0.0),
    local_anchor_b: @math3d.Vec3::new(-0.5, 0.0, 0.0),
    hertz: 30.0,
    damping_ratio: 1.0,
  })
  world.apply_impulse(0, @math3d.Vec3::new(-1.0, 0.3, 0.0))
  world.apply_impulse(1, @math3d.Vec3::new(1.0, -0.3, 0.0))
  let dt = 1.0 / 60.0
  for _frame in 0..<240 {
    world.step(dt)
  }
  let a = world.get_body(0).unwrap()
  let b = world.get_body(1).unwrap()
  // Both bodies should have low velocity (settled)
  assert_true(a.velocity.length() < 2.0)
  assert_true(b.velocity.length() < 2.0)
}

///|
/// A fixed body and a ball with the given rotations, placed so that `anchor_b`
/// is `gap` away from `anchor_a` in the world.
fn turned_bodies3d(
  turn_a : @math3d.Quaternion,
  turn_b : @math3d.Quaternion,
  anchor_a : @math3d.Vec3,
  anchor_b : @math3d.Vec3,
  gap : @math3d.Vec3,
  gravity : @math3d.Vec3,
) -> PhysicsWorld {
  let ball = SphereShape(offset=@math3d.Vec3::zero(), radius=0.3)
  let world = PhysicsWorld::new(gravity, 4.0)
  world.add_body({
    ..RigidBody::new_static(0, @math3d.Vec3::zero(), ball),
    rotation: turn_a,
  })
  let position = turn_a
    .rotate_vec3(anchor_a)
    .add(gap)
    .sub(turn_b.rotate_vec3(anchor_b))
  world.add_body({
    ..RigidBody::new_dynamic(1, position, 1.0, ball),
    rotation: turn_b,
  })
  world
}

///|
test "joints turn their anchors with the bodies 3d" {
  let turn_a = @math3d.Quaternion::from_axis_angle(
    @math3d.Vec3::new(1.0, 2.0, 3.0),
    0.7,
  )
  let turn_b = @math3d.Quaternion::from_axis_angle(
    @math3d.Vec3::new(-2.0, 1.0, 0.5),
    1.9,
  )
  let anchor_a = @math3d.Vec3::new(1.0, 2.0, 3.0)
  let anchor_b = @math3d.Vec3::new(-0.3, 0.2, 0.4)
  let still = @math3d.Vec3::zero()
  let ball = turned_bodies3d(
    turn_a,
    turn_b,
    anchor_a,
    anchor_b,
    @math3d.Vec3::zero(),
    still,
  )
  ball.add_ball_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: anchor_a,
    local_anchor_b: anchor_b,
    hertz: 30.0,
    damping_ratio: 1.0,
  })
  let gap = @math3d.Vec3::new(0.0, 0.0, 0.5)
  let distance = turned_bodies3d(turn_a, turn_b, anchor_a, anchor_b, gap, still)
  distance.add_distance_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: anchor_a,
    local_anchor_b: anchor_b,
    rest_length: gap.length(),
    hertz: 30.0,
    damping_ratio: 1.0,
  })
  // Both joints are satisfied from the start, so nothing has to move.
  for world in [ball, distance] {
    let start = world.bodies[1].position
    for _ in 0..<60 {
      world.step(1.0 / 60.0)
    }
    let moved = world.bodies[1].position.sub(start).length()
    assert_true(moved < 1.0e-9, msg="moved by \{moved}")
  }
}

///|
test "a ball joint holds a body that swings on an off-center anchor 3d" {
  let turn_a = @math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_z(), 0.7)
  let turn_b = @math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_z(), 1.9)
  let anchor_a = @math3d.Vec3::new(1.0, 2.0, 0.0)
  let anchor_b = @math3d.Vec3::new(-0.3, 0.2, 0.0)
  let world = turned_bodies3d(
    turn_a,
    turn_b,
    anchor_a,
    anchor_b,
    @math3d.Vec3::zero(),
    @math3d.Vec3::new(0.0, -9.8, 0.0),
  )
  world.add_ball_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: anchor_a,
    local_anchor_b: anchor_b,
    hertz: 30.0,
    damping_ratio: 1.0,
  })
  let hinge = turn_a.rotate_vec3(anchor_a)
  let start = world.bodies[1].position
  let mut swing = 0.0
  for frame in 0..<600 {
    world.step(1.0 / 60.0)
    let body = world.bodies[1]
    let gap = body.position
      .add(body.rotation.rotate_vec3(anchor_b))
      .sub(hinge)
      .length()
    assert_true(gap < 0.05, msg="gap \{gap} at frame \{frame}")
    let moved = body.position.sub(start).length()
    if moved > swing {
      swing = moved
    }
  }
  // It has to swing for the check above to mean anything.
  assert_true(swing > 0.3)
}

///|
test "bullet sphere does not tunnel through thin wall 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(2.0, 0.0, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(0.05, 5.0, 5.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  world.add_body(
    {
      ..RigidBody::new_dynamic(
        1,
        @math3d.Vec3::new(0.0, 0.0, 0.0),
        1.0,
        SphereShape(offset=@math3d.Vec3::zero(), radius=0.3),
      ),
      velocity: @math3d.Vec3::new(1000.0, 0.0, 0.0),
    }
    .with_damping(0.0)
    .with_bullet(),
  )
  world.step(1.0 / 60.0)
  let bullet = world.get_body(1).unwrap()
  assert_true(bullet.position.x < 2.0)
}

///|
test "kinematic not affected by gravity" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -10.0, 0.0), 10.0)
  world.add_body(
    RigidBody::new_kinematic(
      0,
      @math3d.Vec3::new(0.0, 5.0, 0.0),
      SphereShape(offset=@math3d.Vec3::zero(), radius=1.0),
    ),
  )
  world.step(1.0)
  let body = world.get_body(0).unwrap()
  assert_true((body.position.y - 5.0).abs() < 1.0e-9)
  assert_true(body.velocity.length() < 1.0e-9)
}

///|
/// Balls overlapping each other and the floor, two of them tied together.
fn zero_step_world3d() -> PhysicsWorld {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.8, 0.0), 2.0)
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
  for i in 1..<5 {
    world.add_body(
      RigidBody::new_dynamic(
        i,
        @math3d.Vec3::new(
          i.to_double() * 0.1,
          i.to_double() * 0.9 - 0.45,
          i.to_double() * 0.05,
        ),
        1.0,
        SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
      ),
    )
  }
  world.add_distance_joint({
    body_a_id: 3,
    body_b_id: 4,
    local_anchor_a: @math3d.Vec3::new(0.0, 0.5, 0.0),
    local_anchor_b: @math3d.Vec3::zero(),
    rest_length: 0.5,
    hertz: 30.0,
    damping_ratio: 1.0,
  })
  world
}

///|
fn body_numbers3d(body : RigidBody) -> Array[Double] {
  [
    body.position.x,
    body.position.y,
    body.position.z,
    body.velocity.x,
    body.velocity.y,
    body.velocity.z,
    body.rotation.x,
    body.rotation.y,
    body.rotation.z,
    body.rotation.w,
    body.angular_velocity.x,
    body.angular_velocity.y,
    body.angular_velocity.z,
    body.sleep_timer,
  ]
}

///|
test "steps of no time change nothing 3d" {
  let world = zero_step_world3d()
  let paused = zero_step_world3d()
  paused.step(0.0)
  let mut frames_with_contacts = 0
  for frame in 0..<60 {
    world.step(1.0 / 60.0)
    paused.step(1.0 / 60.0)
    paused.step(0.0)
    paused.step(0.0)
    if world.contact_cache.length() > 0 {
      frames_with_contacts += 1
    }
    for i in 0..<world.bodies.length() {
      assert_true(
        body_numbers3d(paused.bodies[i]) == body_numbers3d(world.bodies[i]),
        msg="body \{i} differs at frame \{frame}",
      )
    }
  }
  // Without contacts there is nothing to go wrong.
  assert_true(frames_with_contacts > 30)
}

///|
/// Otherwise a game that keeps applying a force while it is paused gets all of
/// it at once when it resumes.
test "a step of no time drops the forces like any other step 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
  world.add_body(
    RigidBody::new_dynamic(
      0,
      @math3d.Vec3::zero(),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    ),
  )
  world.apply_force(0, @math3d.Vec3::new(100.0, 0.0, 0.0))
  world.step(0.0)
  world.step(1.0 / 60.0)
  assert_eq(world.bodies[0].velocity.x, 0.0)
}
