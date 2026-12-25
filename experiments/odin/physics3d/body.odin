package physics3d

import "../collision3d"
import "../math3d"
import common "../physics_common"

@(private)
inverse_inertia :: proc(collider: Collider, mass: f64) -> f64 {
	if mass < 1.0e-12 {
		return 0.0
	}
	inertia: f64
	switch s in collider {
	case Sphere:
		inertia = 0.4 * mass * s.radius * s.radius
	case Aligned_Box:
		// Its shape does not turn, so an impulse spent on turning it would be lost.
		return 0.0
	case Oriented_Box:
		inertia = mass / 3.0 * math3d.length_squared(s.half_extents)
	}
	return 0.0 if inertia < 1.0e-12 else 1.0 / inertia
}

// The rest of a body's properties are plain fields: set them on the result before
// `add_body`.
make_dynamic :: proc(id: i32, position: Vec3, mass: f64, collider: Collider) -> Rigid_Body {
	return {
		id = id,
		type = .Dynamic,
		position = position,
		rotation = math3d.IDENTITY,
		inv_mass = 1.0 / mass,
		inv_inertia = inverse_inertia(collider, mass),
		restitution = 0.5,
		friction = 0.3,
		linear_damping = 0.01,
		angular_damping = 0.05,
		collider = collider,
	}
}

make_static :: proc(id: i32, position: Vec3, collider: Collider) -> Rigid_Body {
	return {
		id = id,
		type = .Static,
		position = position,
		rotation = math3d.IDENTITY,
		restitution = 0.5,
		friction = 0.3,
		collider = collider,
	}
}

// Like a static body, but its `velocity` reaches whatever touches it. The world does
// not move it.
make_kinematic :: proc(id: i32, position: Vec3, collider: Collider) -> Rigid_Body {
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
set_velocity :: proc(body: ^Rigid_Body, velocity: Vec3) {
	wake(body)
	body.velocity = velocity
}

// A force or an impulse wakes a body that sleeps, unless it is zero.
apply_force :: proc(body: ^Rigid_Body, force: Vec3) {
	body.force += force
	wake_if_pushed(body, force)
}

apply_impulse :: proc(body: ^Rigid_Body, impulse: Vec3) {
	body.velocity += impulse * body.inv_mass
	wake_if_pushed(body, impulse)
}

@(private = "file")
wake_if_pushed :: proc(body: ^Rigid_Body, push: Vec3) {
	if body.type == .Dynamic && math3d.length_squared(push) > 0.0 {
		wake(body)
	}
}

world_aabb :: proc(body: ^Rigid_Body) -> collision3d.Aabb {
	switch s in body.collider {
	case Sphere:
		center := body.position + s.offset
		return {center - s.radius, center + s.radius}
	case Aligned_Box:
		center := body.position + s.offset
		return {center - s.half_extents, center + s.half_extents}
	case Oriented_Box:
		center := body.position + math3d.rotate(body.rotation, s.offset)
		axes := box_axes(body.rotation)
		extent :=
			math3d.abs_components(axes[0]) * s.half_extents.x +
			math3d.abs_components(axes[1]) * s.half_extents.y +
			math3d.abs_components(axes[2]) * s.half_extents.z
		return {center - extent, center + extent}
	}
	unreachable()
}

// Where a ray enters the body, or where it leaves one it starts in.
raycast :: proc(body: ^Rigid_Body, ray: collision3d.Ray) -> (hit: collision3d.Ray_Hit, ok: bool) {
	switch s in body.collider {
	case Sphere:
		return collision3d.ray_sphere(ray, {body.position + s.offset, s.radius})
	case Aligned_Box:
		return collision3d.ray_aabb(ray, world_aabb(body))
	case Oriented_Box:
		box := place_box(body)
		inverse := math3d.conjugate(box.rotation)
		local := collision3d.make_ray(
			math3d.rotate(inverse, ray.origin - box.center),
			math3d.rotate(inverse, ray.direction),
		)
		hit = collision3d.ray_aabb(local, {-box.half_extents, box.half_extents}) or_return
		hit.point = box.center + math3d.rotate(box.rotation, hit.point)
		return hit, true
	}
	unreachable()
}

overlaps_sphere :: proc(body: ^Rigid_Body, sphere: collision3d.Sphere) -> bool {
	switch s in body.collider {
	case Sphere:
		return collision3d.sphere_intersects({body.position + s.offset, s.radius}, sphere)
	case Aligned_Box:
		return collision3d.aabb_intersects_sphere(world_aabb(body), sphere)
	case Oriented_Box:
		box := place_box(body)
		local := math3d.rotate(math3d.conjugate(box.rotation), sphere.center - box.center)
		return collision3d.aabb_intersects_sphere({-box.half_extents, box.half_extents}, {local, sphere.radius})
	}
	unreachable()
}
