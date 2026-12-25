package physics3d

import "../collision3d"
import "../math3d"
import common "../physics_common"

World :: struct {
	bodies:          [dynamic]Rigid_Body, // append only: an index stays valid
	gravity:         Vec3,
	config:          Solver_Config,
	distance_joints: [dynamic]Distance_Joint,
	ball_joints:     [dynamic]Ball_Joint,
	using internal:  World_Internal,
}

// Carried between frames, or scratch that is cleared and refilled so that a steady scene
// stops allocating.
@(private)
World_Internal :: struct {
	grid:                 collision3d.Grid,
	contact_cache:        common.Contact_Cache(Vec3),
	body_index:           common.Body_Index,
	last_gravity:         Vec3, // of the last step
	contacts:             [dynamic]Contact_Constraint,
	distance_constraints: [dynamic]Distance_Constraint,
	ball_constraints:     [dynamic]Ball_Constraint,
	islands:              [dynamic]common.Island_Node,
}

// Everything the world allocates, now or later, comes from `allocator`.
init_world :: proc(
	w: ^World,
	gravity: Vec3,
	cell_size: f64,
	config := DEFAULT_SOLVER_CONFIG,
	allocator := context.allocator,
) {
	w^ = {
		gravity = gravity,
		config  = config,
	}
	w.last_gravity = gravity
	w.bodies = make([dynamic]Rigid_Body, allocator)
	w.distance_joints = make([dynamic]Distance_Joint, allocator)
	w.ball_joints = make([dynamic]Ball_Joint, allocator)
	collision3d.grid_init(&w.grid, cell_size, allocator)
	common.contact_cache_init(&w.contact_cache, allocator)
	common.body_index_init(&w.body_index, allocator)
	w.contacts = make([dynamic]Contact_Constraint, allocator)
	w.distance_constraints = make([dynamic]Distance_Constraint, allocator)
	w.ball_constraints = make([dynamic]Ball_Constraint, allocator)
	w.islands = make([dynamic]common.Island_Node, allocator)
}

destroy_world :: proc(w: ^World) {
	delete(w.bodies)
	delete(w.distance_joints)
	delete(w.ball_joints)
	collision3d.grid_destroy(&w.grid)
	common.contact_cache_destroy(&w.contact_cache)
	common.body_index_destroy(&w.body_index)
	delete(w.contacts)
	delete(w.distance_constraints)
	delete(w.ball_constraints)
	delete(w.islands)
	w^ = {}
}

add_body :: proc(w: ^World, body: Rigid_Body) {
	append(&w.bodies, body)
}

add_joint :: proc {
	add_distance_joint,
	add_ball_joint,
}

add_distance_joint :: proc(w: ^World, joint: Distance_Joint) {
	append(&w.distance_joints, joint)
}

add_ball_joint :: proc(w: ^World, joint: Ball_Joint) {
	append(&w.ball_joints, joint)
}

// The body with this id, or nil. If several were added with one id, the first. The
// pointer is valid until the next `add_body`.
get_body :: proc(w: ^World, id: i32) -> ^Rigid_Body {
	index, found := common.body_index_find(&w.body_index, w.bodies[:], id)
	return &w.bodies[index] if found else nil
}

// How many contacts the last `step` solved.
contact_count :: proc(w: ^World) -> int {
	return len(w.contact_cache.entries)
}

// Advance the world by `dt` seconds.
step :: proc(w: ^World, dt: f64) {
	if dt == 0.0 {
		// Softness divides by `dt`. Solving here would leave NaN in the contact cache, and
		// the next step would warm start the bodies with it.
		clear_forces(w)
		return
	}
	sub_dt := dt / f64(w.config.substeps)
	wake_on_new_gravity(w)
	prepare_contacts(w, sub_dt)
	prepare_joints(w, sub_dt)
	for _ in 0 ..< w.config.substeps {
		integrate_velocities(w, sub_dt)
		solve_velocities(w, w.config.velocity_iterations, use_bias = true)
		integrate_positions(w, sub_dt)
		solve_velocities(w, w.config.relax_iterations, use_bias = false)
	}
	save_impulses(w)
	clear_forces(w)
	common.update_sleep(w.bodies[:], w.contacts[:], &w.islands, dt, is_at_rest)
}

@(private)
is_awake_dynamic :: #force_inline proc "contextless" (body: ^Rigid_Body) -> bool {
	return body.type == .Dynamic && !body.is_sleeping
}

// No point of the body moves faster than 0.5 a second. A limit on the spin alone would be
// too strict for a small body or too loose for a large one.
@(private)
is_at_rest :: proc(body: ^Rigid_Body) -> bool {
	size: f64 // from the center of mass to the farthest point
	switch s in body.collider {
	case Sphere:
		size = math3d.length(s.offset) + s.radius
	case Aligned_Box:
		size = math3d.length(s.offset) + math3d.length(s.half_extents)
	case Oriented_Box:
		size = math3d.length(s.offset) + math3d.length(s.half_extents)
	}
	return math3d.length(body.velocity) + size * math3d.length(body.angular_velocity) < 0.5
}

// A body at rest under another gravity is not at rest.
@(private)
wake_on_new_gravity :: proc(w: ^World) {
	if w.gravity == w.last_gravity {
		return
	}
	w.last_gravity = w.gravity
	for &body in w.bodies {
		if body.type == .Dynamic {
			wake(&body)
		}
	}
}

// Find the contacts, build their constraints and warm start them. This wakes bodies and
// changes velocities as it goes, and later contacts see that, so it cannot be split into
// separate loops.
@(private)
prepare_contacts :: proc(w: ^World, sub_dt: f64) {
	soft := common.make_softness(w.config.contact_hertz, w.config.contact_damping_ratio, sub_dt)
	collision3d.grid_clear(&w.grid)
	for &body, i in w.bodies {
		collision3d.grid_insert(&w.grid, i32(i), world_aabb(&body))
	}
	clear(&w.contacts)
	for pair in collision3d.grid_find_pairs(&w.grid) {
		a, b := &w.bodies[pair[0]], &w.bodies[pair[1]]
		// Two bodies that keep still have nothing to solve. This is what lets a settled pile
		// stay settled: a contact would warm start it, and so set it moving again.
		if !is_awake_dynamic(a) && !is_awake_dynamic(b) {
			continue
		}
		// A sleeper next to a body that moves has to react to it, even before they touch.
		if a.type == .Dynamic && a.is_sleeping {
			wake(a)
		}
		if b.type == .Dynamic && b.is_sleeping {
			wake(b)
		}
		if a.inv_mass < 1.0e-12 && b.inv_mass < 1.0e-12 {
			continue
		}
		contact := generate_contact(a, b) or_continue
		c := make_contact_constraint(a, b, pair[0], pair[1], contact, soft)
		cached, found := common.contact_cache_find(&w.contact_cache, a.id, b.id)
		// Only if the contact still faces about the same way.
		if found && math3d.dot(cached.normal, contact.normal) > 0.9 {
			WARM_FACTOR :: 0.8
			c.normal_impulse = cached.normal_impulse * WARM_FACTOR
			c.tangent_impulse = cached.tangent_impulse * WARM_FACTOR
			if abs(c.normal_impulse) > 1.0e-15 || abs(c.tangent_impulse) > 1.0e-15 {
				push := c.normal.axis * c.normal_impulse + c.tangent.axis * c.tangent_impulse
				a.velocity += push * a.inv_mass
				a.angular_velocity += math3d.cross(c.r_a, push) * a.inv_inertia
				b.velocity -= push * b.inv_mass
				b.angular_velocity -= math3d.cross(c.r_b, push) * b.inv_inertia
			}
		}
		append(&w.contacts, c)
	}
}

@(private)
prepare_joints :: proc(w: ^World, sub_dt: f64) {
	clear(&w.distance_constraints)
	for joint in w.distance_joints {
		if c, ok := make_distance_constraint(w, joint, sub_dt); ok {
			append(&w.distance_constraints, c)
		}
	}
	clear(&w.ball_constraints)
	for joint in w.ball_joints {
		if c, ok := make_ball_constraint(w, joint, sub_dt); ok {
			append(&w.ball_constraints, c)
		}
	}
}

@(private)
integrate_velocities :: proc(w: ^World, sub_dt: f64) {
	for &body in w.bodies {
		if !is_awake_dynamic(&body) {
			continue
		}
		accel := w.gravity + body.force * body.inv_mass
		body.velocity = (body.velocity + accel * sub_dt) * (1.0 - body.linear_damping * sub_dt)
		if !is_turning(body.angular_velocity) && !is_turning(body.torque) {
			body.angular_velocity = {}
			continue
		}
		spin := body.torque * body.inv_inertia
		body.angular_velocity = (body.angular_velocity + spin * sub_dt) * (1.0 - body.angular_damping * sub_dt)
	}
}

@(private)
solve_velocities :: proc(w: ^World, iterations: i32, use_bias: bool) {
	for _ in 0 ..< iterations {
		for &c in w.contacts {
			solve_contact(&c, w.bodies[:], use_bias)
		}
		for &c in w.distance_constraints {
			solve_distance(&c, w.bodies[:], use_bias)
		}
		for &c in w.ball_constraints {
			solve_ball(&c, w.bodies[:], use_bias)
		}
	}
}

@(private)
integrate_positions :: proc(w: ^World, sub_dt: f64) {
	for &body, i in w.bodies {
		if !is_awake_dynamic(&body) {
			continue
		}
		move := body.velocity * sub_dt
		if hit, ok := sweep_static_boxes(&body, w.bodies[:], move); ok {
			// Go up to the box, and bounce off it.
			closing := math3d.dot(body.velocity, hit.normal)
			if closing < 0.0 {
				body.velocity += hit.normal * (-(1.0 + hit.restitution) * closing)
			}
			body.position += move * hit.toi
			body.rotation = turned(body.rotation, body.angular_velocity, sub_dt, 1.0)
			continue
		}
		fraction := 1.0
		if body.is_bullet {
			if toi, hit := sweep_bullet(i, w.bodies[:], sub_dt); hit {
				// Stop just short of the impact; the next frame finds the contact.
				fraction = toi * 0.95 if toi > 0.01 else 0.0
			}
		}
		body.position += body.velocity * (sub_dt * fraction)
		body.rotation = turned(body.rotation, body.angular_velocity, sub_dt, fraction)
	}
}

// `rotation` after turning at `angular_velocity` for a part of `sub_dt`.
@(private)
turned :: proc(rotation: Quaternion, angular_velocity: Vec3, sub_dt, fraction: f64) -> Quaternion {
	if !is_turning(angular_velocity) {
		return rotation
	}
	speed := math3d.length(angular_velocity)
	turn := math3d.from_axis_angle(angular_velocity * (1.0 / speed), speed * sub_dt * fraction)
	return math3d.normalize(math3d.then(rotation, turn))
}

@(private)
save_impulses :: proc(w: ^World) {
	common.contact_cache_clear(&w.contact_cache)
	for &c in w.contacts {
		common.contact_cache_store(
			&w.contact_cache,
			w.bodies[c.a].id,
			w.bodies[c.b].id,
			common.Cached_Contact(Vec3){c.normal.axis, c.normal_impulse, c.tangent_impulse},
		)
	}
}

@(private)
clear_forces :: proc(w: ^World) {
	for &body in w.bodies {
		if body.type == .Dynamic {
			body.force = {}
			body.torque = {}
		}
	}
}
