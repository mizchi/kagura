package physics2d

import "../vector"
import "core:math"

@(private)
SLOP :: 0.005

@(private)
MAX_ANGULAR_VELOCITY :: 20.0

// Below this closing speed there is no restitution, so resting contacts do not
// micro-bounce.
@(private)
RESTITUTION_VELOCITY_THRESHOLD :: 1.0

@(private)
Contact_Constraint :: struct {
	a, b:             i32, // indices into `World.bodies`
	normal:           Vec2,
	penetration:      f64,
	r_a, r_b:         Vec2,
	normal_mass:      f64,
	tangent_mass:     f64,
	soft:             Softness,
	restitution_bias: f64,
	normal_impulse:   f64, // accumulated; 0 or less, pushing A back along the normal
	tangent_impulse:  f64,
}

// A spring and damper folded into a constraint row (TGS Soft).
@(private)
Softness :: struct {
	gamma: f64,
	beta:  f64,
}

@(private)
make_softness :: proc(hertz, damping_ratio, sub_dt: f64) -> Softness {
	if hertz == 0.0 {
		return {} // no spring: a rigid row that leaves the position error alone
	}
	omega := 2.0 * math.PI * hertz
	gamma := 1.0 / (sub_dt * (2.0 * damping_ratio * omega + sub_dt * omega * omega))
	return {gamma, sub_dt * omega * omega * gamma}
}

// 1 / k, or 0 for a row nothing can move.
@(private)
inverse_or_zero :: #force_inline proc "contextless" (k: f64) -> f64 {
	return 1.0 / k if k > 1.0e-12 else 0.0
}

@(private)
clamp_angular :: #force_inline proc "contextless" (omega: f64) -> f64 {
	switch {
	case omega > MAX_ANGULAR_VELOCITY:
		return MAX_ANGULAR_VELOCITY
	case omega < -MAX_ANGULAR_VELOCITY:
		return -MAX_ANGULAR_VELOCITY
	}
	return omega
}

// How much an impulse along `axis` changes the relative velocity of the two anchors.
@(private)
inverse_effective_mass :: #force_inline proc "contextless" (a, b: ^Rigid_Body, r_a, r_b, axis: Vec2) -> f64 {
	cross_a, cross_b := vector.cross(r_a, axis), vector.cross(r_b, axis)
	return a.inv_mass + b.inv_mass + cross_a * cross_a * a.inv_inertia + cross_b * cross_b * b.inv_inertia
}

@(private)
velocity_at :: #force_inline proc "contextless" (body: ^Rigid_Body, r: Vec2) -> Vec2 {
	return body.velocity + vector.cross_scalar(body.angular_velocity, r)
}

@(private)
make_contact_constraint :: proc(
	a, b: ^Rigid_Body,
	index_a, index_b: i32,
	contact: Contact,
	soft: Softness,
) -> Contact_Constraint {
	r_a := contact.point - a.position
	r_b := contact.point - b.position
	n := contact.normal

	closing := vector.dot(velocity_at(a, r_a) - velocity_at(b, r_b), n)
	restitution := a.restitution if a.restitution < b.restitution else b.restitution
	return {
		a = index_a,
		b = index_b,
		normal = n,
		penetration = contact.penetration,
		r_a = r_a,
		r_b = r_b,
		normal_mass = inverse_or_zero(inverse_effective_mass(a, b, r_a, r_b, n) + soft.gamma),
		tangent_mass = inverse_or_zero(inverse_effective_mass(a, b, r_a, r_b, vector.perpendicular(n))),
		soft = soft,
		restitution_bias = restitution * closing if closing > RESTITUTION_VELOCITY_THRESHOLD else 0.0,
	}
}

// Push `impulse * axis` into A and take it from B.
@(private)
apply_contact_impulse :: #force_inline proc "contextless" (a, b: ^Rigid_Body, r_a, r_b, axis: Vec2, impulse: f64) {
	if !(abs(impulse) > 1.0e-15) { // not `<=`: this way NaN is skipped too
		return
	}
	// The grouping is the MoonBit solver's: (axis * j) * m, and left to right for the spin.
	push := axis * impulse
	a.velocity += push * a.inv_mass
	a.angular_velocity = clamp_angular(a.angular_velocity + vector.cross(r_a, axis) * impulse * a.inv_inertia)
	b.velocity -= push * b.inv_mass
	b.angular_velocity = clamp_angular(b.angular_velocity - vector.cross(r_b, axis) * impulse * b.inv_inertia)
}

// One pass over one contact. Without `use_bias` the contact is rigid: nothing pushes
// overlap out, and there is no softness or restitution.
@(private)
solve_contact :: proc "contextless" (c: ^Contact_Constraint, bodies: []Rigid_Body, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	n := c.normal

	v_n := vector.dot(velocity_at(a, c.r_a) - velocity_at(b, c.r_b), n)
	lambda: f64
	if use_bias {
		// More than 0 apart, less than 0 overlapping, from where the bodies are now.
		separation := vector.dot(b.position + c.r_b - (a.position + c.r_a), n) - c.penetration
		bias := -c.soft.beta * (separation + SLOP) if separation + SLOP < 0.0 else 0.0
		lambda = -(v_n + c.restitution_bias + bias + c.soft.gamma * c.normal_impulse) * c.normal_mass
	} else {
		lambda = -v_n * inverse_or_zero(inverse_effective_mass(a, b, c.r_a, c.r_b, n))
	}
	// Contacts only push.
	normal_impulse := c.normal_impulse + lambda
	if normal_impulse > 0.0 {
		normal_impulse = 0.0
	}
	apply_contact_impulse(a, b, c.r_a, c.r_b, n, normal_impulse - c.normal_impulse)
	c.normal_impulse = normal_impulse

	// Friction, from the velocities the normal impulse just changed.
	t := vector.perpendicular(n)
	v_t := vector.dot(velocity_at(a, c.r_a) - velocity_at(b, c.r_b), t)
	if !(abs(v_t) > 1.0e-8) {
		return
	}
	limit := abs(normal_impulse) * ((a.friction + b.friction) * 0.5)
	tangent_impulse := c.tangent_impulse + -v_t * c.tangent_mass
	if tangent_impulse > limit {
		tangent_impulse = limit
	} else if tangent_impulse < -limit {
		tangent_impulse = -limit
	}
	apply_contact_impulse(a, b, c.r_a, c.r_b, t, tangent_impulse - c.tangent_impulse)
	c.tangent_impulse = tangent_impulse
}
