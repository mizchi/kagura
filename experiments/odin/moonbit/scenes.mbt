// The scenes of `../scenes/scenes.odin`, built the same way. Change both together.

///|
let dt : Double = 1.0 / 60.0

///|
let radius : Double = 0.5

///|
let pile_spacing : Double = 0.98

///|
let pile_jitter : Double = 0.02

///|
let scatter_spacing : Double = 8.0

///|
let chain_link : Double = 3.0

///|
let resting_spacing : Double = 2.0

///|
let static_id : Int32 = 1_000_000

///|
enum Kind {
  Pile
  Scatter
  Resting
  Rope
  Hinge
  Boxes
  Tumble
  Bullets
  Relax
  Overlap
  Lean
  Rigid
}

///|
struct Scene {
  name : String
  kind : Kind
  count : Int32
  frames : Int32
}

///|
let fingerprint_scenes : Array[Scene] = [
  { name: "pile_256", kind: Pile, count: 256, frames: 240, },
  { name: "scatter_64", kind: Scatter, count: 64, frames: 60, },
  { name: "resting_64", kind: Resting, count: 64, frames: 90, },
  { name: "rope_64", kind: Rope, count: 64, frames: 240, },
  { name: "hinge_64", kind: Hinge, count: 64, frames: 240, },
  { name: "boxes_60", kind: Boxes, count: 60, frames: 300, },
  { name: "tumble_60", kind: Tumble, count: 60, frames: 300, },
  { name: "bullets_24", kind: Bullets, count: 24, frames: 90, },
  { name: "relax_60", kind: Relax, count: 60, frames: 240, },
  { name: "overlap_48", kind: Overlap, count: 48, frames: 60, },
  { name: "lean_64", kind: Lean, count: 64, frames: 150, },
  { name: "rigid_60", kind: Rigid, count: 60, frames: 240, },
]

///|
let bench_scenes : Array[Scene] = [
  { name: "step_pile_64", kind: Pile, count: 64, frames: 8, },
  { name: "step_pile_256", kind: Pile, count: 256, frames: 8, },
  { name: "step_pile_1024", kind: Pile, count: 1024, frames: 8, },
  { name: "step_scatter_1024", kind: Scatter, count: 1024, frames: 8, },
  { name: "step_resting_256", kind: Resting, count: 256, frames: 40, },
  { name: "step_rope_256", kind: Rope, count: 256, frames: 8, },
  { name: "step_hinge_256", kind: Hinge, count: 256, frames: 8, },
]

///|
fn v(x : Double, y : Double) -> @vector.Vec2 {
  @vector.Vec2::new(x, y)
}

///|
/// The world to step, which is another value once its gravity turns.
fn drive(
  world : @physics2d.PhysicsWorld2D,
  kind : Kind,
  frame : Int32,
) -> @physics2d.PhysicsWorld2D {
  match kind {
    Boxes | Relax =>
      world.apply_force(0, v(if frame % 40 < 20 { 6.0 } else { -6.0 }, 0.0))
    Tumble =>
      if frame % 50 == 0 {
        world.apply_impulse(frame / 50, v(1.5, 4.0))
      }
    Lean => if frame == 60 { return { ..world, gravity: v(3.0, -9.8), } }
    Rigid =>
      if frame % 40 == 20 {
        world.apply_force(0, v(200.0, 0.0))
        world.step(0.0)
      }
    _ => ()
  }
  world
}

///|
fn build(kind : Kind, count : Int32) -> @physics2d.PhysicsWorld2D {
  let base = @physics2d.SolverConfig2D::default()
  let solver_config = match kind {
    Relax => { ..base, relax_iterations: 1, }
    Rigid => { ..base, contact_hertz: 0.0, }
    _ => base
  }
  let world = @physics2d.PhysicsWorld2D::new(v(0.0, -9.8), 1.0, solver_config~)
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
          local_anchor_a: v(0.0, 0.0),
          local_anchor_b: v(0.0, 0.0),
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
          local_anchor_a: v(chain_link * 0.5, 0.0),
          local_anchor_b: v(-chain_link * 0.5, 0.0),
          hertz: 60.0,
          damping_ratio: 1.0,
        })
      }
    }
    Boxes => build_boxes(world, count)
    Tumble => build_tumble(world, count)
    Bullets => build_bullets(world, count)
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
        local_anchor_a: v(0.0, 0.0),
        local_anchor_b: v(0.0, 0.0),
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
    local_anchor_a: v(0.2, 0.1),
    local_anchor_b: v(0.0, 0.0),
    rest_length: 1.5,
    hertz: distance_hertz,
    damping_ratio: 0.7,
  })
  world.add_revolute_joint({
    body_a_id: 2,
    body_b_id: 3,
    local_anchor_a: v(0.6, 0.0),
    local_anchor_b: v(-0.6, 0.0),
    hertz: revolute_hertz,
    damping_ratio: 1.0,
  })
}

///|
/// The LCG of `core/physics2d/bench_fixtures.mbt`, which is private to that package.
struct Jitter {
  mut state : UInt32
}

///|
fn Jitter::next_signed(self : Jitter) -> Double {
  self.state = self.state * 1664525 + 1013904223
  ((self.state >> 8) & 0xFFFFFF).reinterpret_as_int().to_double() / 8388608.0 -
  1.0
}

///|
fn grid_columns(count : Int32) -> Int32 {
  let mut columns = 1
  while columns * columns < count {
    columns += 1
  }
  columns
}

///|
fn circle(id : Int32, position : @vector.Vec2) -> @physics2d.RigidBody2D {
  @physics2d.RigidBody2D::new_dynamic(
    id,
    position,
    1.0,
    CircleShape(v(0.0, 0.0), radius),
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
      AABBShape2D(half_extents, v(0.0, 0.0)),
    ),
  )
}

///|
fn add_container(world : @physics2d.PhysicsWorld2D, span : Double) -> Unit {
  add_static_box(world, static_id, v(0.0, -0.5), v(span * 0.5 + 2.0, 0.5))
  add_static_box(
    world,
    static_id + 1,
    v(-span * 0.5 - 0.5, span * 0.5),
    v(0.5, span * 0.5),
  )
  add_static_box(
    world,
    static_id + 2,
    v(span * 0.5 + 0.5, span * 0.5),
    v(0.5, span * 0.5),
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
    world.add_body(circle(i, v(x, y)).with_friction(0.4))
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
    world.add_body(circle(i, v(x, y)))
  }
}

///|
fn build_resting(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  add_static_box(
    world,
    static_id,
    v(0.0, -0.5),
    v(count.to_double() * resting_spacing * 0.5 + 2.0, 0.5),
  )
  for i in 0..<count {
    let x = (i.to_double() - (count.to_double() - 1.0) * 0.5) * resting_spacing
    world.add_body(circle(i, v(x, radius)).with_friction(0.4))
  }
}

///|
fn build_chain(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  world.add_body(
    @physics2d.RigidBody2D::new_static(
      0,
      v(0.0, 0.0),
      CircleShape(v(0.0, 0.0), radius),
    ),
  )
  for i in 1..<count {
    world.add_body(circle(i, v(i.to_double() * chain_link, 0.0)))
  }
}

///|
fn build_boxes(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  add_container(world, 10.0)
  world.add_body({
    ..@physics2d.RigidBody2D::new_kinematic(
      static_id + 3,
      v(-2.0, 0.6),
      AABBShape2D(v(2.0, 0.2), v(0.0, 0.0)),
    ),
    velocity: v(1.5, 0.0),
    friction: 0.9,
  })
  let jitter : Jitter = { state: 0x5EED_2D03, }
  for i in 0..<count {
    let position = v(
      (i % 6).to_double() * 1.3 - 3.2 + jitter.next_signed() * 0.2,
      2.0 + (i / 6).to_double() * 1.2,
    )
    let body = if i % 3 == 2 {
      @physics2d.RigidBody2D::new_dynamic(
        i,
        position,
        0.8,
        CircleShape(v(0.05, 0.0), 0.4),
      )
    } else {
      @physics2d.RigidBody2D::new_dynamic(
        i,
        position,
        1.0 + 0.25 * (i % 5).to_double(),
        AABBShape2D(v(0.35 + 0.05 * (i % 4).to_double(), 0.45), v(0.0, 0.0)),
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
      v(-3.0, 1.5),
      OBBShape2D(v(2.5, 0.2), v(0.0, 0.0)),
    ),
    angle: -0.4,
  })
  let jitter : Jitter = { state: 0x5EED_2D04, }
  for i in 0..<count {
    let position = v(
      (i % 7).to_double() * 1.4 - 4.2 + jitter.next_signed() * 0.2,
      4.0 + (i / 7).to_double() * 1.3,
    )
    let collider : @physics2d.ColliderShape2D = match i % 4 {
      0 | 1 => OBBShape2D(v(0.55, 0.3), v(0.05 * (i % 3).to_double(), 0.0))
      2 => CircleShape(v(0.0, 0.0), 0.45)
      _ => AABBShape2D(v(0.4, 0.4), v(0.0, 0.0))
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
  add_static_box(world, static_id, v(10.0, 0.0), v(0.05, 40.0))
  let jitter : Jitter = { state: 0x5EED_2D05, }
  for i in 0..<count {
    let y = (i / 2).to_double() * 1.5
    if i % 2 == 0 {
      let jx = jitter.next_signed()
      let jy = jitter.next_signed()
      world.add_body(
        @physics2d.RigidBody2D::new_dynamic(
          i,
          v(0.0, y),
          0.2,
          CircleShape(v(0.0, 0.0), 0.1),
        )
        .with_bullet()
        .apply_impulse(v(40.0 + jx * 10.0, jy)),
      )
    } else {
      world.add_body({
        ..@physics2d.RigidBody2D::new_dynamic(
          i,
          v(6.0, y + (if i % 4 == 1 { 0.0 } else { 0.7 })),
          2.0,
          CircleShape(v(0.0, 0.0), 0.3),
        ),
        velocity: v(-3.0, 0.0),
      })
    }
  }
}

///|
fn build_overlap(world : @physics2d.PhysicsWorld2D, count : Int32) -> Unit {
  let jitter : Jitter = { state: 0x5EED_2D06, }
  for pair in 0..<(count / 2) {
    let id = pair * 2
    let at = v((pair % 6).to_double() * 6.0, (pair / 6).to_double() * 5.0)
    let jx = jitter.next_signed()
    let jy = jitter.next_signed()
    let near = at.add(v(jx * 0.5, jy * 0.4))
    let angle = jitter.next_signed() * 3.0
    let none = v(0.0, 0.0)
    let make = @physics2d.RigidBody2D::new_dynamic
    match pair % 4 {
      0 => {
        world.add_body(make(id, at, 1.0, AABBShape2D(v(0.8, 0.6), none)))
        world.add_body(make(id + 1, near, 1.0, CircleShape(none, 0.3)))
      }
      1 => {
        let box = make(id, at, 1.0, OBBShape2D(v(0.8, 0.6), none))
        world.add_body({ ..box, angle, })
        world.add_body(make(id + 1, near, 1.0, CircleShape(none, 0.3)))
      }
      2 => {
        let a = make(id, at, 1.0, OBBShape2D(v(1.2, 0.1), none))
        world.add_body({ ..a, angle, })
        let b = make(id + 1, near, 1.0, OBBShape2D(v(0.1, 1.2), none))
        world.add_body({ ..b, angle, })
      }
      _ => {
        let wall = make(id, at, 1.0, AABBShape2D(v(0.1, 1.0), none))
        world.add_body({ ..wall, velocity: v(-20.0, 0.0), })
        let bullet = make(
          id + 1,
          near.sub(v(2.2, 0.0)),
          0.2,
          CircleShape(none, 0.1),
        )
        world.add_body({ ..bullet, velocity: v(40.0, 0.0), is_bullet: true, })
      }
    }
  }
}
