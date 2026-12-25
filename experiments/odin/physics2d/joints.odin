package physics2d

import "../vector"
import "core:math"

// A rigid joint still has to close its position error, or it would drift apart. It does so
// at the rate of a joint with 60 hertz and a damping ratio of 2, the defaults of Box2D v3
// for rigid joints.
@(private = "file")
make_joint_softness :: proc(hertz, damping_ratio, sub_dt: f64) -> Softness {
	if hertz == 0.0 {
		omega := 2.0 * math.PI * f64(60.0)
		return {gamma = 0.0, beta = omega / (2.0 * 2.0 + sub_dt * omega)}
	}
	return make_softness(hertz, damping_ratio, sub_dt)
}

@(private)
Distance_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	r_a, r_b:       Vec2,
	axis:           Vec2, // from A's anchor to B's
	rest_length:    f64,
	effective_mass: f64,
	soft:           Softness,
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
	c.a = find_body_index(w, joint.body_a_id) or_return
	c.b = find_body_index(w, joint.body_b_id) or_return
	a, b := &w.bodies[c.a], &w.bodies[c.b]
	c.r_a = vector.rotate(joint.local_anchor_a, a.angle)
	c.r_b = vector.rotate(joint.local_anchor_b, b.angle)
	delta := b.position + c.r_b - (a.position + c.r_a)
	length := vector.length(delta)
	c.axis = delta * (1.0 / length) if length > 1.0e-8 else vector.UNIT_X
	c.rest_length = joint.rest_length
	c.soft = make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	c.effective_mass = inverse_or_zero(inverse_effective_mass(a, b, c.r_a, c.r_b, c.axis) + c.soft.gamma)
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
		lambda = -v_rel * inverse_or_zero(inverse_effective_mass(a, b, c.r_a, c.r_b, c.axis))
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

// Holds two anchors together, as one row for x and one for y.
@(private)
Revolute_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	r_a, r_b:       Vec2,
	effective_mass: Vec2,
	soft:           Softness,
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
	c.a = find_body_index(w, joint.body_a_id) or_return
	c.b = find_body_index(w, joint.body_b_id) or_return
	a, b := &w.bodies[c.a], &w.bodies[c.b]
	c.r_a = vector.rotate(joint.local_anchor_a, a.angle)
	c.r_b = vector.rotate(joint.local_anchor_b, b.angle)
	c.soft = make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	k := revolute_inverse_mass(a, b, c.r_a, c.r_b)
	c.effective_mass = {inverse_or_zero(k.x + c.soft.gamma), inverse_or_zero(k.y + c.soft.gamma)}
	return c, true
}

@(private = "file")
revolute_inverse_mass :: #force_inline proc "contextless" (a, b: ^Rigid_Body, r_a, r_b: Vec2) -> Vec2 {
	// The lever arm of a push along x is y, and the other way round. Only squares are used,
	// so the sign does not matter.
	arm_a, arm_b := r_a.yx, r_b.yx
	return a.inv_mass + b.inv_mass + arm_a * arm_a * a.inv_inertia + arm_b * arm_b * b.inv_inertia
}

@(private)
solve_revolute :: proc "contextless" (c: ^Revolute_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	v_rel := velocity_at(b, c.r_b) - velocity_at(a, c.r_a)
	lambda: Vec2
	if use_bias {
		error := b.position + c.r_b - (a.position + c.r_a)
		lambda = -(v_rel + c.soft.beta * error + c.soft.gamma * c.impulse) * c.effective_mass
	} else {
		k := revolute_inverse_mass(a, b, c.r_a, c.r_b)
		lambda = -v_rel * Vec2{inverse_or_zero(k.x), inverse_or_zero(k.y)}
	}
	accumulated := c.impulse + lambda
	delta := accumulated - c.impulse
	c.impulse = accumulated
	if abs(delta.x) > 1.0e-15 || abs(delta.y) > 1.0e-15 {
		a.velocity -= delta * a.inv_mass
		a.angular_velocity -= vector.cross(c.r_a, delta) * a.inv_inertia
		b.velocity += delta * b.inv_mass
		b.angular_velocity += vector.cross(c.r_b, delta) * b.inv_inertia
	}
}
