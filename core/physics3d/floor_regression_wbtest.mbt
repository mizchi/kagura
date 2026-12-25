///|
test "boxes remain on a thin floor away from the floor center" {
  for x in [-6.0, -3.0, 0.0, 3.0, 6.0] {
    let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.81, 0.0), 2.0)
    world.add_body(
      RigidBody::new_static(
        0,
        @math3d.Vec3::new(0.0, -0.125, 0.0),
        AABBShape(
          half_extents=@math3d.Vec3::new(9.0, 0.125, 9.0),
          offset=@math3d.Vec3::zero(),
        ),
      ),
    )
    world.add_body(
      RigidBody::new_dynamic(
        1,
        @math3d.Vec3::new(x, 0.5, -2.0),
        1.0,
        AABBShape(
          half_extents=@math3d.Vec3::new(0.5, 0.5, 0.5),
          offset=@math3d.Vec3::zero(),
        ),
      )
      .with_restitution(0.08)
      .with_friction(0.55),
    )
    for frame in 0..<600 {
      if frame == 120 {
        world.apply_impulse(1, @math3d.Vec3::new(0.0, -12.0, 0.0))
      }
      world.step(1.0 / 60.0)
      let body = world.get_body(1).unwrap()
      assert_true(
        body.position.y >= 0.43,
        msg="box x=\{x} frame=\{frame} y=\{body.position.y}",
      )
    }
  }
}

///|
test "fast boxes cannot tunnel through a thin floor" {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.81, 0.0), 2.0)
  world.add_body(
    RigidBody::new_static(
      0,
      @math3d.Vec3::new(0.0, -0.125, 0.0),
      AABBShape(
        half_extents=@math3d.Vec3::new(9.0, 0.125, 9.0),
        offset=@math3d.Vec3::zero(),
      ),
    ),
  )
  world.add_body({
    ..RigidBody::new_dynamic(
      1,
      @math3d.Vec3::new(3.0, 1.2, -2.0),
      1.0,
      AABBShape(
        half_extents=@math3d.Vec3::new(0.5, 0.5, 0.5),
        offset=@math3d.Vec3::zero(),
      ),
    ),
    velocity: @math3d.Vec3::new(0.0, -150.0, 0.0),
  })
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  assert_true(world.get_body(1).unwrap().position.y >= 0.43)
}

///|
test "fast spheres and boxes stop at thin walls without sticking to parallel motion" {
  for
    shape in [
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.4),
      AABBShape(
        half_extents=@math3d.Vec3::new(0.4, 0.4, 0.4),
        offset=@math3d.Vec3::zero(),
      ),
    ] {
    let world = PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
    world.add_body(
      RigidBody::new_static(
        0,
        @math3d.Vec3::zero(),
        AABBShape(
          half_extents=@math3d.Vec3::new(0.05, 5.0, 5.0),
          offset=@math3d.Vec3::zero(),
        ),
      ).with_restitution(0.0),
    )
    world.add_body({
      ..RigidBody::new_dynamic(1, @math3d.Vec3::new(-1.0, 0.0, 0.0), 1.0, shape).with_restitution(
        0.0,
      ),
      velocity: @math3d.Vec3::new(200.0, 0.0, 0.0),
    })
    for _ in 0..<30 {
      world.step(1.0 / 60.0)
      assert_true(world.get_body(1).unwrap().position.x <= -0.44)
    }
    // Moving tangentially after impact must remain free.
    world.apply_impulse(1, @math3d.Vec3::new(0.0, 0.0, 20.0))
    for _ in 0..<6 {
      world.step(1.0 / 60.0)
    }
    assert_true(world.get_body(1).unwrap().position.z > 1.0)
  }
}

///|
test "swept collision catches a fast sphere against a tilted thin box" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
  let rotation = @math3d.Quaternion::from_axis_angle(
    @math3d.Vec3::unit_x(),
    0.5,
  )
  let normal = rotation.rotate_vec3(@math3d.Vec3::unit_y())
  world.add_body({
    ..RigidBody::new_static(
      0,
      @math3d.Vec3::zero(),
      BoxShape(
        half_extents=@math3d.Vec3::new(3.0, 0.05, 3.0),
        offset=@math3d.Vec3::zero(),
      ),
    ).with_restitution(0.0),
    rotation,
  })
  world.add_body({
    ..RigidBody::new_dynamic(
      1,
      normal.scale(1.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.4),
    ).with_restitution(0.0),
    velocity: normal.scale(-200.0),
  })
  world.step(1.0 / 60.0)
  let ball = world.get_body(1).unwrap()
  assert_true(ball.position.dot(normal) >= 0.44)
  assert_true(ball.velocity.dot(normal).abs() < 0.01)
}

///|
test "axis aligned boxes cannot store angular impulses without rotating their collider" {
  let floor = RigidBody::new_static(
    0,
    @math3d.Vec3::zero(),
    AABBShape(
      half_extents=@math3d.Vec3::new(10.0, 0.1, 10.0),
      offset=@math3d.Vec3::zero(),
    ),
  )
  let box = RigidBody::new_dynamic(
    1,
    @math3d.Vec3::new(3.0, 0.59, 0.0),
    1.0,
    AABBShape(
      half_extents=@math3d.Vec3::new(0.5, 0.5, 0.5),
      offset=@math3d.Vec3::zero(),
    ),
  )
  assert_eq(box.inv_inertia, 0.0)
  let falling = { ..box, velocity: @math3d.Vec3::new(2.0, -3.0, 0.0), }
  let (_, stopped) = resolve_velocity3d(
    floor,
    falling,
    generate_contact(floor, falling).unwrap(),
  )
  assert_eq(stopped.angular_velocity.length(), 0.0)
  assert_true(stopped.velocity.y >= 0.0)
}

///|
/// A body that slides without friction on a floor whose top is at y = 0.
/// `tile` is the length of one floor box along x.
fn sliding_world3d(
  shape : ColliderShape,
  start : @math3d.Vec3,
  speed : Double,
  tile : Double,
) -> PhysicsWorld {
  let world = PhysicsWorld::new(@math3d.Vec3::new(0.0, -9.81, 0.0), 2.0)
  world.add_body(
    RigidBody::new_dynamic(0, start, 1.0, shape)
    .with_velocity(@math3d.Vec3::new(speed, 0.0, 0.0))
    .with_restitution(0.0)
    .with_friction(0.0),
  )
  for i in 0..<(400.0 / tile).to_int() {
    world.add_body(
      RigidBody::new_static(
        1 + i,
        @math3d.Vec3::new((i.to_double() + 0.4) * tile, -0.5, 0.0),
        AABBShape(
          half_extents=@math3d.Vec3::new(tile / 2.0, 0.5, 10.0),
          offset=@math3d.Vec3::zero(),
        ),
      ).with_friction(0.0),
    )
  }
  world
}

///|
test "a fast body keeps sliding on a floor" {
  let zero = @math3d.Vec3::zero()
  let half = @math3d.Vec3::new(0.5, 0.5, 0.5)
  let shapes : Array[ColliderShape] = [
    SphereShape(offset=zero, radius=0.5),
    AABBShape(half_extents=half, offset=zero),
    BoxShape(half_extents=half, offset=zero),
  ]
  for tile in [400.0, 4.0] { // one box, or many side by side
    for kind, shape in shapes {
      for height in [0.49, 0.5, 0.6, 2.0] {
        for speed in [40.0, 80.0, 150.0] {
          for is_bullet in [false, true] {
            let start = @math3d.Vec3::new(0.0, height, 0.0)
            let world = sliding_world3d(shape, start, speed, tile)
            world.bodies[0] = { ..world.bodies[0], is_bullet, }
            let label = "tile \{tile}, shape \{kind}, height \{height}, speed \{speed}, bullet \{is_bullet}"
            for _ in 0..<60 {
              world.step(1.0 / 60.0)
              assert_true(world.bodies[0].position.y > 0.4, msg=label)
            }
            let x = world.bodies[0].position.x
            assert_true(x > speed * 0.95, msg="\{label}: x \{x}")
          }
        }
      }
    }
  }
}

///|
test "a hit on a static box costs no time" {
  // Between two walls, without anything to lose speed to.
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
  for i, x in [-3.0, 3.0] {
    world.add_body(
      RigidBody::new_static(
        1 + i,
        @math3d.Vec3::new(x, 0.0, 0.0),
        AABBShape(
          half_extents=@math3d.Vec3::new(0.1, 5.0, 5.0),
          offset=@math3d.Vec3::zero(),
        ),
      ).with_restitution(1.0),
    )
  }
  world.add_body({
    ..RigidBody::new_dynamic(
      0,
      @math3d.Vec3::zero(),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.4),
    ),
    velocity: @math3d.Vec3::new(123.0, 0.0, 0.0),
    restitution: 1.0,
    linear_damping: 0.0,
  })
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  // 5 between the two turning points, 2.5 from the start to the first one:
  // 123 = 2.5 + 24 * 5 + 0.5, and it has turned 25 times.
  let ball = world.get_body(0).unwrap()
  assert_true((ball.position.x - 2.0).abs() < 1.0e-6)
  assert_true((ball.velocity.x + 123.0).abs() < 1.0e-6)
}

///|
test "a fast body cannot leave through the second of two walls" {
  // The floor takes most of a substep, and what is left of the motion is short.
  let zero = @math3d.Vec3::zero()
  for i in 0..<60 {
    let world = sliding_world3d(
      SphereShape(offset=zero, radius=0.4),
      @math3d.Vec3::new(0.0, 1.5 + 0.01 * i.to_double(), 0.0),
      150.0,
      400.0,
    )
    world.bodies[0] = {
      ..world.bodies[0],
      velocity: @math3d.Vec3::new(150.0, -150.0, 0.0),
    }
    world.add_body(
      RigidBody::new_static(
        1000,
        @math3d.Vec3::new(1.65, 0.0, 0.0),
        AABBShape(half_extents=@math3d.Vec3::new(0.05, 5.0, 5.0), offset=zero),
      ),
    )
    for _ in 0..<30 {
      world.step(1.0 / 60.0)
      let position = world.bodies[0].position
      assert_true(
        position.x < 1.22 && position.y > 0.38,
        msg="start \{i}: \{position.x}, \{position.y}",
      )
    }
  }
}
