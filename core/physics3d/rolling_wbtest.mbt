///|
/// A ball at rest on a floor of tiles, then one second under a gravity that
/// leans sideways. Returns its speed.
fn roll_after_rest(tile : Double) -> RigidBody {
  let v = @math3d.Vec3::new
  let mut world = PhysicsWorld::new(v(0.0, -20.0, 0.0), 2.0)
  let count = (40.0 / tile).to_int()
  for i in 0..<count {
    let half = v(tile / 2.0, 0.5, 2.0)
    world.add_body(
      RigidBody::new_static(
        i,
        v(i.to_double() * tile, -0.5, 0.0),
        AABBShape(half_extents=half, offset=v(0.0, 0.0, 0.0)),
      ),
    )
  }
  let ball = SphereShape(offset=v(0.0, 0.0, 0.0), radius=0.5)
  world.add_body({
    ..RigidBody::new_dynamic(count, v(0.0, 0.5, 0.0), 1.0, ball),
    linear_damping: 0.0,
    angular_damping: 0.0,
    restitution: 0.0,
  })
  for _ in 0..<90 {
    world.step(1.0 / 60.0)
  }
  assert_sleeping(world.bodies[count])
  world = { ..world, gravity: v(4.0, -20.0, 0.0), }
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  world.bodies[count]
}

///|
fn assert_sleeping(body : RigidBody) -> Unit {
  guard! body.is_sleeping
}

///|
/// A solid ball that rolls without slipping gains 5/7 of the pull along the
/// floor. Warm starting used to push the ball without turning it, which cost a
/// fifth of that, and two fifths on a floor with seams.
test "a ball rolls as fast as a solid ball does, once gravity leans" {
  let expected = 4.0 * 5.0 / 7.0
  for tile in [40.0, 1.0] {
    let ball = roll_after_rest(tile)
    assert_true((ball.velocity.x - expected).abs() < expected * 0.05)
    assert_true(
      (ball.velocity.x + ball.angular_velocity.z * 0.5).abs() < expected * 0.05,
    )
  }
}

///|
test "a body that came to rest moves again when given a velocity" {
  let ball = RigidBody::new_dynamic(
    0,
    @math3d.Vec3::zero(),
    1.0,
    SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
  )
  let asleep = { ..ball, is_sleeping: true, sleep_timer: 9.0, }
  let awake = asleep.with_velocity(@math3d.Vec3::new(1.0, 0.0, 0.0))
  assert_true(!awake.is_sleeping)
  assert_eq(awake.sleep_timer, 0.0)
  assert_eq(awake.velocity.x, 1.0)
}
