///|
fn box_at(
  id : Int32,
  position : (Double, Double, Double),
  half : (Double, Double, Double),
) -> RigidBody {
  let v = @math3d.Vec3::new
  RigidBody::new_dynamic(
    id,
    v(position.0, position.1, position.2),
    1.0,
    BoxShape(
      half_extents=v(half.0, half.1, half.2),
      offset=@math3d.Vec3::zero(),
    ),
  ).with_restitution(0.0)
}

///|
let cube : (Double, Double, Double) = (0.5, 0.5, 0.5)

///|
fn turned(
  body : RigidBody,
  axis : (Double, Double, Double),
  angle : Double,
) -> RigidBody {
  let axis = @math3d.Vec3::new(axis.0, axis.1, axis.2).normalize()
  { ..body, rotation: @math3d.Quaternion::from_axis_angle(axis, angle), }
}

///|
/// A floor with its top at y = 0. Its friction is that of the boxes on it.
fn floor_of(friction : Double) -> RigidBody {
  {
    ..box_at(0, (0.0, -0.5, 0.0), (50.0, 0.5, 50.0)),
    body_type: Static,
    inv_mass: 0.0,
    inv_inertia: 0.0,
    friction,
  }
}

///|
fn boxes_world(friction : Double, boxes : Array[RigidBody]) -> PhysicsWorld {
  let gravity = @math3d.Vec3::new(0.0, -10.0, 0.0)
  let world = PhysicsWorld::new(gravity, 100.0)
  world.add_body(floor_of(friction))
  for body in boxes {
    world.add_body(body.with_friction(friction))
  }
  world
}

///|
fn contacts_of(a : RigidBody, b : RigidBody) -> Array[Contact] {
  let points = ContactPoints3D::new()
  points.fill(a, b)
  points.contacts
}

///|
/// The y axis of the body, as far as it points up.
fn upright(body : RigidBody) -> Double {
  body.rotation.rotate_vec3(@math3d.Vec3::unit_y()).y
}

///|
/// 1 if some face lies flat on the floor, whichever it is.
fn lies_flat(body : RigidBody) -> Double {
  box_axes(body.rotation).fold(init=0.0, (best, axis) => best.max(axis.y.abs()))
}

///|
fn assert_close(
  actual : Double,
  expected : Double,
  within : Double,
) -> Unit raise {
  if !((actual - expected).abs() <= within) {
    fail("\{actual} is not within \{within} of \{expected}")
  }
}

///|
/// The points, rounded and sorted, as `x y z: depth`.
fn describe(contacts : Array[Contact]) -> String {
  let round = (x : Double) => (x * 1000.0).round() / 1000.0 + 0.0
  let lines = contacts.map(c => {
    let p = c.contact_point
    "\{round(p.x)} \{round(p.y)} \{round(p.z)}: \{round(c.penetration)}"
  })
  lines.sort()
  lines.join(" | ")
}

///|
test "a cube on a floor touches with its four lower corners" {
  let body = box_at(1, (3.0, 0.48, 2.0), cube)
  let expected = "2.5 -0.01 1.5: 0.02 | 2.5 -0.01 2.5: 0.02 | 3.5 -0.01 1.5: 0.02 | 3.5 -0.01 2.5: 0.02"
  assert_eq(describe(contacts_of(floor_of(0.3), body)), expected)
  assert_eq(describe(contacts_of(body, floor_of(0.3))), expected)
  for c in contacts_of(floor_of(0.3), body) {
    assert_close(c.normal.y, 1.0, 1.0e-12)
  }
  for c in contacts_of(body, floor_of(0.3)) {
    assert_close(c.normal.y, -1.0, 1.0e-12)
    assert_eq((c.body_a_id, c.body_b_id), (1, 0))
  }
}

///|
test "a tilted cube touches with the corners that are in the floor" {
  // Turned around z, so that the edge at +x is the lowest.
  let body = turned(box_at(1, (0.0, 0.58, 0.0), cube), (0.0, 0.0, 1.0), -0.2)
  // The corner is at (0.5, -0.5), turned by -0.2.
  let (sin, cos) = (0.19866933079506122, 0.9800665778412416)
  let (x, y) = (0.5 * cos - 0.5 * sin, 0.58 - 0.5 * sin - 0.5 * cos)
  let contacts = contacts_of(floor_of(0.3), body)
  assert_eq(contacts.length(), 2)
  for c in contacts {
    assert_close(c.contact_point.x, x, 1.0e-9)
    assert_close(c.contact_point.z.abs(), 0.5, 1.0e-9)
    assert_close(c.penetration, 0.0 - y, 1.0e-9)
  }
}

///|
test "a face that hangs over touches up to the edge" {
  let table = box_at(0, (0.0, -0.5, 0.0), (1.0, 0.5, 1.0))
  let body = box_at(1, (0.8, 0.49, 0.0), cube)
  let expected = "1 -0.005 0.5: 0.01 | 1 -0.005 -0.5: 0.01 | 0.3 -0.005 0.5: 0.01 | 0.3 -0.005 -0.5: 0.01"
  assert_eq(describe(contacts_of(table, body)), expected)
  // The other way round the small face is the one that is cut to the large one.
  assert_eq(describe(contacts_of(body, table)), expected)
}

///|
test "of eight corners the four that hold the box best are left" {
  // Two squares, one turned by an eighth, share an octagon.
  let below = box_at(0, (0.0, 0.0, 0.0), cube)
  let above = turned(
    box_at(1, (0.0, 0.99, 0.0), cube),
    (0.0, 1.0, 0.0),
    0.7853981633974483,
  )
  let contacts = contacts_of(below, above)
  assert_eq(contacts.length(), 4)
  let mut area = 0.0
  for i in 0..<4 {
    let (p, q) = (
      contacts[i].contact_point,
      contacts[(i + 1) % 4].contact_point,
    )
    area += (p.x * q.z - p.z * q.x) / 2.0
    assert_close(contacts[i].penetration, 0.01, 1.0e-9)
  }
  // The octagon has an area of 0.828, and no four corners of it more than 0.586.
  assert_true(area.abs() > 0.5)
}

///|
test "two edges that cross touch at one point between them" {
  // Beams on their edges, one along x and one along z.
  let eighth = 0.7853981633974483
  let half_diagonal = 0.5 * 1.4142135623730951
  let along_x = turned(
    box_at(0, (0.0, 0.0, 0.3), (4.0, 0.5, 0.5)),
    (1.0, 0.0, 0.0),
    eighth,
  )
  let along_z = turned(
    box_at(1, (1.5, 2.0 * half_diagonal - 0.02, 0.0), (0.5, 0.5, 4.0)),
    (0.0, 0.0, 1.0),
    eighth,
  )
  let contacts = contacts_of(along_x, along_z)
  assert_eq(contacts.length(), 1)
  let { contact_point, normal, penetration, .. } = contacts[0]
  assert_close(penetration, 0.02, 1.0e-9)
  assert_close(normal.y, 1.0, 1.0e-9)
  assert_close(contact_point.x, 1.5, 1.0e-9)
  assert_close(contact_point.y, half_diagonal - 0.01, 1.0e-9)
  assert_close(contact_point.z, 0.3, 1.0e-9)
}

///|
/// The lines of these edges come nearest beyond the end of one of them, of `a`
/// in the first pair and of `b` in the second. Cutting each edge to its own
/// length put the point up to 0.17 outside the boxes.
test "edges touch between their ends" {
  let pairs = [
    (
      turned(
        box_at(0, (0.0, 0.0, 0.0), (0.45, 0.595, 0.595)),
        (0.21, -0.13, -0.55),
        0.155,
      ),
      turned(
        box_at(1, (1.29, 0.78, -0.705), (0.61, 0.81, 0.5)),
        (-0.43, -0.69, -0.13),
        0.527,
      ),
    ),
    (
      turned(
        box_at(0, (0.0, 0.0, 0.0), (0.9, 0.31, 0.085)),
        (0.01, -0.56, -0.43),
        -2.976,
      ),
      turned(
        box_at(1, (0.465, -1.41, 0.195), (0.39, 1.025, 0.91)),
        (0.63, -0.01, 0.0),
        -2.759,
      ),
    ),
  ]
  for (a, b) in pairs {
    let contacts = contacts_of(a, b)
    assert_eq(contacts.length(), 1)
    for body in [a, b] {
      let (center, half, rotation) = box_frame(body)
      let at = rotation
        .conjugate()
        .rotate_vec3(contacts[0].contact_point.sub(center))
      assert_true(at.x.abs() < half.x + 0.02)
      assert_true(at.y.abs() < half.y + 0.02)
      assert_true(at.z.abs() < half.z + 0.02)
    }
  }
}

///|
test "a pair in which nothing can turn has one contact" {
  let ball = {
    ..box_at(1, (0.0, 0.48, 0.0), cube),
    collider: SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
  }
  assert_eq(contacts_of(floor_of(0.3), ball).length(), 1)
  // It lies below the box, and not halfway to the center of the floor.
  let crate = { ..box_at(1, (30.0, 0.48, 9.0), cube), inv_inertia: 0.0, }
  for
    contacts in [
      contacts_of(floor_of(0.3), crate),
      contacts_of(crate, floor_of(0.3)),
    ] {
    assert_eq(describe(contacts), "30 0 9: 0.02")
  }
}

///|
/// Only an axis across the long edges has these apart, and those are almost parallel.
test "long boxes that are almost parallel do not touch across a gap" {
  let long = (20.0, 0.1, 0.1)
  for angle in [0.0001, 0.0009, 0.0011, 0.01] {
    let touches = distance => {
      let above = box_at(1, (0.0, distance, distance), long)
      let above = turned(above, (0.0, 1.0, 1.0), angle)
      let below = box_at(0, (0.0, 0.0, 0.0), long)
      let touches = !contacts_of(below, above).is_empty()
      assert_eq(generate_contact(below, above) is Some(_), touches)
      touches
    }
    assert_false(touches(0.201))
    assert_true(touches(0.199))
  }
}

///|
test "each contact of a pair starts from its own impulse" {
  let cache = ContactCache3D::new()
  let up = @math3d.Vec3::unit_y()
  for point in 0..<4 {
    cache.store(7, 3, up, -1.0 - point.to_double(), 0.0, point~)
  }
  assert_eq(cache.length(), 4)
  for point in 0..<4 {
    let row = cache.find(3, 7, point~)
    assert_eq(cache.normal_impulse[row], -1.0 - point.to_double())
  }
  assert_true(cache.contains(3, 7))
  assert_eq(cache.find(3, 7, point=4), -1)
  cache.clear()
  cache.store(7, 3, up, -9.0, 0.0, point=2)
  assert_eq(cache.find(7, 3), -1)
  assert_eq(cache.normal_impulse[cache.find(7, 3, point=2)], -9.0)
  let world = boxes_world(0.3, [box_at(1, (0.0, 0.49, 0.0), cube)])
  world.step(1.0 / 60.0)
  assert_eq(world.contact_cache.length(), 4)
}

///|
/// Friction used to act at one point below the center of the box, where nothing
/// kept it from turning the box: every sliding cube rose onto an edge.
test "a cube slides flat and stops where friction says" {
  for friction in [0.1, 0.5] {
    for speed in [3.0, 10.0] {
      let body = {
        ..box_at(1, (-25.0, 0.495, 0.0), cube),
        linear_damping: 0.0,
      }
      let world = boxes_world(friction, [
        body.with_velocity(@math3d.Vec3::new(speed, 0.0, 0.0)),
      ])
      let mut highest = 0.0
      let stop = speed / (friction * 10.0)
      for _ in 0..<((stop + 1.0) * 60.0).to_int() {
        world.step(1.0 / 60.0)
        highest = highest.max(world.bodies[1].position.y)
      }
      assert_true(highest < 0.51)
      let after = world.bodies[1]
      assert_true(after.is_sleeping)
      assert_close(upright(after), 1.0, 1.0e-4)
      let distance = speed * speed / (2.0 * friction * 10.0)
      assert_close(after.position.x, distance - 25.0, distance * 0.02)
      assert_close(after.position.z, 0.0, 0.05)
    }
  }
}

///|
test "a tall box tips over where friction is strong" {
  // Four times as tall as wide: it tips above a friction of 1/4.
  for (friction, falls) in [(0.1, false), (0.6, true)] {
    let body = box_at(1, (0.0, 0.995, 0.0), (0.25, 1.0, 0.25))
    let world = boxes_world(friction, [
      body.with_velocity(@math3d.Vec3::new(5.0, 0.0, 0.0)),
    ])
    for _ in 0..<240 {
      world.step(1.0 / 60.0)
    }
    let after = world.bodies[1]
    assert_eq(upright(after).abs() < 0.1, falls)
    assert_close(lies_flat(after), 1.0, 1.0e-3)
  }
}

///|
test "a box that lands on a corner comes to rest on a face" {
  for angle in [0.05, 0.3, 0.7] {
    let body = box_at(1, (0.0, 1.5, 0.0), cube)
    let world = boxes_world(0.4, [turned(body, (0.6, 0.0, 0.8), angle)])
    for _ in 0..<300 {
      world.step(1.0 / 60.0)
    }
    let after = world.bodies[1]
    assert_true(after.is_sleeping)
    assert_close(lies_flat(after), 1.0, 1.0e-3)
    assert_close(after.position.y, 0.495, 0.005)
  }
}

///|
test "a cube on a slope stays or slides, and does not roll" {
  let angle = 0.35
  let (sin, cos) = (0.3428978074554514, 0.9393727128473789)
  for friction in [0.2, 0.6] {
    let world = boxes_world(friction, [])
    let slope = turned(floor_of(friction), (0.0, 0.0, 1.0), -angle)
    let normal = slope.rotation.rotate_vec3(@math3d.Vec3::unit_y())
    world.bodies[0] = { ..slope, position: normal.scale(-0.5), }
    world.add_body({
      ..box_at(1, (0.0, 0.0, 0.0), cube).with_friction(friction),
      position: normal.scale(0.495),
      rotation: slope.rotation,
    })
    for _ in 0..<60 {
      world.step(1.0 / 60.0)
    }
    let after = world.bodies[1]
    let speed = (10.0 * (sin - friction * cos)).max(0.0)
    assert_close(after.velocity.length(), speed, 0.05)
    let up = after.rotation.rotate_vec3(@math3d.Vec3::unit_y())
    assert_close(up.dot(normal), 1.0, 1.0e-4)
  }
}

///|
test "friction stops a box that spins on its face" {
  let body = {
    ..box_at(1, (0.0, 0.495, 0.0), cube),
    angular_velocity: @math3d.Vec3::new(0.0, 6.0, 0.0),
  }
  for (friction, stops) in [(0.0, false), (0.5, true)] {
    let world = boxes_world(friction, [body])
    for _ in 0..<60 {
      world.step(1.0 / 60.0)
    }
    let speed = world.bodies[1].angular_velocity.length()
    assert_eq(speed < 0.05, stops)
    assert_eq(speed > 5.0, !stops)
  }
}

///|
/// Cubes put on each other a little to one side and to the other, and turned
/// that way.
fn stack_of(
  count : Int32,
  aside : Double,
  angle : Double,
  steps_per_second : Int32,
) -> Bool {
  let boxes = Array::makei(count, i => {
    let side = if i % 2 == 0 { 1.0 } else { -1.0 }
    let (x, z) = (side * aside, side * aside / 2.0)
    let y = 0.495 + i.to_double() * 0.995
    turned(box_at(i + 1, (x, y, z), cube), (0.0, 1.0, 0.0), side * angle)
  })
  let world = boxes_world(0.5, boxes)
  for _ in 0..<(steps_per_second * 3) {
    world.step(1.0 / steps_per_second.to_double())
  }
  let top = world.bodies[count]
  top.is_sleeping &&
  upright(top) > 0.999 &&
  top.position.y > count.to_double() - 0.8
}

///|
test "stacks of boxes stand and fall asleep" {
  for aside in [0.0, 0.05, 0.1] {
    for angle in [0.0, 0.2, 0.4] {
      assert_true(stack_of(10, aside, angle, 60))
      // In steps this long the solver has to follow how the boxes turn within
      // one. Without that, four of these nine fell.
      assert_true(stack_of(5, aside, angle, 30))
    }
  }
}

///|
test "only the turn of a box moves the point where it touches" {
  let spin = @math3d.Vec3::new(0.0, 0.0, -3.0)
  let crate = box_at(1, (0.0, 0.49, 0.0), cube)
  let ball = {
    ..box_at(2, (5.0, 0.49, 0.0), cube),
    collider: SphereShape(offset=@math3d.Vec3::zero(), radius=0.5),
  }
  let world = boxes_world(0.0, [
    { ..crate, angular_velocity: spin, },
    { ..ball, angular_velocity: spin, },
  ])
  world.step(1.0 / 60.0)
  let vel = world.velocity_state
  assert_true(vel.turned_z[1] < 0.0)
  assert_eq(vel.turned_z[2], 0.0)
}
