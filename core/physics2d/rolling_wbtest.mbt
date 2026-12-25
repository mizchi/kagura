///|
/// A solid disc that rolls without slipping gains 2/3 of the pull along the
/// floor. Warm starting used to push the disc without turning it, which cost
/// more than half of that.
test "a disc rolls as fast as a solid disc does, once gravity leans" {
  let v = @vector.Vec2::new
  let mut world = PhysicsWorld2D::new(v(0.0, 20.0), 2.0)
  let floor = AABBShape2D(v(40.0, 0.5), v(0.0, 0.0))
  world.add_body(RigidBody2D::new_static(0, v(0.0, 0.5), floor))
  world.add_body({
    ..RigidBody2D::new_dynamic(
      1,
      v(0.0, -0.5),
      1.0,
      CircleShape(v(0.0, 0.0), 0.5),
    ),
    linear_damping: 0.0,
    angular_damping: 0.0,
    restitution: 0.0,
  })
  for _ in 0..<90 {
    world.step(1.0 / 60.0)
  }
  assert_true(world.bodies[1].is_sleeping)
  world = { ..world, gravity: v(4.0, 20.0), }
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  let expected = 4.0 * 2.0 / 3.0
  assert_true(
    (world.bodies[1].velocity.x - expected).abs() < expected * 0.05,
    msg="speed \{world.bodies[1].velocity.x}",
  )
}
