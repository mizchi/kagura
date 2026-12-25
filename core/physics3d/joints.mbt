///|
let joint_pi3d : Double = 3.14159265358979323846

///|
/// The softness of a joint and the rate at which it closes its position error,
/// as `(gamma, bias_coefficient)`.
fn joint_softness3d(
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
    let omega = 2.0 * joint_pi3d * 60.0
    return (0.0, omega / (2.0 * 2.0 + sub_dt * omega))
  }
  let omega = 2.0 * joint_pi3d * hertz
  let gamma = 1.0 /
    (sub_dt * (2.0 * damping_ratio * omega + sub_dt * omega * omega))
  (gamma, sub_dt * omega * omega * gamma)
}

///|
fn rotate_by_quat(v : @math3d.Vec3, q : @math3d.Quaternion) -> @math3d.Vec3 {
  q.rotate_vec3(v)
}

// ============================================================
// Distance Joint (3D)
// ============================================================

///|
pub fn precompute_distance_joint3d(
  joint : DistanceJoint3D,
  bodies : Array[RigidBody],
  index : BodyIndex3D,
  sub_dt : Double,
) -> DistanceJointConstraint3D? {
  let idx_a = index.find(joint.body_a_id)
  let idx_b = index.find(joint.body_b_id)
  if idx_a < 0 || idx_b < 0 {
    return None
  }
  let a = bodies[idx_a]
  let b = bodies[idx_b]
  let r_a = rotate_by_quat(joint.local_anchor_a, a.rotation)
  let r_b = rotate_by_quat(joint.local_anchor_b, b.rotation)
  let world_a = a.position.add(r_a)
  let world_b = b.position.add(r_b)
  let delta = world_b.sub(world_a)
  let current_length = delta.length()
  let axis = if current_length > 1.0e-8 {
    delta.scale(1.0 / current_length)
  } else {
    @math3d.Vec3::unit_x()
  }
  // Effective mass along the axis
  let r_a_cross_n = r_a.cross(axis)
  let r_b_cross_n = r_b.cross(axis)
  let k = a.inv_mass +
    b.inv_mass +
    r_a_cross_n.dot(r_a_cross_n) * a.inv_inertia +
    r_b_cross_n.dot(r_b_cross_n) * b.inv_inertia
  // Soft constraint params
  let (gamma, beta) = joint_softness3d(joint.hertz, joint.damping_ratio, sub_dt)
  let effective_mass = if k + gamma > 1.0e-12 { 1.0 / (k + gamma) } else { 0.0 }
  let unbiased_effective_mass = if k > 1.0e-12 { 1.0 / k } else { 0.0 }
  Some({
    idx_a,
    idx_b,
    r_a,
    r_b,
    axis,
    rest_length: joint.rest_length,
    effective_mass,
    unbiased_effective_mass,
    gamma,
    bias_coefficient: beta,
    acc_impulse: 0.0,
  })
}

///|
/// Velocities come from `vel`, not from the bodies: the joints share the solve
/// pass with the contacts, so they have to share its working set. See
/// `velocity_state.mbt`.
pub fn solve_distance_joint3d(
  constraints : Array[DistanceJointConstraint3D],
  ci : Int32,
  bodies : Array[RigidBody],
  vel : VelocityState3D,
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
  let world_a = a.position.add(r_a)
  let world_b = b.position.add(r_b)
  let delta = world_b.sub(world_a)
  let current_length = delta.dot(axis)
  let error = current_length - c.rest_length
  let bias = if use_bias { c.bias_coefficient * error } else { 0.0 }
  // Relative velocity along axis
  let avx = vel.vx[ia]
  let avy = vel.vy[ia]
  let avz = vel.vz[ia]
  let awx = vel.wx[ia]
  let awy = vel.wy[ia]
  let awz = vel.wz[ia]
  let bvx = vel.vx[ib]
  let bvy = vel.vy[ib]
  let bvz = vel.vz[ib]
  let bwx = vel.wx[ib]
  let bwy = vel.wy[ib]
  let bwz = vel.wz[ib]
  let vax = avx + (awy * r_a.z - awz * r_a.y)
  let vay = avy + (awz * r_a.x - awx * r_a.z)
  let vaz = avz + (awx * r_a.y - awy * r_a.x)
  let vbx = bvx + (bwy * r_b.z - bwz * r_b.y)
  let vby = bvy + (bwz * r_b.x - bwx * r_b.z)
  let vbz = bvz + (bwx * r_b.y - bwy * r_b.x)
  let v_rel = (vbx - vax) * axis.x + (vby - vay) * axis.y + (vbz - vaz) * axis.z
  let lambda = if use_bias {
    -(v_rel + bias + c.gamma * c.acc_impulse) * c.effective_mass
  } else {
    -v_rel * c.unbiased_effective_mass
  }
  let new_acc = c.acc_impulse + lambda
  let delta_impulse = new_acc - c.acc_impulse
  if delta_impulse.abs() > 1.0e-15 {
    let ix = axis.x * delta_impulse
    let iy = axis.y * delta_impulse
    let iz = axis.z * delta_impulse
    let r_a_cross = r_a.cross(axis)
    let r_b_cross = r_b.cross(axis)
    let a_inv_mass = a.inv_mass
    let b_inv_mass = b.inv_mass
    let sa = delta_impulse * a.inv_inertia
    let sb = delta_impulse * b.inv_inertia
    vel.vx[ia] = avx - ix * a_inv_mass
    vel.vy[ia] = avy - iy * a_inv_mass
    vel.vz[ia] = avz - iz * a_inv_mass
    vel.wx[ia] = awx - r_a_cross.x * sa
    vel.wy[ia] = awy - r_a_cross.y * sa
    vel.wz[ia] = awz - r_a_cross.z * sa
    vel.vx[ib] = bvx + ix * b_inv_mass
    vel.vy[ib] = bvy + iy * b_inv_mass
    vel.vz[ib] = bvz + iz * b_inv_mass
    vel.wx[ib] = bwx + r_b_cross.x * sb
    vel.wy[ib] = bwy + r_b_cross.y * sb
    vel.wz[ib] = bwz + r_b_cross.z * sb
  }
  constraints[ci] = { ..c, acc_impulse: new_acc, }
}

// ============================================================
// Ball Joint (3D point-to-point, 3 rows: x, y, z)
// ============================================================

///|
/// A push along x at an anchor beside the center of mass also turns the body,
/// which moves the anchor along y and z. So the three rows are solved together:
/// each on its own overshoots, and a light body on a long arm flies apart.
fn point_mass3d(
  a : RigidBody,
  b : RigidBody,
  r_a : @math3d.Vec3,
  r_b : @math3d.Vec3,
  gamma : Double,
) -> PointMass3D {
  let ia = a.inv_inertia
  let ib = b.inv_inertia
  let xx = r_a.x * r_a.x * ia + r_b.x * r_b.x * ib
  let yy = r_a.y * r_a.y * ia + r_b.y * r_b.y * ib
  let zz = r_a.z * r_a.z * ia + r_b.z * r_b.z * ib
  let linear = a.inv_mass + b.inv_mass + gamma
  let k_xx = linear + yy + zz
  let k_yy = linear + xx + zz
  let k_zz = linear + xx + yy
  let k_xy = -(r_a.x * r_a.y * ia + r_b.x * r_b.y * ib)
  let k_xz = -(r_a.x * r_a.z * ia + r_b.x * r_b.z * ib)
  let k_yz = -(r_a.y * r_a.z * ia + r_b.y * r_b.z * ib)
  let c_xx = k_yy * k_zz - k_yz * k_yz
  let c_xy = k_xz * k_yz - k_xy * k_zz
  let c_xz = k_xy * k_yz - k_xz * k_yy
  let det = k_xx * c_xx + k_xy * c_xy + k_xz * c_xz
  if det > 1.0e-12 * k_xx * k_yy * k_zz {
    let inv_det = 1.0 / det
    {
      xx: c_xx * inv_det,
      xy: c_xy * inv_det,
      xz: c_xz * inv_det,
      yy: (k_xx * k_zz - k_xz * k_xz) * inv_det,
      yz: (k_xy * k_xz - k_xx * k_yz) * inv_det,
      zz: (k_xx * k_yy - k_xy * k_xy) * inv_det,
    }
  } else {
    // The bodies cannot be moved in every direction, as when both are static.
    { xx: 0.0, xy: 0.0, xz: 0.0, yy: 0.0, yz: 0.0, zz: 0.0, }
  }
}

///|
pub fn precompute_ball_joint3d(
  joint : BallJoint3D,
  bodies : Array[RigidBody],
  index : BodyIndex3D,
  sub_dt : Double,
) -> BallJointConstraint3D? {
  let idx_a = index.find(joint.body_a_id)
  let idx_b = index.find(joint.body_b_id)
  if idx_a < 0 || idx_b < 0 {
    return None
  }
  let a = bodies[idx_a]
  let b = bodies[idx_b]
  let r_a = rotate_by_quat(joint.local_anchor_a, a.rotation)
  let r_b = rotate_by_quat(joint.local_anchor_b, b.rotation)
  // Soft constraint params
  let (gamma, beta) = joint_softness3d(joint.hertz, joint.damping_ratio, sub_dt)
  Some({
    idx_a,
    idx_b,
    local_anchor_a: joint.local_anchor_a,
    local_anchor_b: joint.local_anchor_b,
    r_a,
    r_b,
    effective_mass: point_mass3d(a, b, r_a, r_b, gamma),
    gamma,
    bias_coefficient: beta,
    acc_impulse_x: 0.0,
    acc_impulse_y: 0.0,
    acc_impulse_z: 0.0,
  })
}

///|
/// Turns the arms of the constraint with its bodies, which have moved on since
/// it was made. A light body turns far within a frame, and pushing it along the
/// arm that it had at the start of the frame makes it swing ever faster.
fn turn_ball_joint3d(
  c : BallJointConstraint3D,
  bodies : Array[RigidBody],
) -> BallJointConstraint3D {
  let a = bodies[c.idx_a]
  let b = bodies[c.idx_b]
  let r_a = rotate_by_quat(c.local_anchor_a, a.rotation)
  let r_b = rotate_by_quat(c.local_anchor_b, b.rotation)
  { ..c, r_a, r_b, effective_mass: point_mass3d(a, b, r_a, r_b, c.gamma), }
}

///|
/// See `solve_distance_joint3d` for why velocities come from `vel`.
pub fn solve_ball_joint3d(
  constraints : Array[BallJointConstraint3D],
  ci : Int32,
  bodies : Array[RigidBody],
  vel : VelocityState3D,
  use_bias : Bool,
) -> Unit {
  let c = constraints[ci]
  let ia = c.idx_a
  let ib = c.idx_b
  let a = bodies[ia]
  let b = bodies[ib]
  let r_a = c.r_a
  let r_b = c.r_b
  let error = b.position.add(r_b).sub(a.position.add(r_a))
  let avx = vel.vx[ia]
  let avy = vel.vy[ia]
  let avz = vel.vz[ia]
  let awx = vel.wx[ia]
  let awy = vel.wy[ia]
  let awz = vel.wz[ia]
  let bvx = vel.vx[ib]
  let bvy = vel.vy[ib]
  let bvz = vel.vz[ib]
  let bwx = vel.wx[ib]
  let bwy = vel.wy[ib]
  let bwz = vel.wz[ib]
  let vax = avx + (awy * r_a.z - awz * r_a.y)
  let vay = avy + (awz * r_a.x - awx * r_a.z)
  let vaz = avz + (awx * r_a.y - awy * r_a.x)
  let vbx = bvx + (bwy * r_b.z - bwz * r_b.y)
  let vby = bvy + (bwz * r_b.x - bwx * r_b.z)
  let vbz = bvz + (bwx * r_b.y - bwy * r_b.x)
  let v_rel_x = vbx - vax
  let v_rel_y = vby - vay
  let v_rel_z = vbz - vaz
  let (px, py, pz, mass) = if use_bias {
    (
      v_rel_x + c.bias_coefficient * error.x + c.gamma * c.acc_impulse_x,
      v_rel_y + c.bias_coefficient * error.y + c.gamma * c.acc_impulse_y,
      v_rel_z + c.bias_coefficient * error.z + c.gamma * c.acc_impulse_z,
      c.effective_mass,
    )
  } else {
    // Rigid effective mass on the relax path, which is off by default, so it is
    // not stored.
    (v_rel_x, v_rel_y, v_rel_z, point_mass3d(a, b, r_a, r_b, 0.0))
  }
  let new_ax = c.acc_impulse_x - (mass.xx * px + mass.xy * py + mass.xz * pz)
  let dx = new_ax - c.acc_impulse_x
  let new_ay = c.acc_impulse_y - (mass.xy * px + mass.yy * py + mass.yz * pz)
  let dy = new_ay - c.acc_impulse_y
  let new_az = c.acc_impulse_z - (mass.xz * px + mass.yz * py + mass.zz * pz)
  let dz = new_az - c.acc_impulse_z
  if dx.abs() > 1.0e-15 || dy.abs() > 1.0e-15 || dz.abs() > 1.0e-15 {
    let impulse = @math3d.Vec3::new(dx, dy, dz)
    let angular_a = r_a.cross(impulse)
    let angular_b = r_b.cross(impulse)
    let a_inv_mass = a.inv_mass
    let b_inv_mass = b.inv_mass
    let a_inv_inertia = a.inv_inertia
    let b_inv_inertia = b.inv_inertia
    vel.vx[ia] = avx - dx * a_inv_mass
    vel.vy[ia] = avy - dy * a_inv_mass
    vel.vz[ia] = avz - dz * a_inv_mass
    vel.wx[ia] = awx - angular_a.x * a_inv_inertia
    vel.wy[ia] = awy - angular_a.y * a_inv_inertia
    vel.wz[ia] = awz - angular_a.z * a_inv_inertia
    vel.vx[ib] = bvx + dx * b_inv_mass
    vel.vy[ib] = bvy + dy * b_inv_mass
    vel.vz[ib] = bvz + dz * b_inv_mass
    vel.wx[ib] = bwx + angular_b.x * b_inv_inertia
    vel.wy[ib] = bwy + angular_b.y * b_inv_inertia
    vel.wz[ib] = bwz + angular_b.z * b_inv_inertia
  }
  constraints[ci] = {
    ..c,
    acc_impulse_x: new_ax,
    acc_impulse_y: new_ay,
    acc_impulse_z: new_az,
  }
}
