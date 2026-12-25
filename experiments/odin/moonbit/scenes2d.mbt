// The scenes of `../scenes/scenes2d.odin`, built the same way. Change both together.

///|
enum Kind2D {
  Pile
  Scatter
  Resting
  Rope
  Hinge
  Boxes
  Tumble
  Bullets
  Shots
  Relax
  Overlap
  Lean
  Rigid
}

///|
fn vec2(x : Double, y : Double) -> @vector.Vec2 {
  @vector.Vec2::new(x, y)
}

///|
/// The world to step, which is another value once its gravity turns.
fn drive_2d(
  world : @physics2d.PhysicsWorld2D,
  kind : Kind2D,
  frame : Int32,
) -> @physics2d.PhysicsWorld2D {
  match kind {
    Boxes | Relax =>
      world.apply_force(0, vec2(if frame % 40 < 20 { 6.0 } else { -6.0 }, 0.0))
    Tumble =>
      if frame % 50 == 0 {
        world.apply_impulse(frame / 50, vec2(1.5, 4.0))
      }
    Lean => if frame == 60 { return { ..world, gravity: vec2(3.0, -9.8), } }
    Rigid =>
      if frame % 40 == 20 {
        world.apply_force(0, vec2(200.0, 0.0))
        world.step(0.0)
      }
    _ => ()
  }
  world
}

///|
fn build_2d(kind : Kind2D, count : Int32) -> @physics2d.PhysicsWorld2D {
  let base = @physics2d.SolverConfig2D::default()
  let solver_config = match kind {
    Relax => { ..base, relax_iterations: 1, }
    Rigid => { ..base, contact_hertz: 0.0, }
    _ => base
  }
  let world = @physics2d.PhysicsWorld2D::new(
    vec2(0.0, -9.8),
    1.0,
    solver_config~,
  )
  match kind {
    Pile => build_pile(world, count)
    Scatter => build_scatter(world, count)
    Resting | Lean => build_resting(world, count)
    Rope => {
      build_chain(world, count)
      for i in 0..<(count - 1) {
        world.add_distance_joint({
          body_a_id: i,
          body_b_id: i + 1,
          local_anchor_a: vec2(0.0, 0.0),
          local_anchor_b: vec2(0.0, 0.0),
          rest_length: chain_link,
          hertz: 60.0,
          damping_ratio: 1.0,
        })
      }
    }
    Hinge => {
      build_chain(world, count)
      for i in 0..<(count - 1) {
        world.add_revolute_joint({
          body_a_id: i,
          body_b_id: i + 1,
          local_anchor_a: vec2(chain_link * 0.5, 0.0),
          local_anchor_b: vec2(-chain_link * 0.5, 0.0),
          hertz: 60.0,
          damping_ratio: 1.0,
        })
      }
    }
    Boxes => build_boxes(world, count)
    Tumble => build_tumble(world, count)
    Bullets => build_bullets(world, count)
    Shots => build_shots(world, count)
    Overlap => build_overlap(world, count)
    Relax => {
      build_tumble(world, count)
      add_joint_of_each_kind(world, 20.0, 30.0)
    }
    Rigid => {
      build_tumble(world, count)
      world.add_distance_joint({
        body_a_id: 0,
        body_b_id: -1,
        local_anchor_a: vec2(0.0, 0.0),
        local_anchor_b: vec2(0.0, 0.0),
        rest_length: 5.0,
        hertz: 30.0,
        damping_ratio: 1.0,
      })
      add_joint_of_each_kind(world, 0.0, 0.0)
    }
  }
  world
}

///|
fn add_joint_of_each_kind(
  world : @physics2d.PhysicsWorld2D,
  distance_hertz : Double,
  revolute_hertz : Double,
) -> Unit {
  world.add_distance_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: vec2(0.2, 0.1),
    local_anchor_b: vec2(0.0, 0.0),
    rest_length: 1.5,
    hertz: distance_hertz,
    damping_ratio: 0.7,
  })
  world.add_revolute_joint({
    body_a_id: 2,
    body_b_id: 3,
    local_anchor_a: vec2(0.6, 0.0),
    local_anchor_b: vec2(-0.6, 0.0),
    hertz: revolute_hertz,
    damping_ratio: 1.0,
  })
}

///|
fn circle(id : Int32, position : @vector.Vec2) -> @physics2d.RigidBody2D {
  @physics2d.RigidBody2D::new_dynamic(
    id,
    position,
    1.0,
    CircleShape(vec2(0.0, 0.0), radius),
  )
}

///|
fn add_static_box(
  world : @physics2d.PhysicsWorld2D,
  id : Int32,
  center : @vector.Vec2,
  half_extents : @vector.Vec2,
) -> Unit {
  world.add_body(
    @physics2d.RigidBody2D::new_static(
      id,
      center,
      AABBShape2D(half_extents, vec2(0.0, 0.0)),
    ),
  )
}

///|
fn add_container(world : @physics2d.PhysicsWorld2D, span : Double) -> Unit {
  add_static_box(world, static_id, vec2(0.0, -0.5), vec2(span * 0.5 + 2.0, 0.5))
  add_static_box(
    world,
    static_id + 1,
    vec2(-span * 0.5 - 0.5, span * 0.5),
    vec2(0.5, span * 0.5),
  )
  add_static_box(
    world,
    static_id + 2,
    vec2(span * 0.5 + 0.5, span * 0.5),
    vec2(0.5, span * 0.5),
  )
}

///|
fn build_pile(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  let columns = grid_columns(count)
  add_container(world, columns.to_double() * pile_spacing)
  let jitter : Jitter = { state: 0x5EED_2D01, }
  for i in 0..<count {
    let x = ((i % columns).to_double() - (columns.to_double() - 1.0) * 0.5) *
      pile_spacing +
      jitter.next_signed() * pile_jitter
    let y = radius +
      (i / columns).to_double() * pile_spacing +
      jitter.next_signed() * pile_jitter
    world.add_body(circle(i, vec2(x, y)).with_friction(0.4))
  }
}

///|
fn build_scatter(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  let columns = grid_columns(count)
  let jitter : Jitter = { state: 0x5EED_2D02, }
  for i in 0..<count {
    let x = (i % columns).to_double() * scatter_spacing +
      jitter.next_signed() * pile_jitter
    let y = (i / columns).to_double() * scatter_spacing +
      jitter.next_signed() * pile_jitter
    world.add_body(circle(i, vec2(x, y)))
  }
}

///|
fn build_resting(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  add_static_box(
    world,
    static_id,
    vec2(0.0, -0.5),
    vec2(count.to_double() * resting_spacing * 0.5 + 2.0, 0.5),
  )
  for i in 0..<count {
    let x = (i.to_double() - (count.to_double() - 1.0) * 0.5) * resting_spacing
    world.add_body(circle(i, vec2(x, radius)).with_friction(0.4))
  }
}

///|
fn build_chain(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  world.add_body(
    @physics2d.RigidBody2D::new_static(
      0,
      vec2(0.0, 0.0),
      CircleShape(vec2(0.0, 0.0), radius),
    ),
  )
  for i in 1..<count {
    world.add_body(circle(i, vec2(i.to_double() * chain_link, 0.0)))
  }
}

///|
fn build_boxes(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  add_container(world, 10.0)
  world.add_body({
    ..@physics2d.RigidBody2D::new_kinematic(
      static_id + 3,
      vec2(-2.0, 0.6),
      AABBShape2D(vec2(2.0, 0.2), vec2(0.0, 0.0)),
    ),
    velocity: vec2(1.5, 0.0),
    friction: 0.9,
  })
  let jitter : Jitter = { state: 0x5EED_2D03, }
  for i in 0..<count {
    let position = vec2(
      (i % 6).to_double() * 1.3 - 3.2 + jitter.next_signed() * 0.2,
      2.0 + (i / 6).to_double() * 1.2,
    )
    let body = if i % 3 == 2 {
      @physics2d.RigidBody2D::new_dynamic(
        i,
        position,
        0.8,
        CircleShape(vec2(0.05, 0.0), 0.4),
      )
    } else {
      @physics2d.RigidBody2D::new_dynamic(
        i,
        position,
        1.0 + 0.25 * (i % 5).to_double(),
        AABBShape2D(
          vec2(0.35 + 0.05 * (i % 4).to_double(), 0.45),
          vec2(0.0, 0.0),
        ),
      )
    }
    world.add_body({
      ..body,
      restitution: 0.2,
      angular_velocity: jitter.next_signed() * 3.0,
    })
  }
}

///|
fn build_tumble(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  add_container(world, 12.0)
  world.add_body({
    ..@physics2d.RigidBody2D::new_static(
      static_id + 3,
      vec2(-3.0, 1.5),
      OBBShape2D(vec2(2.5, 0.2), vec2(0.0, 0.0)),
    ),
    angle: -0.4,
  })
  let jitter : Jitter = { state: 0x5EED_2D04, }
  for i in 0..<count {
    let position = vec2(
      (i % 7).to_double() * 1.4 - 4.2 + jitter.next_signed() * 0.2,
      4.0 + (i / 7).to_double() * 1.3,
    )
    let collider : @physics2d.ColliderShape2D = match i % 4 {
      0 | 1 =>
        OBBShape2D(vec2(0.55, 0.3), vec2(0.05 * (i % 3).to_double(), 0.0))
      2 => CircleShape(vec2(0.0, 0.0), 0.45)
      _ => AABBShape2D(vec2(0.4, 0.4), vec2(0.0, 0.0))
    }
    // Drawn in this order on the Odin side.
    let angle = jitter.next_signed() * 3.0
    let angular_velocity = jitter.next_signed() * 2.0
    world.add_body({
      ..@physics2d.RigidBody2D::new_dynamic(i, position, 1.0, collider),
      angle,
      angular_velocity,
      friction: 0.5,
    })
  }
}

///|
fn build_bullets(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  add_static_box(world, static_id, vec2(10.0, 0.0), vec2(0.05, 40.0))
  let jitter : Jitter = { state: 0x5EED_2D05, }
  for i in 0..<count {
    let y = (i / 2).to_double() * 1.5
    if i % 2 == 0 {
      let jx = jitter.next_signed()
      let jy = jitter.next_signed()
      world.add_body(
        @physics2d.RigidBody2D::new_dynamic(
          i,
          vec2(0.0, y),
          0.2,
          CircleShape(vec2(0.0, 0.0), 0.1),
        )
        .with_bullet()
        .apply_impulse(vec2(40.0 + jx * 10.0, jy)),
      )
    } else {
      world.add_body({
        ..@physics2d.RigidBody2D::new_dynamic(
          i,
          vec2(6.0, y + (if i % 4 == 1 { 0.0 } else { 0.7 })),
          2.0,
          CircleShape(vec2(0.0, 0.0), 0.3),
        ),
        velocity: vec2(-3.0, 0.0),
      })
    }
  }
}

///|
fn build_shots(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  let zero = vec2(0.0, 0.0)
  for i in 0..<6 {
    let half = vec2(2.0, 0.05)
    world.add_body({
      ..@physics2d.RigidBody2D::new_static(
        static_id + i,
        vec2(i.to_double() * 4.0 - 10.0, -0.05),
        if i % 2 == 0 {
          OBBShape2D(half, zero)
        } else {
          AABBShape2D(half, zero)
        },
      ),
      friction: 0.0,
    })
  }
  add_static_box(world, static_id + 6, vec2(0.0, 10.05), vec2(12.0, 0.05))
  for i in 0..<2 {
    world.add_body({
      ..@physics2d.RigidBody2D::new_static(
        static_id + 7 + i,
        vec2(i.to_double() * 24.1 - 12.05, 5.0),
        OBBShape2D(vec2(5.1, 0.05), zero),
      ),
      angle: @math.PI * 0.5,
      restitution: 0.8,
    })
  }
  let jitter : Jitter = { state: 0x5EED_2D07, }
  for i in 0..<count {
    let at = vec2(
      (i % 15).to_double() * 1.5 - 10.5,
      0.295 + (i / 15).to_double() * 1.6,
    )
    let shape : @physics2d.ColliderShape2D = match i % 5 {
      0 | 2 => CircleShape(vec2(0.02, 0.0), 0.3)
      1 => AABBShape2D(vec2(0.3, 0.3), zero)
      3 => OBBShape2D(vec2(0.4, 0.2), vec2(0.05, 0.0))
      _ => CircleShape(zero, 0.06)
    }
    let body = {
      ..@physics2d.RigidBody2D::new_dynamic(
        i,
        at,
        1.0 + (i % 3).to_double(),
        shape,
      ),
      restitution: 0.25 * (i % 4).to_double(),
    }
    if i % 5 == 0 || i % 5 == 4 {
      let vx = jitter.next_signed() * 400.0
      let vy = jitter.next_signed() * 40.0
      world.add_body({
        ..body,
        is_bullet: true,
        velocity: vec2(vx, vy),
        friction: 0.0,
      })
    } else {
      let angular_velocity = jitter.next_signed() * 5.0
      let vx = jitter.next_signed() * 10.0
      world.add_body({ ..body, angular_velocity, velocity: vec2(vx, 0.0), })
    }
  }
  world.add_body({
    ..@physics2d.RigidBody2D::new_kinematic(
      static_id + 9,
      vec2(0.7, 8.0),
      CircleShape(zero, 0.6),
    ),
    velocity: vec2(-60.0, 0.0),
  })
}

///|
fn build_overlap(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  let jitter : Jitter = { state: 0x5EED_2D06, }
  for pair in 0..<(count / 2) {
    let id = pair * 2
    let at = vec2((pair % 6).to_double() * 6.0, (pair / 6).to_double() * 5.0)
    let jx = jitter.next_signed()
    let jy = jitter.next_signed()
    let near = at.add(vec2(jx * 0.5, jy * 0.4))
    let angle = jitter.next_signed() * 3.0
    let none = vec2(0.0, 0.0)
    let make = @physics2d.RigidBody2D::new_dynamic
    match pair % 4 {
      0 => {
        world.add_body(make(id, at, 1.0, AABBShape2D(vec2(0.8, 0.6), none)))
        world.add_body(make(id + 1, near, 1.0, CircleShape(none, 0.3)))
      }
      1 => {
        let box = make(id, at, 1.0, OBBShape2D(vec2(0.8, 0.6), none))
        world.add_body({ ..box, angle, })
        world.add_body(make(id + 1, near, 1.0, CircleShape(none, 0.3)))
      }
      2 => {
        let a = make(id, at, 1.0, OBBShape2D(vec2(1.2, 0.1), none))
        world.add_body({ ..a, angle, })
        let b = make(id + 1, near, 1.0, OBBShape2D(vec2(0.1, 1.2), none))
        world.add_body({ ..b, angle, })
      }
      _ => {
        let wall = make(id, at, 1.0, AABBShape2D(vec2(0.1, 1.0), none))
        world.add_body({ ..wall, velocity: vec2(-20.0, 0.0), })
        let bullet = make(
          id + 1,
          near.sub(vec2(2.2, 0.0)),
          0.2,
          CircleShape(none, 0.1),
        )
        world.add_body({ ..bullet, velocity: vec2(40.0, 0.0), is_bullet: true, })
      }
    }
  }
}
