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

// Holds two anchors together.
@(private)
Ball_Constraint :: struct {
	a, b:           i32, // indices into `World.bodies`
	anchor_a:       Vec3, // in the frame of A
	anchor_b:       Vec3,
	r_a, r_b:       Vec3,
	effective_mass: matrix[3, 3]f64,
	soft:           common.Softness,
	impulse:        Vec3,
}

@(private)
make_ball_constraint :: proc(w: ^World, joint: Ball_Joint, sub_dt: f64) -> (c: Ball_Constraint, ok: bool) {
	c.a = common.body_index_find(&w.body_index, w.bodies[:], joint.body_a_id) or_return
	c.b = common.body_index_find(&w.body_index, w.bodies[:], joint.body_b_id) or_return
	c.anchor_a, c.anchor_b = joint.local_anchor_a, joint.local_anchor_b
	c.soft = common.make_joint_softness(joint.hertz, joint.damping_ratio, sub_dt)
	turn_ball(&c, w.bodies[:])
	return c, true
}

// Brings the arms in line with the bodies, which turn on during a frame. A light body
// turns far in it, and pushing it along an old arm makes it swing ever faster.
@(private)
turn_ball :: proc(c: ^Ball_Constraint, bodies: []Rigid_Body) {
	a, b := &bodies[c.a], &bodies[c.b]
	c.r_a = math3d.rotate(a.rotation, c.anchor_a)
	c.r_b = math3d.rotate(b.rotation, c.anchor_b)
	c.effective_mass = point_mass(a, b, c.r_a, c.r_b, c.soft.gamma)
}

// The impulse that takes a unit of velocity away at an anchor which two bodies share. A
// push along x also turns the bodies, which moves the anchor along y and z, so the three
// rows have to be solved together: each on its own overshoots, and a light body on a long
// arm flies apart. Zero if the bodies cannot be moved in every direction.
@(private = "file")
point_mass :: proc "contextless" (a, b: ^Rigid_Body, r_a, r_b: Vec3, gamma: f64) -> matrix[3, 3]f64 {
	squares := r_a * r_a * a.inv_inertia + r_b * r_b * b.inv_inertia
	linear := a.inv_mass + b.inv_mass + gamma
	xx := linear + squares.y + squares.z
	yy := linear + squares.x + squares.z
	zz := linear + squares.x + squares.y
	xy := -(r_a.x * r_a.y * a.inv_inertia + r_b.x * r_b.y * b.inv_inertia)
	xz := -(r_a.x * r_a.z * a.inv_inertia + r_b.x * r_b.z * b.inv_inertia)
	yz := -(r_a.y * r_a.z * a.inv_inertia + r_b.y * r_b.z * b.inv_inertia)
	// The cofactors of the first row.
	c_xx := yy * zz - yz * yz
	c_xy := xz * yz - xy * zz
	c_xz := xy * yz - xz * yy
	det := xx * c_xx + xy * c_xy + xz * c_xz
	if !(det > 1.0e-12 * xx * yy * zz) {
		return {}
	}
	inv_det := 1.0 / det
	m_xy, m_xz := c_xy * inv_det, c_xz * inv_det
	m_yz := (xy * xz - xx * yz) * inv_det
	return {
		c_xx * inv_det, m_xy, m_xz,
		m_xy, (xx * zz - xz * xz) * inv_det, m_yz,
		m_xz, m_yz, (xx * yy - xy * xy) * inv_det,
	}
}

@(private)
solve_ball :: proc "contextless" (c: ^Ball_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	v_rel := velocity_at(b, c.r_b) - velocity_at(a, c.r_a)
	accumulated: Vec3
	if use_bias {
		error := b.position + c.r_b - (a.position + c.r_a)
		accumulated = c.impulse - c.effective_mass * (v_rel + c.soft.beta * error + c.soft.gamma * c.impulse)
	} else {
		accumulated = c.impulse - point_mass(a, b, c.r_a, c.r_b, 0.0) * v_rel
	}
	delta := accumulated - c.impulse
	c.impulse = accumulated
	if abs(delta.x) > 1.0e-15 || abs(delta.y) > 1.0e-15 || abs(delta.z) > 1.0e-15 {
		a.velocity -= delta * a.inv_mass
		a.angular_velocity -= math3d.cross(c.r_a, delta) * a.inv_inertia
		b.velocity += delta * b.inv_mass
		b.angular_velocity += math3d.cross(c.r_b, delta) * b.inv_inertia
	}
}
