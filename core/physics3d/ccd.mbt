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
/// Sweep a bullet body against every other body, returning the earliest time of
/// impact in `[0, 1]`.
///
/// Velocities come from `vel`, not from the bodies: during the substep loop the
/// bodies' own velocity fields are a substep stale (see `PhysicsWorld::step`).
/// Positions still come from the bodies, and are read as the loop has mutated
/// them so far, which is the behaviour this had before the buffer existed.
///
/// Static boxes are left out: `move_past_static_boxes` has dealt with them, and
/// one that the bullet slides on would hold it in place here.
pub fn ccd_sweep_body3d(
  bullet_idx : Int32,
  bodies : Array[RigidBody],
  vel : VelocityState3D,
  dt : Double,
) -> Double? {
  let bullet = bodies[bullet_idx]
  let displacement = @math3d.Vec3::new(
    vel.vx[bullet_idx] * dt,
    vel.vy[bullet_idx] * dt,
    vel.vz[bullet_idx] * dt,
  )
  let speed = displacement.length()
  let bullet_radius = match bullet.collider {
    SphereShape(radius=r, ..) => r
    AABBShape(half_extents=he, ..) | BoxShape(half_extents=he, ..) =>
      he.length()
  }
  if speed < bullet_radius * 0.5 {
    return None
  }
  let mut min_toi : Double? = None
  for i = 0; i < bodies.length(); i = i + 1 {
    if i == bullet_idx ||
      (
        bodies[i].body_type is Static &&
        !(bodies[i].collider is SphereShape(..))
      ) {
      // Not in its way.
    } else {
      let other = bodies[i]
      let other_vel = @math3d.Vec3::new(
        vel.vx[i] * dt,
        vel.vy[i] * dt,
        vel.vz[i] * dt,
      )
      let toi : Double? = match (bullet.collider, other.collider) {
        (
          SphereShape(offset=off_a, radius=r_a),
          SphereShape(offset=off_b, radius=r_b),
        ) =>
          sweep_sphere_sphere(
            bullet.position.add(off_a),
            displacement,
            r_a,
            other.position.add(off_b),
            other_vel,
            r_b,
          )
        (
          SphereShape(offset=off_a, radius=r_a),
          AABBShape(half_extents=he, offset=off_b),
        ) => {
          let center = other.position.add(off_b)
          sweep_sphere_aabb(
            bullet.position.add(off_a),
            displacement.sub(other_vel),
            r_a,
            center.sub(he),
            center.add(he),
          )
        }
        _ => None
      }
      match toi {
        Some(t) =>
          match min_toi {
            Some(prev) => if t < prev { min_toi = Some(t) }
            None => min_toi = Some(t)
          }
        None => ()
      }
    }
  }
  min_toi
}

///|
/// How many static boxes a body can run into within one substep. What is left
/// of its motion after the last of them is dropped.
let max_static_hits : Int32 = 4

///|
/// Carries a fast body through one substep and returns where it ends up, or
/// `None` if no static box is in its way. Slow motion is left to the contact
/// solver.
///
/// A box takes away only the motion into it, and the body goes on along its
/// surface, or away from it with restitution. Ending the substep at the box
/// instead would hold a body that slides on a floor in place for good: gravity
/// makes it hit the floor in every substep.
fn move_past_static_boxes(
  idx : Int32,
  bodies : Array[RigidBody],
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
  for hits in 0..<max_static_hits {
    guard sweep_static_boxes(body, bodies, displacement)
      is Some((toi, normal, restitution)) else {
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
