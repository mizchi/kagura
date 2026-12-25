package physics2d

import common "../physics_common"
import "../vector"

@(private)
inverse_inertia :: proc(collider: Collider, mass: f64) -> f64 {
	if mass < 1.0e-12 {
		return 0.0
	}
	inertia: f64
	switch s in collider {
	case Circle:
		inertia = 0.5 * mass * s.radius * s.radius
	case Box:
		inertia = mass / 3.0 * vector.length_squared(s.half_extents)
	case Oriented_Box:
		inertia = mass / 3.0 * vector.length_squared(s.half_extents)
	}
	return 0.0 if inertia < 1.0e-12 else 1.0 / inertia
}

// The rest of a body's properties are plain fields: set them on the result before
// `add_body`.
make_dynamic :: proc(id: i32, position: Vec2, mass: f64, collider: Collider) -> Rigid_Body {
	return {
		id = id,
		type = .Dynamic,
		position = position,
		inv_mass = 1.0 / mass,
		inv_inertia = inverse_inertia(collider, mass),
		restitution = 0.5,
		friction = 0.3,
		linear_damping = 0.01,
		angular_damping = 0.05,
		collider = collider,
	}
}

make_static :: proc(id: i32, position: Vec2, collider: Collider) -> Rigid_Body {
	return {
		id = id,
		type = .Static,
		position = position,
		restitution = 0.5,
		friction = 0.3,
		collider = collider,
	}
}

// Like a static body, but its `velocity` reaches whatever touches it. The world does
// not move it.
make_kinematic :: proc(id: i32, position: Vec2, collider: Collider) -> Rigid_Body {
	body := make_static(id, position, collider)
	body.type = .Kinematic
	return body
}

// Let the solver move the body again. Setting `velocity` on a body that came to rest is
// not enough: it falls asleep half a second after it stops, and then keeps still.
wake :: proc(body: ^Rigid_Body) {
	common.wake(body)
}

// Give the body this velocity, and wake it.
set_velocity :: proc(body: ^Rigid_Body, velocity: Vec2) {
	wake(body)
	body.velocity = velocity
}

apply_force :: proc(body: ^Rigid_Body, force: Vec2) {
	body.force += force
}

apply_impulse :: proc(body: ^Rigid_Body, impulse: Vec2) {
	body.velocity += impulse * body.inv_mass
}

world_aabb :: proc(body: ^Rigid_Body) -> Aabb {
	switch s in body.collider {
	case Circle:
		center := body.position + s.offset
		return {center - s.radius, center + s.radius}
	case Box:
		center := body.position + s.offset
		return {center - s.half_extents, center + s.half_extents}
	case Oriented_Box:
		center := body.position + vector.rotate(s.offset, body.angle)
		cos, sin := abs(vector.cos(body.angle)), abs(vector.sin(body.angle))
		he := s.half_extents
		extent := Vec2{he.x * cos + he.y * sin, he.x * sin + he.y * cos}
		return {center - extent, center + extent}
	}
	unreachable()
}
