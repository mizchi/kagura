///|
fn bullet3d(id : Int32, x : Double, speed : Double) -> RigidBody {
  {
    ..RigidBody::new_dynamic(
      id,
      @math3d.Vec3::new(x, 0.0, 0.0),
      1.0,
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.3),
    ),
    velocity: @math3d.Vec3::new(speed, 0.0, 0.0),
    friction: 0.0,
  }
  .with_damping(0.0)
  .with_bullet()
}

///|
fn thin_wall3d(id : Int32, x : Double) -> RigidBody {
  RigidBody::new_static(
    id,
    @math3d.Vec3::new(x, 0.0, 0.0),
    AABBShape(
      half_extents=@math3d.Vec3::new(0.05, 5.0, 5.0),
      offset=@math3d.Vec3::zero(),
    ),
  )
}

///|
/// Their near side is 0.5 from the center, once the box has made a quarter turn.
fn bullet_targets3d() -> Array[ColliderShape] {
  let offset = @math3d.Vec3::zero()
  [
    SphereShape(offset~, radius=0.5),
    AABBShape(half_extents=@math3d.Vec3::new(0.5, 2.0, 0.5), offset~),
    BoxShape(half_extents=@math3d.Vec3::new(2.0, 0.5, 0.5), offset~),
  ]
}

///|
fn quarter_turn3d() -> @math3d.Quaternion {
  @math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_z(), pi3d / 2.0)
}

///|
test "a bullet hits what is in its way 3d" {
  let zero = @math3d.Vec3::zero()
  let at = @math3d.Vec3::new(5.0, 0.0, 0.0)
  for collider in bullet_targets3d() {
    for speed in [40.0, 200.0, 1000.0] {
      for bullet_first in [true, false] {
        for fixed in [true, false] {
          let world = PhysicsWorld::new(zero, 10.0)
          let bullet = bullet3d(0, 0.0, speed)
          let target = if fixed {
            RigidBody::new_static(1, at, collider)
          } else {
            RigidBody::new_dynamic(1, at, 1.0, collider).with_damping(0.0)
          }
          let target = { ..target, rotation: quarter_turn3d(), }
          world.add_body(if bullet_first { bullet } else { target })
          world.add_body(if bullet_first { target } else { bullet })
          for _ in 0..<20 {
            world.step(1.0 / 60.0)
          }
          // Restitution is 0.5: they part at half the speed of the hit.
          let (after, pushed) = if fixed { (-0.5, 0.0) } else { (0.25, 0.75) }
          let bullet = world.get_body(0).unwrap().velocity.x / speed
          let target = world.get_body(1).unwrap().velocity.x / speed
          assert_true(
            (bullet - after).abs() < 0.01 && (target - pushed).abs() < 0.01,
            msg="\{collider}, speed \{speed}, bullet first \{bullet_first}: \{bullet} and \{target} of the speed",
          )
        }
      }
    }
  }
}

///|
test "a bullet hits the wall or the body in front of it, whichever comes first 3d" {
  for collider in bullet_targets3d() {
    for speed in [200.0, 450.0, 2000.0] {
      for wall in [3.0, 5.6] {
        let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
        world.add_body(bullet3d(0, 0.0, speed))
        world.add_body({
          ..RigidBody::new_dynamic(
            1,
            @math3d.Vec3::new(5.0, 0.0, 0.0),
            1000.0,
            collider,
          ),
          rotation: quarter_turn3d(),
        })
        world.add_body(thin_wall3d(2, wall))
        for _ in 0..<20 {
          world.step(1.0 / 60.0)
        }
        let bullet = world.bodies[0]
        let moved = world.bodies[1].position.x != 5.0
        assert_true(
          bullet.position.x < 0.0 &&
          bullet.velocity.x < 0.0 &&
          moved == (wall > 5.0),
          msg="\{collider}, speed \{speed}, wall \{wall}: bullet at \{bullet.position.x}, moved \{moved}",
        )
      }
    }
  }
}

///|
test "a bullet stops behind one that has been stopped 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body({ ..bullet3d(0, 3.0, 1000.0), restitution: 0.0, })
  world.add_body({ ..bullet3d(1, 2.0, 1000.0), restitution: 0.0, })
  world.add_body(
    RigidBody::new_static(
      2,
      @math3d.Vec3::new(5.0, 0.0, 0.0),
      SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
    ),
  )
  for _ in 0..<10 {
    world.step(1.0 / 60.0)
    let gap = world.bodies[0].position.x - world.bodies[1].position.x
    assert_true(gap > 0.5, msg="\{gap}")
  }
}

///|
test "a bullet that another one runs into does not get past a wall 3d" {
  let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
  world.add_body(bullet3d(0, 3.9, 60.0))
  world.add_body(bullet3d(1, 3.0, 1000.0))
  world.add_body(thin_wall3d(2, 5.0))
  for _ in 0..<10 {
    world.step(1.0 / 60.0)
    let x = world.bodies[0].position.x
    assert_true(x < 5.0 && world.bodies[1].position.x < x, msg="\{x}")
  }
}

///|
test "a bullet catches up with a body that moves away 3d" {
  for speed in [50.0, 100.0, 180.0] {
    for bullet_first in [true, false] {
      let world = PhysicsWorld::new(@math3d.Vec3::zero(), 10.0)
      let bullet = bullet3d(0, 0.0, 200.0)
      let target = { ..bullet3d(1, 2.0, speed), is_bullet: false, }
      world.add_body(if bullet_first { bullet } else { target })
      world.add_body(if bullet_first { target } else { bullet })
      for _ in 0..<20 {
        world.step(1.0 / 60.0)
      }
      let bullet = world.get_body(0).unwrap()
      let target = world.get_body(1).unwrap()
      let parting = (target.velocity.x - bullet.velocity.x) / (200.0 - speed)
      assert_true(
        (parting - 0.5).abs() < 0.01 && bullet.position.x < target.position.x,
        msg="speed \{speed}, bullet first \{bullet_first}: parting at \{parting}",
      )
    }
  }
}
