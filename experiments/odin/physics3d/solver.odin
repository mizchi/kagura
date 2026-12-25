package physics3d

import "../math3d"
import common "../physics_common"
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
	point:            i32, // which of the contacts of its pair this is, from 0
	penetration:      f64,
	r_a, r_b:         Vec3,
	normal:           Row,
	tangent:          Row, // the way A slides over B when the frame starts
	normal_mass:      f64,
	rigid_mass:       f64, // `normal_mass` without the softness
	tangent_mass:     f64,
	friction:         f64,
	soft:             common.Softness,
	restitution_bias: f64,
	normal_impulse:   f64, // accumulated; 0 or less, pushing A back along the normal
	tangent_impulse:  f64,
}

// A direction to push two bodies apart or together along, at one point of each.
@(private)
Row :: struct {
	axis:           Vec3,
	turn_a, turn_b: Vec3, // how a push turns each body: r x axis
	turns:          bool, // whether it turns either at all
}

@(private)
make_row :: #force_inline proc "contextless" (r_a, r_b, axis: Vec3) -> Row {
	turn_a, turn_b := math3d.cross(r_a, axis), math3d.cross(r_b, axis)
	return {axis, turn_a, turn_b, is_turning(turn_a) || is_turning(turn_b)}
}

@(private)
is_turning :: #force_inline proc "contextless" (v: Vec3) -> bool {
	return math3d.length_squared(v) > 1.0e-24
}

// How much an impulse along the row changes the relative velocity of the two points.
@(private)
inverse_effective_mass :: #force_inline proc "contextless" (a, b: ^Rigid_Body, row: Row) -> f64 {
	return(
		a.inv_mass + b.inv_mass +
		math3d.dot(row.turn_a, row.turn_a) * a.inv_inertia +
		math3d.dot(row.turn_b, row.turn_b) * b.inv_inertia \
	)
}

@(private)
velocity_at :: #force_inline proc "contextless" (body: ^Rigid_Body, r: Vec3) -> Vec3 {
	return body.velocity + math3d.cross(body.angular_velocity, r)
}

@(private)
clamp_angular :: #force_inline proc "contextless" (omega: Vec3) -> Vec3 {
	len_sq := math3d.length_squared(omega)
	if len_sq > MAX_ANGULAR_VELOCITY * MAX_ANGULAR_VELOCITY {
		return omega * (MAX_ANGULAR_VELOCITY / math.sqrt(len_sq))
	}
	return omega
}

@(private)
make_contact_constraint :: proc(
	a, b: ^Rigid_Body,
	index_a, index_b, point: i32,
	contact: Contact,
	soft: common.Softness,
) -> Contact_Constraint {
	r_a := contact.point - a.position
	r_b := contact.point - b.position
	n := contact.normal

	v_rel := relative_velocity(a, b, r_a, r_b, is_turning(a.angular_velocity) || is_turning(b.angular_velocity))
	closing := math3d.dot(v_rel, n)
	slide := v_rel - n * closing
	speed := math3d.length(slide)
	// Without sliding, any direction along the surface will do.
	t :=
		slide * (1.0 / speed) if speed > 1.0e-8 else math3d.normalize(math3d.cross(n, math3d.UNIT_X if abs(n.x) < 0.9 else math3d.UNIT_Y))

	normal, tangent := make_row(r_a, r_b, n), make_row(r_a, r_b, t)
	k := inverse_effective_mass(a, b, normal)
	restitution := a.restitution if a.restitution < b.restitution else b.restitution
	return {
		a = index_a,
		b = index_b,
		point = point,
		penetration = contact.penetration,
		r_a = r_a,
		r_b = r_b,
		normal = normal,
		tangent = tangent,
		normal_mass = common.inverse_or_zero(k + soft.gamma),
		rigid_mass = common.inverse_or_zero(k),
		tangent_mass = common.inverse_or_zero(inverse_effective_mass(a, b, tangent)),
		friction = (a.friction + b.friction) * 0.5,
		soft = soft,
		restitution_bias = restitution * closing if closing > RESTITUTION_VELOCITY_THRESHOLD else 0.0,
	}
}

// Of A at `r_a`, as seen from B at `r_b`. Without `turning` the bodies' spin is left out:
// it would add nothing but rounding.
@(private = "file")
relative_velocity :: #force_inline proc "contextless" (a, b: ^Rigid_Body, r_a, r_b: Vec3, turning: bool) -> Vec3 {
	if !turning {
		return a.velocity - b.velocity
	}
	return velocity_at(a, r_a) - velocity_at(b, r_b)
}

// Push `impulse` along the row into A and take it from B. False if it is too small to
// bother.
@(private = "file")
apply_contact_impulse :: #force_inline proc "contextless" (a, b: ^Rigid_Body, row: ^Row, impulse: f64) -> bool {
	if !(abs(impulse) > 1.0e-15) { // not `<=`: this way NaN is skipped too
		return false
	}
	// The grouping is the MoonBit solver's: (axis * j) * m, but turn * (j * i).
	push := row.axis * impulse
	a.velocity += push * a.inv_mass
	b.velocity -= push * b.inv_mass
	if row.turns {
		a.angular_velocity = clamp_angular(a.angular_velocity + row.turn_a * (impulse * a.inv_inertia))
		b.angular_velocity = clamp_angular(b.angular_velocity - row.turn_b * (impulse * b.inv_inertia))
	}
	return true
}

// One pass over one contact. Without `use_bias` the contact is rigid: nothing pushes
// overlap out, and there is no softness or restitution. `turned` is how far the shape of each
// body has turned since the contacts were found.
@(private)
solve_contact :: proc "contextless" (c: ^Contact_Constraint, bodies: []Rigid_Body, turned: []Vec3, use_bias: bool) {
	a, b := &bodies[c.a], &bodies[c.b]
	turning := is_turning(a.angular_velocity) || is_turning(b.angular_velocity)
	n := c.normal.axis

	v_n := math3d.dot(relative_velocity(a, b, c.r_a, c.r_b, c.normal.turns && turning), n)
	lambda: f64
	if use_bias {
		// More than 0 apart, less than 0 overlapping, from where the bodies are now.
		separation := math3d.dot(b.position + c.r_b - (a.position + c.r_a), n) - c.penetration
		if c.normal.turns { // a corner of a box moves with the turn of the box as well
			separation += math3d.dot(turned[c.b], c.normal.turn_b) - math3d.dot(turned[c.a], c.normal.turn_a)
		}
		bias := -c.soft.beta * (separation + SLOP) if separation + SLOP < 0.0 else 0.0
		lambda = -(v_n + c.restitution_bias + bias + c.soft.gamma * c.normal_impulse) * c.normal_mass
	} else {
		lambda = -v_n * c.rigid_mass
	}
	// Contacts only push.
	normal_impulse := c.normal_impulse + lambda
	if normal_impulse > 0.0 {
		normal_impulse = 0.0
	}
	if apply_contact_impulse(a, b, &c.normal, normal_impulse - c.normal_impulse) && c.normal.turns {
		turning ||= a.inv_inertia >= 1.0e-12 || b.inv_inertia >= 1.0e-12
	}
	c.normal_impulse = normal_impulse

	// Friction, from the velocities the normal impulse just changed.
	limit := -normal_impulse * c.friction
	if !(limit > 1.0e-15) {
		return
	}
	v_t := math3d.dot(relative_velocity(a, b, c.r_a, c.r_b, c.tangent.turns && turning), c.tangent.axis)
	tangent_impulse := c.tangent_impulse + -v_t * c.tangent_mass
	if tangent_impulse > limit {
		tangent_impulse = limit
	} else if tangent_impulse < -limit {
		tangent_impulse = -limit
	}
	apply_contact_impulse(a, b, &c.tangent, tangent_impulse - c.tangent_impulse)
	c.tangent_impulse = tangent_impulse
}
