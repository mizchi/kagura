///|
/// Compute Time of Impact (TOI) for two moving circles.
/// Returns Some(toi) where 0 <= toi <= 1 if they collide during the sweep,
/// or None if no collision.
/// pos_a, vel_a: circle A center and displacement this frame
/// pos_b, vel_b: circle B center and displacement this frame
/// radius_a, radius_b: radii
pub fn sweep_circle_circle(
  pos_a : @vector.Vec2,
  vel_a : @vector.Vec2,
  radius_a : Double,
  pos_b : @vector.Vec2,
  vel_b : @vector.Vec2,
  radius_b : Double,
) -> Double? {
  let r = radius_a + radius_b
  let d = pos_a.sub(pos_b) // relative position
  let v = vel_a.sub(vel_b) // relative velocity
  // Solve |d + v*t|^2 = r^2
  // a*t^2 + 2*b*t + c = 0
  let a = v.dot(v)
  let b = d.dot(v)
  let c = d.dot(d) - r * r
  // Already overlapping at t=0
  if c <= 0.0 {
    return Some(0.0)
  }
  // Not moving toward each other
  if a < 1.0e-12 {
    return None
  }
  let discriminant = b * b - a * c
  if discriminant < 0.0 {
    return None
  }
  let sqrt_disc = discriminant.sqrt()
  let t = (-b - sqrt_disc) / a
  if t >= 0.0 && t <= 1.0 {
    Some(t)
  } else {
    None
  }
}

///|
/// Compute TOI for a moving circle against a static/slow AABB.
/// Uses Minkowski sum approach: expand AABB by circle radius, then ray-cast.
pub fn sweep_circle_aabb(
  circle_pos : @vector.Vec2,
  circle_vel : @vector.Vec2,
  circle_radius : Double,
  aabb_min : @vector.Vec2,
  aabb_max : @vector.Vec2,
) -> Double? {
  // Expand AABB by circle radius (Minkowski sum)
  let expanded_min = @vector.Vec2::new(
    aabb_min.x - circle_radius,
    aabb_min.y - circle_radius,
  )
  let expanded_max = @vector.Vec2::new(
    aabb_max.x + circle_radius,
    aabb_max.y + circle_radius,
  )
  // Check if circle is already inside expanded AABB
  if circle_pos.x >= expanded_min.x &&
    circle_pos.x <= expanded_max.x &&
    circle_pos.y >= expanded_min.y &&
    circle_pos.y <= expanded_max.y {
    return Some(0.0)
  }
  // Ray-cast: find t where circle_pos + circle_vel * t enters expanded AABB
  // Slab method
  let mut t_min = 0.0
  let mut t_max = 1.0
  // X slab
  if circle_vel.x.abs() < 1.0e-12 {
    if circle_pos.x < expanded_min.x || circle_pos.x > expanded_max.x {
      return None
    }
  } else {
    let inv_d = 1.0 / circle_vel.x
    let mut t1 = (expanded_min.x - circle_pos.x) * inv_d
    let mut t2 = (expanded_max.x - circle_pos.x) * inv_d
    if t1 > t2 {
      let tmp = t1
      t1 = t2
      t2 = tmp
    }
    if t1 > t_min {
      t_min = t1
    }
    if t2 < t_max {
      t_max = t2
    }
    if t_min > t_max {
      return None
    }
  }
  // Y slab
  if circle_vel.y.abs() < 1.0e-12 {
    if circle_pos.y < expanded_min.y || circle_pos.y > expanded_max.y {
      return None
    }
  } else {
    let inv_d = 1.0 / circle_vel.y
    let mut t1 = (expanded_min.y - circle_pos.y) * inv_d
    let mut t2 = (expanded_max.y - circle_pos.y) * inv_d
    if t1 > t2 {
      let tmp = t1
      t1 = t2
      t2 = tmp
    }
    if t1 > t_min {
      t_min = t1
    }
    if t2 < t_max {
      t_max = t2
    }
    if t_min > t_max {
      return None
    }
  }
  if t_min >= 0.0 && t_min <= 1.0 {
    Some(t_min)
  } else {
    None
  }
}

///|
/// How many bodies a bullet can run into within one substep. What is left of its
/// motion after the last of them is dropped.
let max_sweep_hits : Int32 = 4

///|
/// Moves a bullet through one substep and returns where it ends up. `start` holds
/// the positions of all bodies at the beginning of the substep: those before the
/// bullet have moved already, those after it have not.
///
/// The bullet stays with what it hits for the rest of the substep, a little way
/// in, so that the next `step` finds the two in contact and the solver settles the
/// hit. Stopping short of it would leave them apart for good: the bullet would
/// stand still at full speed and never touch.
fn move_bullet(
  idx : Int32,
  bodies : Array[RigidBody2D],
  start : Array[@vector.Vec2],
  vel : VelocityState2D,
  dt : Double,
) -> @vector.Vec2 {
  let mut position = bodies[idx].position
  let mut motion = @vector.Vec2::new(vel.vx[idx] * dt, vel.vy[idx] * dt)
  // Only circles are swept. One that moves less than a quarter of its radius in a
  // substep cannot get past the contact solver.
  guard bodies[idx].collider is CircleShape(offset, radius) &&
    motion.length() >= radius * 0.25 else {
    return position.add(motion)
  }
  let mut left = 1.0
  for _ in 0..<max_sweep_hits {
    let center = position.add(offset)
    guard sweep_bullet(
        idx, center, radius, motion, left, bodies, start, vel, dt,
      )
      is Some((toi, carried)) else {
      return position.add(motion)
    }
    position = position.add(motion.scale(toi))
    left *= 1.0 - toi
    motion = carried.scale(left)
  }
  position
}

///|
/// The first body that a bullet hits along `motion`, in the last share `left` of
/// the substep: when, as a share of `motion`, and how far that body moves in the
/// whole substep.
fn sweep_bullet(
  idx : Int32,
  center : @vector.Vec2,
  radius : Double,
  motion : @vector.Vec2,
  left : Double,
  bodies : Array[RigidBody2D],
  start : Array[@vector.Vec2],
  vel : VelocityState2D,
  dt : Double,
) -> (Double, @vector.Vec2)? {
  let depth = (radius * 0.25).min(bullet_depth)
  let mut result = None
  let mut earliest = 1.0
  for i, other in bodies {
    if i != idx {
      let other_motion = if i < idx {
        other.position.sub(start[i])
      } else if other.is_dynamic() && !other.is_sleeping {
        @vector.Vec2::new(vel.vx[i] * dt, vel.vy[i] * dt)
      } else {
        @vector.Vec2::zero()
      }
      let (offset, half, angle, rounding) = match other.collider {
        CircleShape(offset, r) => (offset, @vector.Vec2::zero(), 0.0, r)
        AABBShape2D(half, offset) => (offset, half, 0.0, 0.0)
        OBBShape2D(half, offset) =>
          (offset.rotate(other.angle), half, other.angle, 0.0)
      }
      let target = start[i].add(offset).add(other_motion.scale(1.0 - left))
      let toi = sweep_point_box(
        center.sub(target).rotate(-angle),
        motion.sub(other_motion.scale(left)).rotate(-angle),
        half,
        radius + rounding - depth,
      )
      if toi is Some(toi) && toi <= earliest {
        earliest = toi
        result = Some((toi, other_motion))
      }
    }
  }
  result
}

///|
/// Whether a bullet closes in too fast for a soft contact. A soft contact leaves
/// it almost a third of its speed after a whole `step`, and would hold it in place
/// for several of them. A rigid one stops it at once, and makes it bounce as far as
/// its restitution says.
fn is_bullet_hit(
  a : RigidBody2D,
  b : RigidBody2D,
  normal : @vector.Vec2,
  dt : Double,
) -> Bool {
  (a.is_bullet || b.is_bullet) &&
  a.velocity.sub(b.velocity).dot(normal) * dt > slop
}

///|
/// How deep a bullet goes into what it hits. More than the `slop` that a body
/// rests in a floor, or the bullet would run into the side of every tile of the
/// floor that it slides on. The price: a bullet that would graze something and not
/// even get this deep flies past it.
let bullet_depth : Double = 4.0 * slop

///|
/// When a point that moves by `motion` first comes within `reach` of a box around
/// the origin, from 0 to 1. `None` as well if it hardly closes in, which the
/// contact solver can deal with.
///
/// The distance to a box is a convex function of time, so Newton's method comes
/// up to the hit from below and never skips it.
fn sweep_point_box(
  point : @vector.Vec2,
  motion : @vector.Vec2,
  half : @vector.Vec2,
  reach : Double,
) -> Double? {
  let mut toi = 0.0
  for _ in 0..<32 {
    let x = point.x + motion.x * toi
    let y = point.y + motion.y * toi
    let away_x = x - x.clamp(min=-half.x, max=half.x)
    let away_y = y - y.clamp(min=-half.y, max=half.y)
    let distance = (away_x * away_x + away_y * away_y).sqrt()
    let closing = -(motion.x * away_x + motion.y * away_y) / distance
    guard closing > slop else { return None }
    let gap = distance - reach
    if gap < 1.0e-9 {
      return Some(toi)
    }
    toi += gap / closing
    if toi > 1.0 {
      return None
    }
  }
  None
}
