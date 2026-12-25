package physics2d

import common "../physics_common"
import "../vector"

@(private)
Distance_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	r_a, r_b:       Vec2,
	axis:           Vec2, // from A's anchor to B's
	rest_length:    f64,
	effective_mass: f64,
	soft:           common.Softness,
	impulse:        f64,
}

@(private)
make_distance_constraint :: proc(
	w: ^World,
	joint: Distance_Joint,
	sub_dt: f64,
) -> (
	c: Distance_Constraint,
	ok: bool,
) {
	c.a = common.body_index_find(&w.body_index, w.bodies[:], joint.body_a_id) or_return
	c.b = common.body_index_find(&w.body_index, w.bodies[:], joint.body_b_id) or_return
	a, b := &w.bodies[c.a], &w.bodies[c.b]
	c.r_a = vector.rotate(joint.local_anchor_a, a.angle)
	c.r_b = vector.rotate(joint.local_anchor_b, b.angle)
	delta := b.position + c.r_b - (a.position + c.r_a)
	length := vector.length(delta)
	c.axis = delta * (1.0 / length) if length > 1.0e-8 else vector.UNIT_X
	c.rest_length = joint.rest_length
	c.soft = common.make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	c.effective_mass = common.inverse_or_zero(inverse_effective_mass(a, b, c.r_a, c.r_b, c.axis) + c.soft.gamma)
	return c, true
}

@(private)
solve_distance :: proc "contextless" (c: ^Distance_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	v_rel := vector.dot(velocity_at(b, c.r_b) - velocity_at(a, c.r_a), c.axis)
	lambda: f64
	if use_bias {
		error := vector.dot(b.position + c.r_b - (a.position + c.r_a), c.axis) - c.rest_length
		lambda = -(v_rel + c.soft.beta * error + c.soft.gamma * c.impulse) * c.effective_mass
	} else {
		lambda = -v_rel * common.inverse_or_zero(inverse_effective_mass(a, b, c.r_a, c.r_b, c.axis))
	}
	accumulated := c.impulse + lambda
	delta := accumulated - c.impulse
	c.impulse = accumulated
	if abs(delta) > 1.0e-15 {
		push := c.axis * delta
		a.velocity -= push * a.inv_mass
		a.angular_velocity -= vector.cross(c.r_a, c.axis) * delta * a.inv_inertia
		b.velocity += push * b.inv_mass
		b.angular_velocity += vector.cross(c.r_b, c.axis) * delta * b.inv_inertia
	}
}

// Holds two anchors together.
@(private)
Revolute_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	anchor_a:       Vec2, // in the frame of A
	anchor_b:       Vec2,
	r_a, r_b:       Vec2,
	effective_mass: matrix[2, 2]f64,
	soft:           common.Softness,
	impulse:        Vec2,
}

@(private)
make_revolute_constraint :: proc(
	w: ^World,
	joint: Revolute_Joint,
	sub_dt: f64,
) -> (
	c: Revolute_Constraint,
	ok: bool,
) {
	c.a = common.body_index_find(&w.body_index, w.bodies[:], joint.body_a_id) or_return
	c.b = common.body_index_find(&w.body_index, w.bodies[:], joint.body_b_id) or_return
	c.anchor_a, c.anchor_b = joint.local_anchor_a, joint.local_anchor_b
	c.soft = common.make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	turn_revolute(&c, w.bodies[:])
	return c, true
}

// Brings the arms in line with the bodies, which turn on during a frame. A light body
// turns far in it, and pushing it along an old arm makes it swing ever faster.
@(private)
turn_revolute :: proc(c: ^Revolute_Constraint, bodies: []Rigid_Body) {
	a, b := &bodies[c.a], &bodies[c.b]
	c.r_a = vector.rotate(c.anchor_a, a.angle)
	c.r_b = vector.rotate(c.anchor_b, b.angle)
	c.effective_mass = point_mass(a, b, c.r_a, c.r_b, c.soft.gamma)
}

// The impulse that takes a unit of velocity away at an anchor which two bodies share. A
// push along x also turns the bodies, which moves the anchor along y, so the two rows
// have to be solved together: each on its own overshoots, and a light body on a long arm
// flies apart. Zero if the bodies cannot be moved in every direction.
@(private = "file")
point_mass :: proc "contextless" (a, b: ^Rigid_Body, r_a, r_b: Vec2, gamma: f64) -> matrix[2, 2]f64 {
	linear := a.inv_mass + b.inv_mass + gamma
	xx := linear + r_a.y * r_a.y * a.inv_inertia + r_b.y * r_b.y * b.inv_inertia
	yy := linear + r_a.x * r_a.x * a.inv_inertia + r_b.x * r_b.x * b.inv_inertia
	xy := -(r_a.x * r_a.y * a.inv_inertia + r_b.x * r_b.y * b.inv_inertia)
	det := xx * yy - xy * xy
	if !(det > 1.0e-12 * xx * yy) {
		return {}
	}
	inv_det := 1.0 / det
	return {
		yy * inv_det, -xy * inv_det,
		-xy * inv_det, xx * inv_det,
	}
}

@(private)
solve_revolute :: proc "contextless" (c: ^Revolute_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	v_rel := velocity_at(b, c.r_b) - velocity_at(a, c.r_a)
	accumulated: Vec2
	if use_bias {
		error := b.position + c.r_b - (a.position + c.r_a)
		accumulated = c.impulse - c.effective_mass * (v_rel + c.soft.beta * error + c.soft.gamma * c.impulse)
	} else {
		accumulated = c.impulse - point_mass(a, b, c.r_a, c.r_b, 0.0) * v_rel
	}
	delta := accumulated - c.impulse
	c.impulse = accumulated
	if abs(delta.x) > 1.0e-15 || abs(delta.y) > 1.0e-15 {
		a.velocity -= delta * a.inv_mass
		a.angular_velocity -= vector.cross(c.r_a, delta) * a.inv_inertia
		b.velocity += delta * b.inv_mass
		b.angular_velocity += vector.cross(c.r_b, delta) * b.inv_inertia
	}
}
