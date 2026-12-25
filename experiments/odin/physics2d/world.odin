package physics2d

import common "../physics_common"
import "../vector"

World :: struct {
	bodies:          [dynamic]Rigid_Body, // append only: an index stays valid
	gravity:         Vec2,
	config:          Solver_Config,
	distance_joints: [dynamic]Distance_Joint,
	revolute_joints: [dynamic]Revolute_Joint,
	using internal:  World_Internal,
}

// Carried between frames, or scratch that is cleared and refilled so that a steady scene
// stops allocating.
@(private)
World_Internal :: struct {
	grid:                 Grid,
	contact_cache:        common.Contact_Cache(Vec2),
	body_index:           common.Body_Index,
	last_gravity:         Vec2, // of the last step
	touching:             [dynamic]Touching_Pair,
	contacts:             [dynamic]Contact_Constraint,
	distance_constraints: [dynamic]Distance_Constraint,
	revolute_constraints: [dynamic]Revolute_Constraint,
	islands:              [dynamic]common.Island_Node,
	start:                [dynamic]Vec2, // where the bodies were before the substep, if there is a bullet
}

@(private)
Touching_Pair :: struct {
	a, b:    i32, // indices into `World.bodies`
	contact: Contact,
}

// Everything the world allocates, now or later, comes from `allocator`.
init_world :: proc(
	w: ^World,
	gravity: Vec2,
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
	w.revolute_joints = make([dynamic]Revolute_Joint, allocator)
	grid_init(&w.grid, cell_size, allocator)
	common.contact_cache_init(&w.contact_cache, allocator)
	common.body_index_init(&w.body_index, allocator)
	w.touching = make([dynamic]Touching_Pair, allocator)
	w.contacts = make([dynamic]Contact_Constraint, allocator)
	w.distance_constraints = make([dynamic]Distance_Constraint, allocator)
	w.revolute_constraints = make([dynamic]Revolute_Constraint, allocator)
	w.islands = make([dynamic]common.Island_Node, allocator)
	w.start = make([dynamic]Vec2, allocator)
}

destroy_world :: proc(w: ^World) {
	delete(w.bodies)
	delete(w.distance_joints)
	delete(w.revolute_joints)
	grid_destroy(&w.grid)
	common.contact_cache_destroy(&w.contact_cache)
	common.body_index_destroy(&w.body_index)
	delete(w.touching)
	delete(w.contacts)
	delete(w.distance_constraints)
	delete(w.revolute_constraints)
	delete(w.islands)
	delete(w.start)
	w^ = {}
}

add_body :: proc(w: ^World, body: Rigid_Body) {
	append(&w.bodies, body)
}

add_joint :: proc {
	add_distance_joint,
	add_revolute_joint,
}

add_distance_joint :: proc(w: ^World, joint: Distance_Joint) {
	append(&w.distance_joints, joint)
}

add_revolute_joint :: proc(w: ^World, joint: Revolute_Joint) {
	append(&w.revolute_joints, joint)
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
	find_touching_pairs(w)
	prepare_contacts(w, sub_dt)
	prepare_joints(w, sub_dt)
	for s in 0 ..< w.config.substeps {
		integrate_velocities(w, sub_dt)
		solve_velocities(w, w.config.velocity_iterations, use_bias = true)
		integrate_positions(w, sub_dt)
		if s + 1 < w.config.substeps || w.config.relax_iterations > 0 {
			for &c in w.revolute_constraints {
				turn_revolute(&c, w.bodies[:])
			}
		}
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

// Slower than 0.5 a second and 0.2 radians a second.
@(private)
is_at_rest :: proc(body: ^Rigid_Body) -> bool {
	return vector.length(body.velocity) < 0.5 && abs(body.angular_velocity) < 0.2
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

@(private)
find_touching_pairs :: proc(w: ^World) {
	grid_clear(&w.grid)
	for &body, i in w.bodies {
		grid_insert(&w.grid, i32(i), world_aabb(&body))
	}
	clear(&w.touching)
	for pair in grid_find_pairs(&w.grid) {
		a, b := &w.bodies[pair[0]], &w.bodies[pair[1]]
		if a.inv_mass < 1.0e-12 && b.inv_mass < 1.0e-12 {
			continue
		}
		if contact, ok := generate_contact(a, b); ok {
			append(&w.touching, Touching_Pair{pair[0], pair[1], contact})
		}
	}
}

// Build the contact constraints and warm start them. Warm starting changes velocities as
// it goes, and later contacts read them, so the two cannot be separate loops.
@(private)
prepare_contacts :: proc(w: ^World, sub_dt: f64) {
	spring := common.make_softness(w.config.contact_hertz, w.config.contact_damping_ratio, sub_dt)
	clear(&w.contacts)
	for touching in w.touching {
		a, b := &w.bodies[touching.a], &w.bodies[touching.b]
		soft := common.Softness{} if is_bullet_hit(a, b, touching.contact.normal, sub_dt) else spring
		c := make_contact_constraint(a, b, touching.a, touching.b, touching.contact, soft)
		cached, found := common.contact_cache_find(&w.contact_cache, a.id, b.id)
		// Only if the contact still faces about the same way.
		if found && vector.dot(cached.normal, c.normal) > 0.9 {
			WARM_FACTOR :: 0.8
			c.normal_impulse = cached.normal_impulse * WARM_FACTOR
			c.tangent_impulse = cached.tangent_impulse * WARM_FACTOR
			if abs(c.normal_impulse) > 1.0e-15 || abs(c.tangent_impulse) > 1.0e-15 {
				push := c.normal * c.normal_impulse + vector.perpendicular(c.normal) * c.tangent_impulse
				a.velocity += push * a.inv_mass
				a.angular_velocity += vector.cross(c.r_a, push) * a.inv_inertia
				b.velocity -= push * b.inv_mass
				b.angular_velocity -= vector.cross(c.r_b, push) * b.inv_inertia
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
	clear(&w.revolute_constraints)
	for joint in w.revolute_joints {
		if c, ok := make_revolute_constraint(w, joint, sub_dt); ok {
			append(&w.revolute_constraints, c)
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
		for &c in w.revolute_constraints {
			solve_revolute(&c, w.bodies[:], use_bias)
		}
	}
}

@(private)
integrate_positions :: proc(w: ^World, sub_dt: f64) {
	record_start(w)
	for &body, i in w.bodies {
		if !is_awake_dynamic(&body) {
			continue
		}
		if body.is_bullet {
			body.position = move_bullet(i, w.bodies[:], w.start[:], sub_dt)
		} else {
			body.position += body.velocity * sub_dt
		}
		body.angle += body.angular_velocity * sub_dt
	}
}

// A bullet is swept against where the others are during the substep, and those before it
// have moved by the time that it does.
@(private)
record_start :: proc(w: ^World) {
	clear(&w.start)
	for &bullet in w.bodies {
		if bullet.is_bullet {
			for &body in w.bodies {
				append(&w.start, body.position)
			}
			return
		}
	}
}

@(private)
save_impulses :: proc(w: ^World) {
	common.contact_cache_clear(&w.contact_cache)
	for &c in w.contacts {
		common.contact_cache_store(
			&w.contact_cache,
			w.bodies[c.a].id,
			w.bodies[c.b].id,
			{c.normal, c.normal_impulse, c.tangent_impulse},
		)
	}
}

@(private)
clear_forces :: proc(w: ^World) {
	for &body in w.bodies {
		if body.type == .Dynamic {
			body.force = {}
			body.torque = 0.0
		}
	}
}
