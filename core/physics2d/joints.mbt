///|
let joint_pi : Double = 3.14159265358979323846

///|
/// The softness of a joint and the rate at which it closes its position error,
/// as `(gamma, bias_coefficient)`.
fn joint_softness(
  hertz : Double,
  damping_ratio : Double,
  sub_dt : Double,
) -> (Double, Double) {
  if hertz == 0.0 {
    // A rigid joint: no softness, whatever the masses. It still has to close the
    // position error, or it would drift apart. The rate is the one of a joint
    // with 60 hertz and a damping ratio of 2, the defaults of Box2D v3 for rigid
    // joints. Closing half of the error or more in each substep made rotating
    // bodies blow up.
    let omega = 2.0 * joint_pi * 60.0
    return (0.0, omega / (2.0 * 2.0 + sub_dt * omega))
  }
  let omega = 2.0 * joint_pi * hertz
  let gamma = 1.0 /
    (sub_dt * (2.0 * damping_ratio * omega + sub_dt * omega * omega))
  (gamma, sub_dt * omega * omega * gamma)
}

// ============================================================
// Distance Joint
// ============================================================

///|
fn rotate_vec2(v : @vector.Vec2, angle : Double) -> @vector.Vec2 {
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  @vector.Vec2::new(v.x * c - v.y * s, v.x * s + v.y * c)
}

///|
pub fn precompute_distance_joint(
  joint : DistanceJoint2D,
  bodies : Array[RigidBody2D],
  index : BodyIndex2D,
  sub_dt : Double,
) -> DistanceJointConstraint2D? {
  let idx_a = index.find(joint.body_a_id)
  let idx_b = index.find(joint.body_b_id)
  if idx_a < 0 || idx_b < 0 {
    return None
  }
  let a = bodies[idx_a]
  let b = bodies[idx_b]
  // Rotate local anchors to world space
  let r_a = rotate_vec2(joint.local_anchor_a, a.angle)
  let r_b = rotate_vec2(joint.local_anchor_b, b.angle)
  let world_a = a.position.add(r_a)
  let world_b = b.position.add(r_b)
  let delta = world_b.sub(world_a)
  let current_length = delta.length()
  let axis = if current_length > 1.0e-8 {
    delta.scale(1.0 / current_length)
  } else {
    @vector.Vec2::new(1.0, 0.0)
  }
  // Effective mass along the axis
  let r_a_cross_n = r_a.x * axis.y - r_a.y * axis.x
  let r_b_cross_n = r_b.x * axis.y - r_b.y * axis.x
  let k = a.inv_mass +
    b.inv_mass +
    r_a_cross_n * r_a_cross_n * a.inv_inertia +
    r_b_cross_n * r_b_cross_n * b.inv_inertia
  // Soft constraint params
  let (gamma, beta) = joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
  let effective_mass = if k + gamma > 1.0e-12 { 1.0 / (k + gamma) } else { 0.0 }
  Some({
    idx_a,
    idx_b,
    r_a,
    r_b,
    axis,
    rest_length: joint.rest_length,
    effective_mass,
    gamma,
    bias_coefficient: beta,
    acc_impulse: 0.0,
  })
}

///|
/// Velocities come from `vel`, not the bodies: the joints share the solve pass
/// with the contacts, so they share its working set. See `velocity_state.mbt`.
pub fn solve_distance_joint(
  constraints : Array[DistanceJointConstraint2D],
  ci : Int32,
  bodies : Array[RigidBody2D],
  vel : VelocityState2D,
  use_bias : Bool,
) -> Unit {
  let c = constraints[ci]
  let ia = c.idx_a
  let ib = c.idx_b
  let a = bodies[ia]
  let b = bodies[ib]
  let r_a = c.r_a
  let r_b = c.r_b
  let axis = c.axis
  // Recompute current separation
  let world_a = a.position.add(r_a)
  let world_b = b.position.add(r_b)
  let delta = world_b.sub(world_a)
  let current_length = delta.dot(axis)
  let error = current_length - c.rest_length
  let bias = if use_bias { c.bias_coefficient * error } else { 0.0 }
  // Relative velocity along axis
  let avx = vel.vx[ia]
  let avy = vel.vy[ia]
  let aw = vel.w[ia]
  let bvx = vel.vx[ib]
  let bvy = vel.vy[ib]
  let bw = vel.w[ib]
  let vax = avx + -r_a.y * aw
  let vay = avy + r_a.x * aw
  let vbx = bvx + -r_b.y * bw
  let vby = bvy + r_b.x * bw
  let v_rel = (vbx - vax) * axis.x + (vby - vay) * axis.y
  let lambda = if use_bias {
    -(v_rel + bias + c.gamma * c.acc_impulse) * c.effective_mass
  } else {
    // Rigid effective mass, recomputed rather than stored -- see the same branch
    // in `solve_constraint2d` for why. Same expression the precompute uses.
    let r_a_cross_n = r_a.x * axis.y - r_a.y * axis.x
    let r_b_cross_n = r_b.x * axis.y - r_b.y * axis.x
    let k = a.inv_mass +
      b.inv_mass +
      r_a_cross_n * r_a_cross_n * a.inv_inertia +
      r_b_cross_n * r_b_cross_n * b.inv_inertia
    if k > 1.0e-12 {
      -v_rel * (1.0 / k)
    } else {
      0.0
    }
  }
  let new_acc = c.acc_impulse + lambda
  let delta_impulse = new_acc - c.acc_impulse
  if delta_impulse.abs() > 1.0e-15 {
    let ix = axis.x * delta_impulse
    let iy = axis.y * delta_impulse
    let r_a_cross = r_a.x * axis.y - r_a.y * axis.x
    let r_b_cross = r_b.x * axis.y - r_b.y * axis.x
    let a_inv_mass = a.inv_mass
    let b_inv_mass = b.inv_mass
    vel.vx[ia] = avx - ix * a_inv_mass
    vel.vy[ia] = avy - iy * a_inv_mass
    vel.w[ia] = aw - r_a_cross * delta_impulse * a.inv_inertia
    vel.vx[ib] = bvx + ix * b_inv_mass
    vel.vy[ib] = bvy + iy * b_inv_mass
    vel.w[ib] = bw + r_b_cross * delta_impulse * b.inv_inertia
  }
  constraints[ci] = { ..c, acc_impulse: new_acc, }
}

// ============================================================
// Revolute Joint (point-to-point constraint, 2 rows: x and y)
// ============================================================

///|
/// A push along x at an anchor beside the center of mass also turns the body,
/// which moves the anchor along y. So the two rows are solved together: each on
/// its own overshoots, and a light body on a long arm flies apart.
fn point_mass2d(
  a : RigidBody2D,
  b : RigidBody2D,
  r_a : @vector.Vec2,
  r_b : @vector.Vec2,
  gamma : Double,
) -> PointMass2D {
  let ia = a.inv_inertia
  let ib = b.inv_inertia
  let linear = a.inv_mass + b.inv_mass + gamma
  let k_xx = linear + r_a.y * r_a.y * ia + r_b.y * r_b.y * ib
  let k_yy = linear + r_a.x * r_a.x * ia + r_b.x * r_b.x * ib
  let k_xy = -(r_a.x * r_a.y * ia + r_b.x * r_b.y * ib)
  let det = k_xx * k_yy - k_xy * k_xy
  if det > 1.0e-12 * k_xx * k_yy {
    let inv_det = 1.0 / det
    { xx: k_yy * inv_det, xy: -k_xy * inv_det, yy: k_xx * inv_det, }
  } else {
    // The bodies cannot be moved in every direction, as when both are static.
    { xx: 0.0, xy: 0.0, yy: 0.0, }
  }
}

///|
pub fn precompute_revolute_joint(
  joint : RevoluteJoint2D,
  bodies : Array[RigidBody2D],
  index : BodyIndex2D,
  sub_dt : Double,
) -> RevoluteJointConstraint2D? {
  let idx_a = index.find(joint.body_a_id)
  let idx_b = index.find(joint.body_b_id)
  if idx_a < 0 || idx_b < 0 {
    return None
  }
  let a = bodies[idx_a]
  let b = bodies[idx_b]
  let r_a = rotate_vec2(joint.local_anchor_a, a.angle)
  let r_b = rotate_vec2(joint.local_anchor_b, b.angle)
  // Soft constraint params
  let (gamma, beta) = joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
  Some({
    idx_a,
    idx_b,
    local_anchor_a: joint.local_anchor_a,
    local_anchor_b: joint.local_anchor_b,
    r_a,
    r_b,
    effective_mass: point_mass2d(a, b, r_a, r_b, gamma),
    gamma,
    bias_coefficient: beta,
    acc_impulse_x: 0.0,
    acc_impulse_y: 0.0,
  })
}

///|
/// Turns the arms of the constraint with its bodies, which have moved on since
/// it was made. A light body turns far within a frame, and pushing it along the
/// arm that it had at the start of the frame makes it swing ever faster.
fn turn_revolute_joint(
  c : RevoluteJointConstraint2D,
  bodies : Array[RigidBody2D],
) -> RevoluteJointConstraint2D {
  let a = bodies[c.idx_a]
  let b = bodies[c.idx_b]
  let r_a = rotate_vec2(c.local_anchor_a, a.angle)
  let r_b = rotate_vec2(c.local_anchor_b, b.angle)
  { ..c, r_a, r_b, effective_mass: point_mass2d(a, b, r_a, r_b, c.gamma), }
}

///|
/// See `solve_distance_joint` for why velocities come from `vel`.
pub fn solve_revolute_joint(
  constraints : Array[RevoluteJointConstraint2D],
  ci : Int32,
  bodies : Array[RigidBody2D],
  vel : VelocityState2D,
  use_bias : Bool,
) -> Unit {
  let c = constraints[ci]
  let ia = c.idx_a
  let ib = c.idx_b
  let a = bodies[ia]
  let b = bodies[ib]
  let r_a = c.r_a
  let r_b = c.r_b
  // Position error
  let world_a = a.position.add(r_a)
  let world_b = b.position.add(r_b)
  let error = world_b.sub(world_a)
  // Relative velocity at anchor
  let avx = vel.vx[ia]
  let avy = vel.vy[ia]
  let aw = vel.w[ia]
  let bvx = vel.vx[ib]
  let bvy = vel.vy[ib]
  let bw = vel.w[ib]
  let vax = avx + -r_a.y * aw
  let vay = avy + r_a.x * aw
  let vbx = bvx + -r_b.y * bw
  let vby = bvy + r_b.x * bw
  let v_rel_x = vbx - vax
  let v_rel_y = vby - vay
  let (px, py, mass) = if use_bias {
    (
      v_rel_x + c.bias_coefficient * error.x + c.gamma * c.acc_impulse_x,
      v_rel_y + c.bias_coefficient * error.y + c.gamma * c.acc_impulse_y,
      c.effective_mass,
    )
  } else {
    // Rigid effective mass on the relax path, recomputed rather than stored --
    // see `solve_constraint2d`.
    (v_rel_x, v_rel_y, point_mass2d(a, b, r_a, r_b, 0.0))
  }
  let new_acc_x = c.acc_impulse_x - (mass.xx * px + mass.xy * py)
  let delta_x = new_acc_x - c.acc_impulse_x
  let new_acc_y = c.acc_impulse_y - (mass.xy * px + mass.yy * py)
  let delta_y = new_acc_y - c.acc_impulse_y
  if delta_x.abs() > 1.0e-15 || delta_y.abs() > 1.0e-15 {
    // Cross products for angular impulse
    let angular_a = r_a.x * delta_y - r_a.y * delta_x
    let angular_b = r_b.x * delta_y - r_b.y * delta_x
    let a_inv_mass = a.inv_mass
    let b_inv_mass = b.inv_mass
    vel.vx[ia] = avx - delta_x * a_inv_mass
    vel.vy[ia] = avy - delta_y * a_inv_mass
    vel.w[ia] = aw - angular_a * a.inv_inertia
    vel.vx[ib] = bvx + delta_x * b_inv_mass
    vel.vy[ib] = bvy + delta_y * b_inv_mass
    vel.w[ib] = bw + angular_b * b.inv_inertia
  }
  constraints[ci] = { ..c, acc_impulse_x: new_acc_x, acc_impulse_y: new_acc_y, }
}
