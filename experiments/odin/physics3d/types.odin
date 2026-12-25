// Port of `core/physics3d`: 3D rigid bodies, contacts, joints and a TGS Soft solver.
//
// As in `../physics2d`, the arithmetic is the MoonBit version's, operation for operation
// and in the same order, and the data layout is not.
package physics3d

import "../math3d"

Vec3 :: math3d.Vec3
Quaternion :: math3d.Quaternion

Body_Type :: enum u8 {
	Dynamic,
	Static,
	Kinematic,
}

Sphere :: struct {
	offset: Vec3, // not rotated with the body
	radius: f64,
}

// Keeps the axes of the world, whatever the body's rotation, and never starts to turn.
// `AABBShape` in MoonBit.
Aligned_Box :: struct {
	half_extents: Vec3,
	offset:       Vec3,
}

// Rotated, offset included, with the body. `BoxShape` in MoonBit.
Oriented_Box :: struct {
	half_extents: Vec3,
	offset:       Vec3,
}

Collider :: union #no_nil {
	Sphere,
	Aligned_Box,
	Oriented_Box,
}

Rigid_Body :: struct {
	id:               i32,
	type:             Body_Type,
	is_sleeping:      bool,
	is_bullet:        bool, // swept against every other body, so it cannot tunnel
	position:         Vec3,
	velocity:         Vec3,
	force:            Vec3,
	rotation:         Quaternion,
	angular_velocity: Vec3, // radians per second around the axes of the world, not the body's
	torque:           Vec3,
	inv_mass:         f64,
	inv_inertia:      f64, // the same around every axis
	restitution:      f64,
	friction:         f64,
	linear_damping:   f64,
	angular_damping:  f64,
	sleep_timer:      f64, // seconds at rest
	collider:         Collider,
}

// `normal` points from body A to body B.
Contact :: struct {
	normal:      Vec3,
	penetration: f64,
	point:       Vec3,
}

Solver_Config :: struct {
	substeps:              i32,
	velocity_iterations:   i32, // per substep
	// Stiffness of the contacts. At 0 they are rigid: they stop bodies from moving further
	// in, but do not push overlap out.
	contact_hertz:         f64,
	contact_damping_ratio: f64, // 1 is critically damped
	// Extra rigid passes per substep, after positions integrate. They take back out the
	// velocity the biased pass put in to push overlaps apart. Off by default.
	relax_iterations:      i32,
}

DEFAULT_SOLVER_CONFIG :: Solver_Config {
	substeps              = 4,
	velocity_iterations   = 1,
	contact_hertz         = 30.0,
	contact_damping_ratio = 1.0,
	relax_iterations      = 0,
}

// Anchors are in each body's local space. Both ends must name bodies in the world;
// otherwise the joint does nothing. At 0 `hertz` it is rigid, and `damping_ratio` is not
// used.
Distance_Joint :: struct {
	body_a_id, body_b_id:           i32,
	local_anchor_a, local_anchor_b: Vec3,
	rest_length:                    f64,
	hertz:                          f64,
	damping_ratio:                  f64,
}

// Holds two anchors together and leaves the bodies free to turn.
Ball_Joint :: struct {
	body_a_id, body_b_id:           i32,
	local_anchor_a, local_anchor_b: Vec3,
	hertz:                          f64,
	damping_ratio:                  f64,
}
