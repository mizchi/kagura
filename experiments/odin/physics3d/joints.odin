package physics3d

import "../math3d"
import common "../physics_common"

@(private)
Distance_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	r_a, r_b:       Vec3,
	row:            Row, // from A's anchor to B's
	rest_length:    f64,
	effective_mass: f64,
	rigid_mass:     f64, // `effective_mass` without the softness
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
	c.r_a = math3d.rotate(a.rotation, joint.local_anchor_a)
	c.r_b = math3d.rotate(b.rotation, joint.local_anchor_b)
	delta := b.position + c.r_b - (a.position + c.r_a)
	length := math3d.length(delta)
	c.row = make_row(c.r_a, c.r_b, delta * (1.0 / length) if length > 1.0e-8 else math3d.UNIT_X)
	c.rest_length = joint.rest_length
	c.soft = common.make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	k := inverse_effective_mass(a, b, c.row)
	c.effective_mass = common.inverse_or_zero(k + c.soft.gamma)
	c.rigid_mass = common.inverse_or_zero(k)
	return c, true
}

@(private)
solve_distance :: proc "contextless" (c: ^Distance_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	v_rel := math3d.dot(velocity_at(b, c.r_b) - velocity_at(a, c.r_a), c.row.axis)
	lambda: f64
	if use_bias {
		error := math3d.dot(b.position + c.r_b - (a.position + c.r_a), c.row.axis) - c.rest_length
		lambda = -(v_rel + c.soft.beta * error + c.soft.gamma * c.impulse) * c.effective_mass
	} else {
		lambda = -v_rel * c.rigid_mass
	}
	accumulated := c.impulse + lambda
	delta := accumulated - c.impulse
	c.impulse = accumulated
	if abs(delta) > 1.0e-15 {
		push := c.row.axis * delta
		a.velocity -= push * a.inv_mass
		a.angular_velocity -= c.row.turn_a * (delta * a.inv_inertia)
		b.velocity += push * b.inv_mass
		b.angular_velocity += c.row.turn_b * (delta * b.inv_inertia)
	}
}

// Holds two anchors together, as one row for each axis of the world.
@(private)
Ball_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	r_a, r_b:       Vec3,
	effective_mass: Vec3,
	rigid_mass:     Vec3, // `effective_mass` without the softness
	soft:           common.Softness,
	impulse:        Vec3,
}

@(private)
make_ball_constraint :: proc(w: ^World, joint: Ball_Joint, sub_dt: f64) -> (c: Ball_Constraint, ok: bool) {
	c.a = common.body_index_find(&w.body_index, w.bodies[:], joint.body_a_id) or_return
	c.b = common.body_index_find(&w.body_index, w.bodies[:], joint.body_b_id) or_return
	a, b := &w.bodies[c.a], &w.bodies[c.b]
	c.r_a = math3d.rotate(a.rotation, joint.local_anchor_a)
	c.r_b = math3d.rotate(b.rotation, joint.local_anchor_b)
	c.soft = common.make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	for axis, i in ([3]Vec3{math3d.UNIT_X, math3d.UNIT_Y, math3d.UNIT_Z}) {
		k := inverse_effective_mass(a, b, make_row(c.r_a, c.r_b, axis))
		c.effective_mass[i] = common.inverse_or_zero(k + c.soft.gamma)
		c.rigid_mass[i] = common.inverse_or_zero(k)
	}
	return c, true
}

@(private)
solve_ball :: proc "contextless" (c: ^Ball_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	v_rel := velocity_at(b, c.r_b) - velocity_at(a, c.r_a)
	lambda: Vec3
	if use_bias {
		error := b.position + c.r_b - (a.position + c.r_a)
		lambda = -(v_rel + c.soft.beta * error + c.soft.gamma * c.impulse) * c.effective_mass
	} else {
		lambda = -v_rel * c.rigid_mass
	}
	accumulated := c.impulse + lambda
	delta := accumulated - c.impulse
	c.impulse = accumulated
	if abs(delta.x) > 1.0e-15 || abs(delta.y) > 1.0e-15 || abs(delta.z) > 1.0e-15 {
		a.velocity -= delta * a.inv_mass
		a.angular_velocity -= math3d.cross(c.r_a, delta) * a.inv_inertia
		b.velocity += delta * b.inv_mass
		b.angular_velocity += math3d.cross(c.r_b, delta) * b.inv_inertia
	}
}
