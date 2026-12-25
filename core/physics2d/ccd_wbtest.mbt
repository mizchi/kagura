///|
test "sweep_circle_circle hit" {
  let toi = sweep_circle_circle(
    @vector.Vec2::new(0.0, 0.0),
    @vector.Vec2::new(10.0, 0.0),
    0.5,
    @vector.Vec2::new(5.0, 0.0),
    @vector.Vec2::zero(),
    0.5,
  )
  match toi {
    Some(t) => {
      // Should hit around t = 0.4 (distance 5, closing speed 10, combined radius 1)
      assert_true(t > 0.3)
      assert_true(t < 0.5)
    }
    None => assert_true(false) // should not miss
  }
}

///|
test "sweep_circle_circle miss" {
  let toi = sweep_circle_circle(
    @vector.Vec2::new(0.0, 0.0),
    @vector.Vec2::new(10.0, 0.0),
    0.5,
    @vector.Vec2::new(0.0, 5.0), // far away on Y axis
    @vector.Vec2::zero(),
    0.5,
  )
  assert_true(toi is None)
}

///|
test "sweep_circle_circle already overlapping" {
  let toi = sweep_circle_circle(
    @vector.Vec2::new(0.0, 0.0),
    @vector.Vec2::new(1.0, 0.0),
    1.0,
    @vector.Vec2::new(0.5, 0.0),
    @vector.Vec2::zero(),
    1.0,
  )
  match toi {
    Some(t) => assert_true(t == 0.0) // already overlapping
    None => assert_true(false)
  }
}

///|
test "sweep_circle_aabb hit" {
  // Circle moving right toward a box
  let toi = sweep_circle_aabb(
    @vector.Vec2::new(-5.0, 0.0),
    @vector.Vec2::new(20.0, 0.0),
    0.5,
    @vector.Vec2::new(-1.0, -1.0), // AABB min
    @vector.Vec2::new(1.0, 1.0), // AABB max
  )
  match toi {
    Some(t) => {
      assert_true(t > 0.1)
      assert_true(t < 0.5)
    }
    None => assert_true(false)
  }
}

///|
test "bullet circle does not tunnel through thin wall" {
  let world = PhysicsWorld2D::new(@vector.Vec2::zero(), 10.0)
  // Thin static wall very close to bullet
  world.add_body(
    RigidBody2D::new_static(
      0,
      @vector.Vec2::new(2.0, 0.0),
      AABBShape2D(@vector.Vec2::new(0.05, 5.0), @vector.Vec2::zero()),
    ),
  )
  // Fast-moving bullet circle — will try to move ~16.7 units per frame
  world.add_body(
    {
      ..RigidBody2D::new_dynamic(
        1,
        @vector.Vec2::new(0.0, 0.0),
        1.0,
        CircleShape(@vector.Vec2::zero(), 0.3),
      ),
      velocity: @vector.Vec2::new(1000.0, 0.0),
    }
    .with_damping(0.0)
    .with_bullet(),
  )
  world.step(1.0 / 60.0)
  let bullet = world.get_body(1).unwrap()
  // Bullet should NOT have passed through the wall (x < 2.0)
  assert_true(bullet.position.x < 2.0)
}

///|
test "non-bullet circle tunnels through thin wall" {
  let world = PhysicsWorld2D::new(@vector.Vec2::zero(), 10.0)
  // Same thin wall
  world.add_body(
    RigidBody2D::new_static(
      0,
      @vector.Vec2::new(2.0, 0.0),
      AABBShape2D(@vector.Vec2::new(0.05, 5.0), @vector.Vec2::zero()),
    ),
  )
  // Same fast-moving circle but NOT a bullet (no CCD)
  world.add_body(
    {
      ..RigidBody2D::new_dynamic(
        1,
        @vector.Vec2::new(0.0, 0.0),
        1.0,
        CircleShape(@vector.Vec2::zero(), 0.3),
      ),
      velocity: @vector.Vec2::new(1000.0, 0.0),
    }.with_damping(0.0),
  )
  world.step(1.0 / 60.0)
  let ball = world.get_body(1).unwrap()
  // Without CCD, the ball should have passed through the wall
  // At v=1000, dt=1/60, each substep moves ~4.17 units, wall at x=2
  // The ball jumps over the thin wall in 1 substep
  assert_true(ball.position.x > 2.0)
}

///|
fn bullet2d(
  id : Int32,
  position : @vector.Vec2,
  velocity : @vector.Vec2,
) -> RigidBody2D {
  {
    ..RigidBody2D::new_dynamic(
      id,
      position,
      1.0,
      CircleShape(@vector.Vec2::zero(), 0.3),
    ),
    velocity,
    friction: 0.0,
  }
  .with_damping(0.0)
  .with_bullet()
}

///|
test "a bullet hits what is in its way 2d" {
  let zero = @vector.Vec2::zero()
  // Their near side is 0.5 from the center, once the box has made a quarter turn.
  let at = @vector.Vec2::new(5.0, 0.0)
  for
    collider in [
      CircleShape(zero, 0.5),
      AABBShape2D(@vector.Vec2::new(0.5, 2.0), zero),
      OBBShape2D(@vector.Vec2::new(2.0, 0.5), zero),
    ] {
    for speed in [40.0, 200.0, 1000.0] {
      for bullet_first in [true, false] {
        for fixed in [true, false] {
          let world = PhysicsWorld2D::new(zero, 10.0)
          let bullet = bullet2d(0, zero, @vector.Vec2::new(speed, 0.0))
          let target = if fixed {
            RigidBody2D::new_static(1, at, collider)
          } else {
            RigidBody2D::new_dynamic(1, at, 1.0, collider).with_damping(0.0)
          }
          let target = { ..target, angle: pi / 2.0, }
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
test "a bullet catches up with a body that moves away 2d" {
  let zero = @vector.Vec2::zero()
  for speed in [50.0, 100.0, 180.0] {
    for bullet_first in [true, false] {
      let world = PhysicsWorld2D::new(zero, 10.0)
      let bullet = bullet2d(0, zero, @vector.Vec2::new(200.0, 0.0))
      let target = {
        ..bullet2d(
          1,
          @vector.Vec2::new(2.0, 0.0),
          @vector.Vec2::new(speed, 0.0),
        ),
        is_bullet: false,
      }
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

///|
test "a bullet slides over the tiles of a floor 2d" {
  for speed in [40.0, 150.0] {
    for drop in [0.0, 2.0] {
      let world = PhysicsWorld2D::new(@vector.Vec2::new(0.0, -9.8), 10.0)
      for tile in 0..<90 {
        world.add_body({
          ..RigidBody2D::new_static(
            tile + 1,
            @vector.Vec2::new(tile.to_double() * 4.0, -0.5),
            AABBShape2D(@vector.Vec2::new(2.0, 0.5), @vector.Vec2::zero()),
          ),
          friction: 0.0,
        })
      }
      world.add_body({
        ..bullet2d(
          0,
          @vector.Vec2::new(0.0, 0.3 + drop),
          @vector.Vec2::new(speed, 0.0),
        ),
        restitution: 0.0,
      })
      for _ in 0..<120 {
        world.step(1.0 / 60.0)
      }
      let share = world.get_body(0).unwrap().position.x / (speed * 2.0)
      assert_true(
        share > 0.98 && share < 1.01,
        msg="speed \{speed}, drop \{drop}: \{share} of the way",
      )
    }
  }
}

///|
test "a bullet passes a corner that it does not touch 2d" {
  let world = PhysicsWorld2D::new(@vector.Vec2::zero(), 10.0)
  let velocity = @vector.Vec2::new(100.0, -100.0)
  // 0.35 from the corner of the box at its closest, with a radius of 0.3.
  let side = 0.5 + 0.35 / 2.0.sqrt()
  world.add_body(
    bullet2d(0, @vector.Vec2::new(side - 3.0, side + 3.0), velocity),
  )
  world.add_body(
    RigidBody2D::new_static(
      1,
      @vector.Vec2::zero(),
      AABBShape2D(@vector.Vec2::new(0.5, 0.5), @vector.Vec2::zero()),
    ),
  )
  for _ in 0..<6 {
    world.step(1.0 / 60.0)
  }
  let bullet = world.get_body(0).unwrap()
  assert_true((bullet.position.x - (side + 7.0)).abs() < 1.0e-9)
  assert_true(bullet.velocity.x == 100.0 && bullet.velocity.y == -100.0)
}

///|
test "a bullet stops behind one that has been stopped 2d" {
  let world = PhysicsWorld2D::new(@vector.Vec2::zero(), 10.0)
  let velocity = @vector.Vec2::new(1000.0, 0.0)
  world.add_body({
    ..bullet2d(0, @vector.Vec2::new(3.0, 0.0), velocity),
    restitution: 0.0,
  })
  world.add_body({
    ..bullet2d(1, @vector.Vec2::new(2.0, 0.0), velocity),
    restitution: 0.0,
  })
  world.add_body(
    RigidBody2D::new_static(
      2,
      @vector.Vec2::new(5.0, 0.0),
      CircleShape(@vector.Vec2::zero(), 0.5),
    ),
  )
  for _ in 0..<10 {
    world.step(1.0 / 60.0)
    let gap = world.bodies[0].position.x - world.bodies[1].position.x
    assert_true(gap > 0.5, msg="\{gap}")
  }
}

///|
test "a bullet that another one runs into does not get past a wall 2d" {
  let world = PhysicsWorld2D::new(@vector.Vec2::zero(), 10.0)
  world.add_body(
    bullet2d(0, @vector.Vec2::new(3.9, 0.0), @vector.Vec2::new(60.0, 0.0)),
  )
  world.add_body(
    bullet2d(1, @vector.Vec2::new(3.0, 0.0), @vector.Vec2::new(1000.0, 0.0)),
  )
  world.add_body(
    RigidBody2D::new_static(
      2,
      @vector.Vec2::new(5.0, 0.0),
      AABBShape2D(@vector.Vec2::new(0.05, 5.0), @vector.Vec2::zero()),
    ),
  )
  for _ in 0..<10 {
    world.step(1.0 / 60.0)
    let x = world.bodies[0].position.x
    assert_true(x < 5.0 && world.bodies[1].position.x < x, msg="\{x}")
  }
}

///|
test "a bullet wakes what it hits 2d" {
  let world = PhysicsWorld2D::new(@vector.Vec2::zero(), 10.0)
  world.add_body(
    RigidBody2D::new_dynamic(
      1,
      @vector.Vec2::new(5.0, 0.0),
      1.0,
      CircleShape(@vector.Vec2::zero(), 0.5),
    ),
  )
  for _ in 0..<60 {
    world.step(1.0 / 60.0)
  }
  assert_true(world.bodies[0].is_sleeping)
  world.add_body(
    bullet2d(0, @vector.Vec2::zero(), @vector.Vec2::new(200.0, 0.0)),
  )
  for _ in 0..<10 {
    world.step(1.0 / 60.0)
  }
  assert_true(!world.bodies[0].is_sleeping)
  assert_true(world.bodies[0].velocity.x > 100.0)
}
