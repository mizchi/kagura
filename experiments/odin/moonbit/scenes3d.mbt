// The scenes of `../scenes/scenes3d.odin`, built the same way. Change both together.

///|
enum Kind3D {
  Pile
  Scatter
  Resting
  Rope
  BallChain
  Boxes
  Tumble
  Bullets
  Walls
  Slide
  Relax
  Overlap
  Lean
  Rigid
  Hit
  Stacks
}

///|
fn vec3(x : Double, y : Double, z : Double) -> @math3d.Vec3 {
  @math3d.Vec3::new(x, y, z)
}

///|
let zero3 : @math3d.Vec3 = vec3(0.0, 0.0, 0.0)

///|
/// The world to step, which is another value once its gravity turns.
fn drive_3d(
  world : @physics3d.PhysicsWorld,
  kind : Kind3D,
  frame : Int32,
) -> @physics3d.PhysicsWorld {
  match kind {
    Boxes | Relax =>
      world.apply_force(
        0,
        vec3(if frame % 40 < 20 { 6.0 } else { -6.0 }, 0.0, 2.0),
      )
    Tumble => {
      if frame % 50 == 0 {
        world.apply_impulse(frame / 50, vec3(1.5, 4.0, -1.0))
      }
      if frame % 30 < 10 {
        world.bodies[6] = { ..world.bodies[6], torque: vec3(0.5, 1.0, -0.3), }
      }
    }
    Lean =>
      if frame == 60 {
        return { ..world, gravity: vec3(2.0, -9.8, 1.0), }
      }
    Rigid =>
      if frame % 40 == 20 {
        world.apply_force(0, vec3(200.0, 0.0, 0.0))
        world.step(0.0)
      }
    _ => ()
  }
  world
}

///|
fn build_3d(kind : Kind3D, count : Int32) -> @physics3d.PhysicsWorld {
  let base = @physics3d.SolverConfig3D::default()
  let solver_config = match kind {
    Relax => { ..base, velocity_iterations: 2, relax_iterations: 1, }
    Rigid => { ..base, contact_hertz: 0.0, }
    _ => base
  }
  let world = @physics3d.PhysicsWorld::new(
    vec3(0.0, -9.8, 0.0),
    1.0,
    solver_config~,
  )
  match kind {
    Pile => build_pile_3d(world, count)
    Scatter => build_scatter_3d(world, count)
    Resting | Lean => build_resting_3d(world, count)
    Rope => {
      build_chain_3d(world, count)
      for i in 0..<(count - 1) {
        world.add_distance_joint({
          body_a_id: i,
          body_b_id: i + 1,
          local_anchor_a: zero3,
          local_anchor_b: zero3,
          rest_length: chain_link,
          hertz: 60.0,
          damping_ratio: 1.0,
        })
      }
    }
    BallChain => {
      build_chain_3d(world, count)
      for i in 0..<(count - 1) {
        world.add_ball_joint({
          body_a_id: i,
          body_b_id: i + 1,
          local_anchor_a: vec3(chain_link * 0.5, 0.0, 0.0),
          local_anchor_b: vec3(-chain_link * 0.5, 0.0, 0.0),
          hertz: 60.0,
          damping_ratio: 1.0,
        })
      }
    }
    Boxes => build_boxes_3d(world, count)
    Tumble => build_tumble_3d(world, count)
    Bullets => build_bullets_3d(world, count)
    Walls => build_walls_3d(world, count)
    Slide => build_slide_3d(world, count)
    Overlap => build_overlap_3d(world, count)
    Relax => {
      build_tumble_3d(world, count)
      add_joint_of_each_kind_3d(world, 20.0, 30.0)
    }
    Rigid => {
      build_tumble_3d(world, count)
      world.add_distance_joint({
        body_a_id: 0,
        body_b_id: -1,
        local_anchor_a: zero3,
        local_anchor_b: zero3,
        rest_length: 5.0,
        hertz: 30.0,
        damping_ratio: 1.0,
      })
      world.add_ball_joint({
        body_a_id: -1,
        body_b_id: 0,
        local_anchor_a: zero3,
        local_anchor_b: zero3,
        hertz: 30.0,
        damping_ratio: 1.0,
      })
      add_joint_of_each_kind_3d(world, 0.0, 0.0)
    }
    Hit => {
      add_falling_ball_3d(world, count, 0.3)
      build_resting_3d(world, count)
      for i in 2..<world.bodies.length() {
        world.bodies[i] = {
          ..world.bodies[i],
          angular_velocity: vec3(0.0, 0.4, 0.0),
        }
      }
      add_falling_ball_3d(world, count + 1, 3.0)
    }
    Stacks => build_stacks_3d(world, count)
  }
  world
}

///|
fn add_falling_ball_3d(
  world : @physics3d.PhysicsWorld,
  id : Int32,
  x : Double,
) -> Unit {
  world.add_body(
    @physics3d.RigidBody::new_dynamic(
      id,
      vec3(x, 6.0, 0.2),
      5.0,
      SphereShape(offset=zero3, radius=0.6),
    ).with_velocity(vec3(0.0, 2.0, 0.0)),
  )
}

///|
fn add_joint_of_each_kind_3d(
  world : @physics3d.PhysicsWorld,
  distance_hertz : Double,
  ball_hertz : Double,
) -> Unit {
  world.add_distance_joint({
    body_a_id: 0,
    body_b_id: 1,
    local_anchor_a: vec3(0.2, 0.1, -0.1),
    local_anchor_b: vec3(0.0, 0.2, 0.1),
    rest_length: 1.5,
    hertz: distance_hertz,
    damping_ratio: 0.7,
  })
  world.add_ball_joint({
    body_a_id: 5,
    body_b_id: 6,
    local_anchor_a: vec3(0.7, 0.0, 0.1),
    local_anchor_b: vec3(-0.7, 0.1, 0.0),
    hertz: ball_hertz,
    damping_ratio: 1.0,
  })
}

///|
fn Jitter::next_vec3(self : Jitter) -> @math3d.Vec3 {
  let x = self.next_signed()
  let y = self.next_signed()
  let z = self.next_signed()
  vec3(x, y, z)
}

///|
fn cube_side(count : Int32) -> Int32 {
  let mut side = 1
  while side * side * side < count {
    side += 1
  }
  side
}

///|
fn ball(id : Int32, position : @math3d.Vec3) -> @physics3d.RigidBody {
  @physics3d.RigidBody::new_dynamic(
    id,
    position,
    1.0,
    SphereShape(offset=zero3, radius~),
  )
}

///|
fn add_static_box_3d(
  world : @physics3d.PhysicsWorld,
  id : Int32,
  center : @math3d.Vec3,
  half_extents : @math3d.Vec3,
) -> Unit {
  world.add_body(
    @physics3d.RigidBody::new_static(
      id,
      center,
      AABBShape(half_extents~, offset=zero3),
    ),
  )
}

///|
fn add_container_3d(world : @physics3d.PhysicsWorld, span : Double) -> Unit {
  let margin = span * 0.5 + 2.0
  let height = span * 0.5 + 1.0
  let offset = span * 0.5 + 0.5
  let along_z = vec3(0.5, height, offset)
  let along_x = vec3(offset, height, 0.5)
  let add = (index, center, half_extents) => {
    add_static_box_3d(world, static_id + index, center, half_extents)
  }
  add(0, vec3(0.0, -0.5, 0.0), vec3(margin, 0.5, margin))
  add(1, vec3(-offset, height, 0.0), along_z)
  add(2, vec3(offset, height, 0.0), along_z)
  add(3, vec3(0.0, height, -offset), along_x)
  add(4, vec3(0.0, height, offset), along_x)
}

///|
fn build_pile_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  let side = cube_side(count)
  add_container_3d(world, side.to_double() * pile_spacing)
  let jitter : Jitter = { state: 0x5EED_3D01, }
  let middle = (side.to_double() - 1.0) * 0.5
  for i in 0..<count {
    let offset = jitter.next_vec3().scale(pile_jitter)
    let position = vec3(
      ((i % side).to_double() - middle) * pile_spacing + offset.x,
      radius + (i / (side * side)).to_double() * pile_spacing + offset.y,
      ((i / side % side).to_double() - middle) * pile_spacing + offset.z,
    )
    world.add_body(ball(i, position).with_friction(0.4))
  }
}

///|
fn build_scatter_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  let side = cube_side(count)
  let jitter : Jitter = { state: 0x5EED_3D02, }
  for i in 0..<count {
    let x = (i % side).to_double() * scatter_spacing +
      jitter.next_signed() * pile_jitter
    let z = (i / side % side).to_double() * scatter_spacing +
      jitter.next_signed() * pile_jitter
    let y = (i / (side * side)).to_double() * scatter_spacing
    world.add_body(ball(i, vec3(x, y, z)))
  }
}

///|
fn build_resting_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  let side = grid_columns(count)
  let margin = side.to_double() * resting_spacing * 0.5 + 2.0
  add_static_box_3d(
    world,
    static_id,
    vec3(0.0, -0.5, 0.0),
    vec3(margin, 0.5, margin),
  )
  let middle = (side.to_double() - 1.0) * 0.5
  for i in 0..<count {
    let x = ((i % side).to_double() - middle) * resting_spacing
    let z = ((i / side).to_double() - middle) * resting_spacing
    world.add_body(ball(i, vec3(x, radius, z)).with_friction(0.4))
  }
}

///|
fn build_chain_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  world.add_body(
    @physics3d.RigidBody::new_static(
      0,
      zero3,
      SphereShape(offset=zero3, radius~),
    ),
  )
  for i in 1..<count {
    world.add_body(ball(i, vec3(i.to_double() * chain_link, 0.0, 0.0)))
  }
}

///|
fn build_boxes_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  add_container_3d(world, 6.0)
  world.add_body({
    ..@physics3d.RigidBody::new_kinematic(
      static_id + 5,
      vec3(-1.0, 0.6, 0.0),
      AABBShape(half_extents=vec3(2.0, 0.2, 1.0), offset=zero3),
    ),
    velocity: vec3(1.5, 0.0, 0.4),
    friction: 0.9,
  })
  let jitter : Jitter = { state: 0x5EED_3D03, }
  for i in 0..<count {
    let position = vec3(
      (i % 4).to_double() * 1.4 - 2.1,
      2.0 + (i / 16).to_double() * 1.2,
      (i / 4 % 4).to_double() * 1.4 - 2.1,
    ).add(jitter.next_vec3().scale(0.15))
    let body = if i % 3 == 2 {
      @physics3d.RigidBody::new_dynamic(
        i,
        position,
        0.8,
        SphereShape(offset=vec3(0.05, 0.0, -0.03), radius=0.4),
      )
    } else {
      @physics3d.RigidBody::new_dynamic(
        i,
        position,
        1.0 + 0.25 * (i % 5).to_double(),
        AABBShape(
          half_extents=vec3(
            0.35 + 0.05 * (i % 4).to_double(),
            0.45,
            0.5 - 0.04 * (i % 5).to_double(),
          ),
          offset=vec3(0.0, 0.02 * (i % 2).to_double(), 0.0),
        ),
      )
    }
    world.add_body({
      ..body,
      restitution: 0.2,
      angular_velocity: jitter.next_vec3().scale(3.0),
    })
  }
}

///|
/// Draws the axis and then the angle, as the Odin side does.
fn Jitter::next_rotation(self : Jitter) -> @math3d.Quaternion {
  let axis = self.next_vec3()
  @math3d.Quaternion::from_axis_angle(axis, self.next_signed() * 3.0)
}

///|
fn build_tumble_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  add_container_3d(world, 7.0)
  world.add_body({
    ..@physics3d.RigidBody::new_static(
      static_id + 5,
      vec3(-1.5, 1.2, 0.0),
      BoxShape(half_extents=vec3(2.0, 0.15, 3.0), offset=zero3),
    ),
    rotation: @math3d.Quaternion::from_axis_angle(vec3(0.2, 0.1, 1.0), -0.4),
  })
  let jitter : Jitter = { state: 0x5EED_3D04, }
  for i in 0..<count {
    let position = vec3(
      (i % 4).to_double() * 1.6 - 2.4,
      3.0 + (i / 16).to_double() * 1.5,
      (i / 4 % 4).to_double() * 1.6 - 2.4,
    ).add(jitter.next_vec3().scale(0.2))
    let collider : @physics3d.ColliderShape = match i % 5 {
      0 | 1 =>
        BoxShape(
          half_extents=vec3(0.6, 0.25, 0.4),
          offset=vec3(0.05 * (i % 3).to_double(), 0.0, 0.02),
        )
      2 =>
        SphereShape(
          offset=vec3(0.0, 0.05, 0.0),
          radius=0.31 + 0.03 * (i % 4).to_double(),
        )
      3 =>
        AABBShape(
          half_extents=vec3(0.35, 0.4, 0.3),
          offset=vec3(0.05, 0.0, 0.0),
        )
      _ => BoxShape(half_extents=vec3(0.3, 0.3, 0.3), offset=zero3)
    }
    let rotation = jitter.next_rotation()
    let angular_velocity = jitter
      .next_vec3()
      .scale(if i % 8 == 0 { 40.0 } else { 2.0 })
    world.add_body({
      ..@physics3d.RigidBody::new_dynamic(i, position, 1.0, collider),
      rotation,
      angular_velocity,
      friction: 0.5,
    })
  }
}

///|
fn build_bullets_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  add_static_box_3d(
    world,
    static_id,
    vec3(4.0, 0.0, 0.0),
    vec3(0.05, 60.0, 5.0),
  )
  let jitter : Jitter = { state: 0x5EED_3D05, }
  for i in 0..<count {
    let row = i / 3
    let y = row.to_double() * 1.5
    if i % 3 == 0 {
      let shape : @physics3d.ColliderShape = if row % 5 == 4 {
        AABBShape(half_extents=vec3(0.1, 0.1, 0.1), offset=zero3)
      } else {
        SphereShape(offset=vec3(0.02, 0.0, 0.03), radius=0.1)
      }
      let impulse = jitter
        .next_vec3()
        .mul(vec3(10.0, 0.5, 0.5))
        .scale(0.2)
        .add(vec3(8.0, 0.0, 0.0))
      world.add_body(
        @physics3d.RigidBody::new_dynamic(i, vec3(-6.0, y, 0.0), 0.2, shape)
        .with_bullet()
        .apply_impulse(impulse),
      )
    } else {
      let far = i % 3 == 1
      let x = if far { 0.5 } else { 0.4 }
      let y = y + (if row % 4 == 3 { 0.7 } else { 0.0 })
      let (z, shape) : (Double, @physics3d.ColliderShape) = if row % 2 == 0 {
        let z = if far { 0.3 } else { -0.31 }
        (z, SphereShape(offset=vec3(0.0, 0.05, 0.0), radius=0.3))
      } else {
        (
          0.0,
          AABBShape(
            half_extents=vec3(0.03, 0.4, 0.4),
            offset=vec3(0.0, 0.1, 0.0),
          ),
        )
      }
      world.add_body(
        @physics3d.RigidBody::new_dynamic(i, vec3(x, y, z), 2.0, shape).with_velocity(
          vec3(-3.0, 0.0, 0.0),
        ),
      )
    }
  }
}

///|
fn build_walls_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  add_static_box_3d(
    world,
    static_id,
    vec3(5.0, 40.0, 0.0),
    vec3(0.02, 80.0, 40.0),
  )
  world.add_body({
    ..@physics3d.RigidBody::new_static(
      static_id + 1,
      vec3(-5.0, 40.0, 0.0),
      BoxShape(half_extents=vec3(0.02, 80.0, 40.0), offset=vec3(0.1, 0.0, 0.0)),
    ),
    rotation: @math3d.Quaternion::from_axis_angle(vec3(0.1, 0.3, 1.0), 0.05),
    restitution: 0.9,
  })
  world.add_body({
    ..@physics3d.RigidBody::new_kinematic(
      static_id + 2,
      vec3(2.5, 40.0, 0.0),
      AABBShape(half_extents=vec3(0.02, 80.0, 40.0), offset=zero3),
    ),
    velocity: vec3(0.0, 0.0, 1.0),
  })
  for i in 0..<2 {
    world.add_body(
      @physics3d.RigidBody::new_static(
        static_id + 3 + i,
        vec3(0.0, -20.0, i.to_double() * 2.0 - 1.0),
        AABBShape(half_extents=vec3(60.0, 0.1, 1.0), offset=zero3),
      ).with_restitution(0.2 * i.to_double()),
    )
  }
  for kind in 0..<3 {
    let k = kind.to_double()
    let body = @physics3d.RigidBody::new_dynamic(
      1000 + kind,
      vec3(k * 2.0, -18.0, 0.0),
      1.0,
      shape_of_kind(kind, vec3(0.3, 0.3, 0.3)),
    ).with_velocity(vec3(0.0, -90.0, 0.0))
    world.add_body(body)
    let slider = {
      ..body,
      id: 1010 + kind,
      position: vec3(-40.0, -19.6, k * 0.7 - 1.7),
      velocity: vec3(60.0, 0.0, 0.0),
      restitution: 0.0,
    }
    world.add_body(slider)
    add_static_box_3d(
      world,
      static_id + 5 + kind,
      vec3(0.0, k * 3.0, 0.0),
      vec3(0.5, 1.0, 0.5),
    )
    world.add_body({
      ..slider,
      id: 1020 + kind,
      position: vec3(-3.0, k * 3.0, -3.0),
      velocity: vec3(100.0, 0.0, 100.0),
      restitution: 0.6,
      rotation: @math3d.Quaternion::from_axis_angle(
        @math3d.Vec3::unit_y(),
        @math.PI,
      ),
    })
  }
  let jitter : Jitter = { state: 0x5EED_3D06, }
  for i in 0..<count {
    let position = vec3(
      0.0,
      20.0 + (i / 4).to_double() * 2.0,
      (i % 4).to_double() * 2.0,
    )
    let rotation = jitter.next_rotation()
    let velocity = jitter.next_vec3().scale(150.0)
    let angular_velocity = jitter.next_vec3().scale(5.0)
    world.add_body({
      ..@physics3d.RigidBody::new_dynamic(
        i,
        position,
        1.0,
        shape_of_kind(i % 3, vec3(0.3, 0.2, 0.25)),
      ),
      rotation,
      velocity,
      angular_velocity,
      restitution: 0.5 + 0.1 * (i % 5).to_double(),
      is_bullet: i % 4 == 0,
    })
  }
}

///|
fn build_slide_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  for i in 0..<8 {
    world.add_body({
      ..@physics3d.RigidBody::new_static(
        static_id + i,
        vec3(i.to_double() * 4.0 - 14.0, -0.5, 0.0),
        shape_of_kind(1 + i % 2, vec3(2.0, 0.5, 6.0)),
      ),
      friction: 0.0,
    })
  }
  for i in 0..<2 {
    let side = i.to_double() * 2.0 - 1.0
    add_static_box_3d(
      world,
      static_id + 10 + i,
      vec3(16.02 * side, 5.0, 0.0),
      vec3(0.02, 5.0, 6.0),
    )
    add_static_box_3d(
      world,
      static_id + 12 + i,
      vec3(0.0, 5.0, 6.02 * side),
      vec3(16.0, 5.0, 0.02),
    )
    world.add_body({
      ..@physics3d.RigidBody::new_static(
        static_id + 14 + i,
        vec3(30.0 + 0.45 * side, 0.0, 0.0),
        AABBShape(half_extents=vec3(0.1, 5.0, 5.0), offset=zero3),
      ),
      restitution: 1.0,
    })
  }
  for kind in 0..<3 {
    world.add_body({
      ..@physics3d.RigidBody::new_dynamic(
        1000 + kind,
        vec3(30.0, 0.0, kind.to_double() * 2.0),
        1.0,
        shape_of_kind(kind, vec3(0.3, 0.3, 0.3)),
      ),
      velocity: vec3(400.0, 0.0, 3.0),
      restitution: 1.0,
    })
  }
  add_static_box_3d(
    world,
    static_id + 16,
    vec3(20.0, 40.0, 0.0),
    vec3(0.05, 5.0, 5.0),
  )
  for i in 0..<3 {
    let y = i.to_double() * 3.0 + 37.0
    world.add_body(
      @physics3d.RigidBody::new_dynamic(
        1020 + i,
        vec3(0.5, y, 0.0),
        0.2,
        SphereShape(offset=zero3, radius=0.06),
      )
      .with_bullet()
      .with_velocity(vec3(300.0, 0.0, 0.0)),
    )
    let ball : @physics3d.ColliderShape = SphereShape(offset=zero3, radius=0.3)
    if i == 2 {
      world.add_body({
        ..@physics3d.RigidBody::new_kinematic(1012, vec3(10.0, y, 0.0), ball),
        velocity: vec3(-90.0, 0.0, 0.0),
      })
    } else {
      world.add_body(
        @physics3d.RigidBody::new_dynamic(
          1010 + i,
          vec3(20.5 - i.to_double(), y, 0.0),
          1.0,
          ball,
        ),
      )
    }
  }
  for i in 0..<5 {
    world.add_body({
      ..@physics3d.RigidBody::new_dynamic(
        1030 + i,
        vec3(i.to_double() * 4.0 - 12.4, 0.288 - 0.002 * i.to_double(), 5.0),
        1.0,
        shape_of_kind(1 + i % 2, vec3(0.3, 0.3, 0.3)),
      ),
      velocity: vec3(60.0, 0.0, 0.0),
      friction: 0.0,
    })
  }
  let jitter : Jitter = { state: 0x5EED_3D08, }
  for i in 0..<count {
    let position = vec3(
      (i % 6).to_double() * 4.0 - 10.0,
      0.295 + (i / 12).to_double(),
      (i / 6 % 2).to_double() * 4.0 - 2.0,
    )
    let size = if i % 8 == 7 { 0.06 } else { 0.3 }
    world.add_body({
      ..@physics3d.RigidBody::new_dynamic(
        i,
        position,
        1.0,
        shape_of_kind(i % 3, vec3(size, size, size)),
      ),
      velocity: jitter
      .next_vec3()
      .mul(vec3(if i % 2 == 0 { 500.0 } else { 120.0 }, 0.0, 20.0)),
      friction: 0.1 * (i % 4).to_double(),
      restitution: 0.25 * (i % 5).to_double(),
      is_bullet: i % 2 == 0,
    })
  }
}

///|
fn build_stacks_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  let rows = ((count + 19) / 20).to_double()
  let floor = vec3(6.0, 0.5, rows * 1.5 + 6.0)
  add_static_box_3d(world, static_id, vec3(-6.0, -0.5, 0.0), floor)
  let jitter : Jitter = { state: 0x5EED_3D09, }
  let half_pi = @math.PI * 0.5
  let quarter_pi = @math.PI * 0.25
  let up = @math3d.Vec3::unit_y()
  let cube = vec3(0.5, 0.5, 0.5)
  for i in 0..<count {
    let column = i / 5
    let level = i % 5
    let position = vec3(
      (column % 4).to_double() * 3.0 - 4.5,
      0.495 + level.to_double() * 0.995,
      ((column / 4).to_double() - (rows - 1.0) * 0.5) * 3.0,
    )
    let aside = jitter.next_vec3().mul(vec3(0.1, 0.0, 0.1))
    let turn = jitter.next_signed() * 0.4
    let position = if column % 4 == 0 { position } else { position.add(aside) }
    let (angle, half_extents) = match column % 4 {
      0 => (0.0, cube)
      1 => (turn, cube)
      2 => ((level % 2).to_double() * quarter_pi, cube)
      _ => ((level % 2).to_double() * half_pi, vec3(1.2, 0.5, 0.3))
    }
    world.add_body(box_3d(i, position, half_extents, up, angle))
  }
  let end = rows * 1.5 + 3.0
  for side in 0..<2 {
    let x = side.to_double() * 12.0 - 10.0
    let id = 1000 + side * 10
    world.add_body(
      box_3d(id, vec3(x, 0.495, -end), cube, up, 0.3).with_velocity(
        vec3(5.0, 0.0, 0.0),
      ),
    )
    let tall = vec3(0.25, 1.0, 0.25)
    world.add_body(
      box_3d(id + 1, vec3(x, 0.995, 1.5 - end), tall, up, 0.0).with_velocity(
        vec3(4.0, 0.0, 0.0),
      ),
    )
    world.add_body({
      ..box_3d(id + 2, vec3(x, 0.495, end), cube, up, 0.0),
      angular_velocity: vec3(0.0, 9.0, 0.0),
    })
    world.add_body(
      box_3d(
        id + 3,
        vec3(x + 2.0, 1.5, end),
        vec3(0.5, 0.4, 0.3),
        vec3(0.6, 0.0, 0.8),
        0.7,
      ),
    )
    world.add_body({
      ..box_3d(
        id + 4,
        vec3(x + 6.0, 0.0, end),
        vec3(0.5, 0.5, 2.0),
        @math3d.Vec3::unit_z(),
        quarter_pi,
      ),
      body_type: Static,
      inv_mass: 0.0,
      inv_inertia: 0.0,
    })
    world.add_body(
      box_3d(
        id + 5,
        vec3(x + 6.02, 1.5, end + 0.1),
        vec3(2.0, 0.4, 0.4),
        @math3d.Vec3::unit_x(),
        quarter_pi,
      ),
    )
    for i in 0..<2 {
      let at = if i == 0 {
        vec3(x + 3.0, 0.29, -end)
      } else {
        vec3(x + 6.1, 1.4, end + 1.5)
      }
      world.add_body(
        @physics3d.RigidBody::new_dynamic(
          id + 6 + i,
          at,
          1.0,
          AABBShape(half_extents=vec3(0.3, 0.3, 0.25), offset=zero3),
        ).with_velocity(vec3(2.0 * (1 - i).to_double(), 0.0, 0.5)),
      )
    }
  }
  world.add_body(
    @physics3d.RigidBody::new_static(
      static_id + 1,
      vec3(6.0, -0.5, 0.0),
      BoxShape(half_extents=floor, offset=zero3),
    ),
  )
}

///|
fn box_3d(
  id : Int32,
  position : @math3d.Vec3,
  half_extents : @math3d.Vec3,
  axis : @math3d.Vec3,
  angle : Double,
) -> @physics3d.RigidBody {
  {
    ..@physics3d.RigidBody::new_dynamic(
      id,
      position,
      1.0,
      BoxShape(half_extents~, offset=zero3),
    ),
    rotation: @math3d.Quaternion::from_axis_angle(axis, angle),
    friction: 0.5,
    restitution: 0.0,
  }
}

///|
fn shape_of_kind(
  kind : Int32,
  half_extents : @math3d.Vec3,
) -> @physics3d.ColliderShape {
  match kind {
    0 => SphereShape(offset=zero3, radius=half_extents.x)
    1 => AABBShape(half_extents~, offset=zero3)
    _ => BoxShape(half_extents~, offset=zero3)
  }
}

///|
fn build_overlap_3d(world : @physics3d.PhysicsWorld, count : Int32) -> Unit {
  let jitter : Jitter = { state: 0x5EED_3D07, }
  for pair in 0..<(count / 2) {
    let id = pair * 2
    let at = vec3(
      (pair % 6).to_double() * 6.0,
      (pair / 6).to_double() * 6.0,
      0.0,
    )
    let mut near = at.add(jitter.next_vec3().mul(vec3(0.5, 0.4, 0.45)))
    let wide = vec3(0.8, 0.6, 0.7)
    let tall = vec3(0.3, 0.9, 0.2)
    let mut size_a = wide
    let mut size_b = tall
    if pair % 2 == 1 {
      size_a = tall
      size_b = wide
    }
    let mut turn_a = jitter.next_rotation()
    let mut turn_b = jitter.next_rotation()
    if pair % 4 == 3 {
      near = at
      size_a = vec3(if pair % 8 == 3 { 0.5 } else { 0.7 }, 0.5, 0.5)
      size_b = size_a
    }
    if pair % 8 == 3 {
      turn_a = @math3d.Quaternion::identity()
      turn_b = @math3d.Quaternion::from_axis_angle(
        @math3d.Vec3::unit_z(),
        @math.PI,
      )
    }
    let make = @physics3d.RigidBody::new_dynamic
    let a = make(id, at, 1.0, shape_of_kind(pair / 3 % 3, size_a))
    let b = make(id + 1, near, 1.0, shape_of_kind(pair % 3, size_b))
    world.add_body({ ..a, rotation: turn_a, })
    world.add_body({ ..b, rotation: turn_b, })
    if pair < 9 {
      world.add_distance_joint({
        body_a_id: id,
        body_b_id: id + 1,
        local_anchor_a: zero3,
        local_anchor_b: zero3,
        rest_length: 2.0,
        hertz: 3.0,
        damping_ratio: 0.5,
      })
    }
  }
}
