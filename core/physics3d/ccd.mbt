///|
pub fn sweep_sphere_sphere(
  pos_a : @math3d.Vec3,
  vel_a : @math3d.Vec3,
  radius_a : Double,
  pos_b : @math3d.Vec3,
  vel_b : @math3d.Vec3,
  radius_b : Double,
) -> Double? {
  let r = radius_a + radius_b
  let d = pos_a.sub(pos_b)
  let v = vel_a.sub(vel_b)
  let a = v.dot(v)
  let b = d.dot(v)
  let c = d.dot(d) - r * r
  if c <= 0.0 {
    return Some(0.0)
  }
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
pub fn sweep_sphere_aabb(
  sphere_pos : @math3d.Vec3,
  sphere_vel : @math3d.Vec3,
  sphere_radius : Double,
  aabb_min : @math3d.Vec3,
  aabb_max : @math3d.Vec3,
) -> Double? {
  let expanded_min = @math3d.Vec3::new(
    aabb_min.x - sphere_radius,
    aabb_min.y - sphere_radius,
    aabb_min.z - sphere_radius,
  )
  let expanded_max = @math3d.Vec3::new(
    aabb_max.x + sphere_radius,
    aabb_max.y + sphere_radius,
    aabb_max.z + sphere_radius,
  )
  if sphere_pos.x >= expanded_min.x &&
    sphere_pos.x <= expanded_max.x &&
    sphere_pos.y >= expanded_min.y &&
    sphere_pos.y <= expanded_max.y &&
    sphere_pos.z >= expanded_min.z &&
    sphere_pos.z <= expanded_max.z {
    return Some(0.0)
  }
  // Slab ray-cast
  let mut t_min = 0.0
  let mut t_max = 1.0
  // X slab
  if sphere_vel.x.abs() < 1.0e-12 {
    if sphere_pos.x < expanded_min.x || sphere_pos.x > expanded_max.x {
      return None
    }
  } else {
    let inv_d = 1.0 / sphere_vel.x
    let mut t1 = (expanded_min.x - sphere_pos.x) * inv_d
    let mut t2 = (expanded_max.x - sphere_pos.x) * inv_d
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
  if sphere_vel.y.abs() < 1.0e-12 {
    if sphere_pos.y < expanded_min.y || sphere_pos.y > expanded_max.y {
      return None
    }
  } else {
    let inv_d = 1.0 / sphere_vel.y
    let mut t1 = (expanded_min.y - sphere_pos.y) * inv_d
    let mut t2 = (expanded_max.y - sphere_pos.y) * inv_d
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
  // Z slab
  if sphere_vel.z.abs() < 1.0e-12 {
    if sphere_pos.z < expanded_min.z || sphere_pos.z > expanded_max.z {
      return None
    }
  } else {
    let inv_d = 1.0 / sphere_vel.z
    let mut t1 = (expanded_min.z - sphere_pos.z) * inv_d
    let mut t2 = (expanded_max.z - sphere_pos.z) * inv_d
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
/// How many bodies a body can run into within one substep. What is left of its
/// motion after the last of them is dropped.
let max_sweep_hits : Int32 = 4

///|
/// Carries a fast body through one substep and returns where it ends up, or
/// `None` if nothing is in its way. Slow motion is left to the contact solver.
///
/// A static box takes away only the motion into it, and the body goes on along
/// its surface, or away from it with restitution. Ending the substep at the box
/// instead would hold a body that slides on a floor in place for good: gravity
/// makes it hit the floor in every substep.
///
/// A bullet is stopped by all other bodies too. It stays with what it hits for the
/// rest of the substep, a little way in, so that the next `step` finds the two in
/// contact and the solver settles the hit. Stopping short of it would leave them
/// apart for good: the bullet would stand still at full speed and never touch.
///
/// `start` holds the positions of all bodies at the beginning of the substep, if
/// there is a bullet: those before the body have moved already, those after it
/// have not.
fn move_fast_body(
  idx : Int32,
  bodies : Array[RigidBody],
  start : Array[@math3d.Vec3],
  vel : VelocityState3D,
  dt : Double,
) -> @math3d.Vec3? {
  let mut body = bodies[idx]
  let dx = vel.vx[idx] * dt
  let dy = vel.vy[idx] * dt
  let dz = vel.vz[idx] * dt
  let limit = slow_motion_limit(body)
  if dx * dx + dy * dy + dz * dz < limit * limit {
    return None
  }
  let mut displacement = @math3d.Vec3::new(dx, dy, dz)
  let mut left = dt
  for hits in 0..<max_sweep_hits {
    let wall = sweep_static_boxes(body, bodies, displacement)
    if body.is_bullet &&
      sweep_bullet(body, idx, displacement, left, bodies, start, vel, dt)
      is Some((toi, motion)) &&
      !(wall is Some((earlier, _, _)) && earlier < toi) {
      body = { ..body, position: body.position.add(displacement.scale(toi)), }
      left *= 1.0 - toi
      displacement = motion.scale(left / dt)
      continue
    }
    guard wall is Some((toi, normal, restitution)) else {
      return if hits == 0 {
        None
      } else {
        Some(body.position.add(displacement))
      }
    }
    body = { ..body, position: body.position.add(displacement.scale(toi)), }
    let closing = vel.vx[idx] * normal.x +
      vel.vy[idx] * normal.y +
      vel.vz[idx] * normal.z
    if closing < 0.0 {
      let impulse = -(1.0 + restitution) * closing
      vel.vx[idx] += normal.x * impulse
      vel.vy[idx] += normal.y * impulse
      vel.vz[idx] += normal.z * impulse
    }
    left *= 1.0 - toi
    displacement = @math3d.Vec3::new(
      vel.vx[idx] * left,
      vel.vy[idx] * left,
      vel.vz[idx] * left,
    )
  }
  Some(body.position)
}

///|
/// The first body that a bullet hits along `displacement`, in the time that is
/// `left` of the substep: when, as a share of `displacement`, and how far that body
/// moves in the whole substep. Static boxes are left to `sweep_static_boxes`.
///
/// Only spheres are swept.
fn sweep_bullet(
  bullet : RigidBody,
  idx : Int32,
  displacement : @math3d.Vec3,
  left : Double,
  bodies : Array[RigidBody],
  start : Array[@math3d.Vec3],
  vel : VelocityState3D,
  dt : Double,
) -> (Double, @math3d.Vec3)? {
  guard bullet.collider is SphereShape(offset~, radius~) else { return None }
  let center = bullet.position.add(offset)
  let depth = (radius * 0.25).min(bullet_depth)
  let share = left / dt
  let mut result = None
  let mut earliest = 1.0
  for i, other in bodies {
    let sphere = other.collider is SphereShape(..)
    if i != idx && (sphere || !(other.body_type is Static)) {
      let motion = if i < idx {
        other.position.sub(start[i])
      } else if other.is_dynamic() && !other.is_sleeping {
        @math3d.Vec3::new(vel.vx[i] * dt, vel.vy[i] * dt, vel.vz[i] * dt)
      } else {
        @math3d.Vec3::zero()
      }
      let position = start[i].add(motion.scale(1.0 - share))
      let (target, half, rotation, rounding) = match other.collider {
        SphereShape(offset~, radius=r) =>
          (
            position.add(offset),
            @math3d.Vec3::zero(),
            @math3d.Quaternion::identity(),
            r,
          )
        _ => {
          let (target, half, rotation) = box_frame({ ..other, position, })
          (target, half, rotation.conjugate(), 0.0)
        }
      }
      let toi = sweep_point_box(
        rotation.rotate_vec3(center.sub(target)),
        rotation.rotate_vec3(displacement.sub(motion.scale(share))),
        half,
        radius + rounding - depth,
      )
      if toi is Some(toi) && toi <= earliest {
        earliest = toi
        result = Some((toi, motion))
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
  a : RigidBody,
  b : RigidBody,
  normal : @math3d.Vec3,
  dt : Double,
) -> Bool {
  (a.is_bullet || b.is_bullet) &&
  a.velocity.sub(b.velocity).dot(normal) * dt > slop
}

///|
/// How deep a bullet goes into what it hits. More than the `slop` that a body
/// rests on another, or the bullet would run into the side of every box in a row
/// that it slides on. The price: a bullet that would graze something and not even
/// get this deep flies past it.
let bullet_depth : Double = 4.0 * slop

///|
/// When a point that moves by `motion` first comes within `reach` of a box around
/// the origin, from 0 to 1. `None` as well if it hardly closes in, which the
/// contact solver can deal with.
///
/// The distance to a box is a convex function of time, so Newton's method comes
/// up to the hit from below and never skips it.
fn sweep_point_box(
  point : @math3d.Vec3,
  motion : @math3d.Vec3,
  half : @math3d.Vec3,
  reach : Double,
) -> Double? {
  let mut toi = 0.0
  for _ in 0..<32 {
    let x = point.x + motion.x * toi
    let y = point.y + motion.y * toi
    let z = point.z + motion.z * toi
    let away_x = x - x.clamp(min=-half.x, max=half.x)
    let away_y = y - y.clamp(min=-half.y, max=half.y)
    let away_z = z - z.clamp(min=-half.z, max=half.z)
    let distance = (away_x * away_x + away_y * away_y + away_z * away_z).sqrt()
    let closing = -(motion.x * away_x + motion.y * away_y + motion.z * away_z) /
      distance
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

///|
/// A quarter of the smallest half extent: a body that moves less than this in a
/// substep cannot get past the contact solver.
fn slow_motion_limit(body : RigidBody) -> Double {
  let half = match body.collider {
    SphereShape(radius~, ..) => radius
    AABBShape(half_extents=he, ..) | BoxShape(half_extents=he, ..) =>
      he.x.min(he.y).min(he.z)
  }
  half * 0.25
}

///|
/// Swept SAT against static boxes: the first hit along `displacement`, as its
/// time, the normal and the restitution. The orientation stays fixed.
fn sweep_static_boxes(
  body : RigidBody,
  bodies : Array[RigidBody],
  displacement : @math3d.Vec3,
) -> (Double, @math3d.Vec3, Double)? {
  let (center, half, rotation, sphere) = match body.collider {
    SphereShape(offset~, radius~) =>
      (
        body.position.add(offset),
        @math3d.Vec3::new(radius, radius, radius),
        @math3d.Quaternion::identity(),
        true,
      )
    _ => {
      let (center, half, rotation) = box_frame(body)
      (center, half, rotation, false)
    }
  }
  // A body that rests on a box is about `slop` deep in it. Along the surface it
  // must not run into the side of the next box, which is as high.
  let skim_depth = slow_motion_limit(body).min(4.0 * slop)
  let moving_axes = box_axes(rotation)
  let mut result = None
  let mut earliest = 1.0
  for other in bodies {
    if !(other.body_type is Static) || other.collider is SphereShape(..) {
      continue
    }
    let (target, target_half, target_rotation) = box_frame(other)
    let target_axes = box_axes(target_rotation)
    let axes = target_axes.copy()
    if !sphere {
      for axis in moving_axes {
        axes.push(axis)
      }
      for a in moving_axes {
        for b in target_axes {
          let cross = a.cross(b)
          if cross.length_squared() > 1.0e-12 {
            axes.push(cross.normalize())
          }
        }
      }
    }
    let delta = center.sub(target)
    let mut entry = -1.0e30
    let mut leave = 1.0
    let mut normal = @math3d.Vec3::zero()
    let mut separated = false
    for axis in axes {
      let radius = box_radius(target_axes, target_half, axis) +
        (if sphere { half.x } else { box_radius(moving_axes, half, axis) })
      let position = delta.dot(axis)
      let speed = displacement.dot(axis)
      if speed.abs() <= slop && (position + speed).abs() >= radius - skim_depth {
        // Apart, or no deeper than what the contact solver takes care of.
        separated = true
        break
      }
      if speed.abs() >= 1.0e-12 {
        let a = (-radius - position) / speed
        let b = (radius - position) / speed
        let near = a.min(b)
        if near > entry {
          entry = near
          normal = if speed > 0.0 { axis.negate() } else { axis }
        }
        leave = leave.min(a.max(b))
        if entry > leave {
          separated = true
          break
        }
      }
    }
    // Initial overlaps belong to the discrete solver, including motion away
    // from a surface. Only intercept a newly entered interval.
    if !separated && entry >= -1.0e-9 && entry <= earliest && leave > 0.0 {
      earliest = entry.max(0.0)
      result = Some((earliest, normal, body.restitution.min(other.restitution)))
    }
  }
  result
}
