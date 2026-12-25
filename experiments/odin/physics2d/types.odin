// Port of `core/physics2d`: 2D rigid bodies, contacts, joints and a TGS Soft solver.
//
// The arithmetic is the MoonBit version's, operation for operation and in the same
// order, so both produce the same bits (`../compare.mjs`). The data layout is not:
// bodies are mutable values in one array, and every per-frame array belongs to the
// `World` and is reused.
package physics2d

import "../vector"

Vec2 :: vector.Vec2

Body_Type :: enum u8 {
	Dynamic,
	Static,
	Kinematic,
}

Circle :: struct {
	offset: Vec2, // not rotated by the body's angle
	radius: f64,
}

// Axis-aligned whatever the body's angle.
Box :: struct {
	half_extents: Vec2,
	offset:       Vec2,
}

// Rotated, offset included, by the body's angle.
Oriented_Box :: struct {
	half_extents: Vec2,
	offset:       Vec2,
}

Collider :: union #no_nil {
	Circle,
	Box,
	Oriented_Box,
}

Rigid_Body :: struct {
	id:               i32,
	type:             Body_Type,
	is_sleeping:      bool,
	is_bullet:        bool, // swept against every other body, so it cannot tunnel
	position:         Vec2,
	velocity:         Vec2,
	force:            Vec2,
	angle:            f64,
	angular_velocity: f64,
	torque:           f64,
	inv_mass:         f64,
	inv_inertia:      f64,
	restitution:      f64,
	friction:         f64,
	linear_damping:   f64,
	angular_damping:  f64,
	sleep_timer:      f64, // seconds at rest
	collider:         Collider,
}

// `normal` points from body A to body B.
Contact :: struct {
	normal:      Vec2,
	penetration: f64,
	point:       Vec2,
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
	local_anchor_a, local_anchor_b: Vec2,
	rest_length:                    f64,
	hertz:                          f64,
	damping_ratio:                  f64,
}

Revolute_Joint :: struct {
	body_a_id, body_b_id:           i32,
	local_anchor_a, local_anchor_b: Vec2,
	hertz:                          f64,
	damping_ratio:                  f64,
}
