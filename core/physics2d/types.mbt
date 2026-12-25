///|
#derive(Debug)
pub(all) enum BodyType2D {
  Dynamic
  Static
  Kinematic
}

///|
pub impl Show for BodyType2D with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub(all) enum ColliderShape2D {
  CircleShape(@vector.Vec2, Double)
  AABBShape2D(@vector.Vec2, @vector.Vec2)
  OBBShape2D(@vector.Vec2, @vector.Vec2) // (half_extents, offset) rotated by body.angle
}

///|
pub impl Show for ColliderShape2D with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub(all) struct RigidBody2D {
  id : Int32
  body_type : BodyType2D
  position : @vector.Vec2
  velocity : @vector.Vec2
  force : @vector.Vec2
  angle : Double
  angular_velocity : Double
  torque : Double
  mass : Double
  inv_mass : Double
  restitution : Double
  friction : Double
  inv_inertia : Double
  angular_damping : Double
  linear_damping : Double
  collider : ColliderShape2D
  is_sleeping : Bool
  sleep_timer : Double // seconds at rest
  is_bullet : Bool // enable CCD for this body
}

///|
pub impl Show for RigidBody2D with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
#derive(Debug)
pub(all) struct Contact2D {
  body_a_id : Int32
  body_b_id : Int32
  normal : @vector.Vec2
  penetration : Double
  contact_point : @vector.Vec2
}

///|
pub impl Show for Contact2D with fn output(self, logger) {
  logger.write_object(Repr(self))
}

///|
pub(all) struct SolverConfig2D {
  substeps : Int32 // default 4
  velocity_iterations : Int32 // default 1 per substep
  /// Stiffness of the contacts, 30 by default. At 0 they are rigid: they stop
  /// bodies from moving further in, but do not push overlap out.
  contact_hertz : Double
  contact_damping_ratio : Double // default 1.0 (critically damped)
  /// Extra rigid passes per substep, after positions integrate. Off by default.
  ///
  /// The biased pass injects velocity to push overlap out and leaves it in the
  /// bodies; solving the same constraints with no bias, no softness and no
  /// restitution takes it back out. This is the relaxation half of Box2D v3's
  /// Soft Step. Measured in 3D, it halves residual motion on a settled pile and
  /// costs a whole extra solve pass per substep -- and it does not by itself make
  /// a pile sleep. Hence the default of 0, which is also what keeps the shipped
  /// path bit-identical.
  relax_iterations : Int32
}

///|
pub fn SolverConfig2D::default() -> SolverConfig2D {
  {
    substeps: 4,
    velocity_iterations: 1,
    contact_hertz: 30.0,
    contact_damping_ratio: 1.0,
    relax_iterations: 0,
  }
}

///|
pub(all) struct ContactConstraint2D {
  idx_a : Int32
  idx_b : Int32
  contact : Contact2D
  r_a : @vector.Vec2
  r_b : @vector.Vec2
  normal_mass : Double
  tangent_mass : Double
  gamma : Double
  bias_coefficient : Double // beta = sub_dt * omega^2 * gamma
  restitution_bias : Double
  mut acc_jn : Double
  mut acc_jt : Double
}

///|
pub(all) struct DistanceJoint2D {
  body_a_id : Int32
  body_b_id : Int32
  local_anchor_a : @vector.Vec2 // anchor in body A local space
  local_anchor_b : @vector.Vec2 // anchor in body B local space
  rest_length : Double
  /// Stiffness of the joint. At 0 it is rigid, and `damping_ratio` is not used.
  hertz : Double
  damping_ratio : Double
}

///|
pub(all) struct DistanceJointConstraint2D {
  idx_a : Int32
  idx_b : Int32
  r_a : @vector.Vec2
  r_b : @vector.Vec2
  axis : @vector.Vec2 // normalized direction from A anchor to B anchor
  rest_length : Double
  effective_mass : Double
  gamma : Double
  bias_coefficient : Double
  mut acc_impulse : Double
}

///|
pub(all) struct RevoluteJoint2D {
  body_a_id : Int32
  body_b_id : Int32
  local_anchor_a : @vector.Vec2
  local_anchor_b : @vector.Vec2
  /// Stiffness of the joint. At 0 it is rigid, and `damping_ratio` is not used.
  hertz : Double
  damping_ratio : Double
}

///|
/// The impulse that takes a unit of velocity away at a point which two bodies
/// share, as a symmetric matrix.
pub(all) struct PointMass2D {
  xx : Double
  xy : Double
  yy : Double
}

///|
pub(all) struct RevoluteJointConstraint2D {
  idx_a : Int32
  idx_b : Int32
  local_anchor_a : @vector.Vec2
  local_anchor_b : @vector.Vec2
  r_a : @vector.Vec2
  r_b : @vector.Vec2
  effective_mass : PointMass2D
  gamma : Double
  bias_coefficient : Double
  mut acc_impulse_x : Double
  mut acc_impulse_y : Double
}

///|
pub(all) struct PhysicsWorld2D {
  bodies : Array[RigidBody2D]
  gravity : @vector.Vec2
  broadphase : SpatialHashGrid2D
  solver_config : SolverConfig2D
  contact_cache : ContactCache2D
  /// The solve pass's velocity working set, pooled here so a steady body count
  /// allocates nothing per frame. Only `phase_solve_velocities` touches it.
  velocity_state : VelocityState2D
  /// Body id -> index into `bodies`, so `get_body` and the joint precomputes do
  /// not scan. See `body_index.mbt`.
  body_index : BodyIndex2D
  joints_distance : Array[DistanceJoint2D]
  joints_revolute : Array[RevoluteJoint2D]
  /// The gravity of the last step. A body at rest under another gravity is not
  /// at rest, so a change wakes everything.
  mut last_gravity : @vector.Vec2
}

///|
pub extend BodyType2D with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend BodyType2D with Show::{to_string, output}

///|
pub extend ColliderShape2D with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend ColliderShape2D with Show::{to_string, output}

///|
pub extend RigidBody2D with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend RigidBody2D with Show::{to_string, output}

///|
pub extend Contact2D with @moonbitlang/core/debug.Debug::{to_repr}

///|
pub extend Contact2D with Show::{to_string, output}
