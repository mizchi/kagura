package scenes

import "../physics2d"
import "core:math"

@(private)
Vec2 :: physics2d.Vec2

// The first five are the fixtures of `core/physics2d/bench_fixtures.mbt`. The rest reach
// the paths those do not: boxes, oriented boxes, bullets, kinematic bodies, forces, the
// relaxation pass, a gravity that turns, rigid contacts and joints, and a pause.
Kind_2D :: enum {
	Pile,
	Scatter,
	Resting,
	Rope,
	Hinge,
	Boxes,
	Tumble,
	Bullets,
	Shots,
	Relax,
	Overlap,
	Lean,
	Rigid,
}

@(private)
// Per-frame input, before the step.
drive_2d :: proc(w: ^physics2d.World, kind: Kind_2D, frame: i32) {
	#partial switch kind {
	case .Boxes, .Relax:
		if body := physics2d.get_body(w, 0); body != nil {
			physics2d.apply_force(body, {6.0 if frame % 40 < 20 else -6.0, 0.0})
		}
	case .Tumble:
		if frame % 50 == 0 {
			if body := physics2d.get_body(w, frame / 50); body != nil {
				physics2d.apply_impulse(body, {1.5, 4.0})
			}
		}
	case .Lean:
		// Everything is asleep by now, and has to wake and roll.
		if frame == 60 {
			w.gravity = {3.0, -9.8}
		}
	case .Rigid:
		// A paused game: no time passes, and the force is gone after it.
		if frame % 40 == 20 {
			if body := physics2d.get_body(w, 0); body != nil {
				physics2d.apply_force(body, {200.0, 0.0})
			}
			physics2d.step(w, 0.0)
		}
	}
}

@(private)
build_2d :: proc(w: ^physics2d.World, kind: Kind_2D, count: i32) {
	config := physics2d.DEFAULT_SOLVER_CONFIG
	#partial switch kind {
	case .Relax:
		config.relax_iterations = 1
	case .Rigid:
		config.contact_hertz = 0.0
	}
	physics2d.init_world(w, {0.0, -9.8}, 1.0, config)
	switch kind {
	case .Pile:
		build_pile(w, count)
	case .Scatter:
		build_scatter(w, count)
	case .Resting, .Lean:
		build_resting(w, count)
	case .Rope:
		build_chain(w, count)
		for i in 0 ..< count - 1 {
			physics2d.add_joint(w, physics2d.Distance_Joint {
				body_a_id     = i,
				body_b_id     = i + 1,
				rest_length   = CHAIN_LINK,
				hertz         = 60.0,
				damping_ratio = 1.0,
			})
		}
	case .Hinge:
		build_chain(w, count)
		for i in 0 ..< count - 1 {
			physics2d.add_joint(w, physics2d.Revolute_Joint {
				body_a_id      = i,
				body_b_id      = i + 1,
				local_anchor_a = {CHAIN_LINK * 0.5, 0.0},
				local_anchor_b = {-CHAIN_LINK * 0.5, 0.0},
				hertz          = 60.0,
				damping_ratio  = 1.0,
			})
		}
	case .Boxes:
		build_boxes(w, count)
	case .Tumble:
		build_tumble(w, count)
	case .Bullets:
		build_bullets(w, count)
	case .Shots:
		build_shots(w, count)
	case .Overlap:
		build_overlap(w, count)
	case .Relax:
		build_tumble(w, count)
		add_joint_of_each_kind(w, 20.0, 30.0)
	case .Rigid:
		build_tumble(w, count)
		// To a body that does not exist: it must not disturb the joints after it.
		physics2d.add_joint(w, physics2d.Distance_Joint{body_a_id = 0, body_b_id = -1, rest_length = 5.0, hertz = 30.0, damping_ratio = 1.0})
		add_joint_of_each_kind(w, 0.0, 0.0)
	}
}

@(private)
add_joint_of_each_kind :: proc(w: ^physics2d.World, distance_hertz, revolute_hertz: f64) {
	physics2d.add_joint(w, physics2d.Distance_Joint {
		body_a_id      = 0,
		body_b_id      = 1,
		local_anchor_a = {0.2, 0.1},
		rest_length    = 1.5,
		hertz          = distance_hertz,
		damping_ratio  = 0.7,
	})
	physics2d.add_joint(w, physics2d.Revolute_Joint {
		body_a_id      = 2,
		body_b_id      = 3,
		local_anchor_a = {0.6, 0.0},
		local_anchor_b = {-0.6, 0.0},
		hertz          = revolute_hertz,
		damping_ratio  = 1.0,
	})
}

@(private)
circle :: proc(id: i32, position: Vec2) -> physics2d.Rigid_Body {
	return physics2d.make_dynamic(id, position, 1.0, physics2d.Circle{radius = RADIUS})
}

@(private)
add_static_box :: proc(w: ^physics2d.World, id: i32, center, half_extents: Vec2) {
	physics2d.add_body(w, physics2d.make_static(id, center, physics2d.Box{half_extents = half_extents}))
}

// A floor and two walls.
@(private)
add_container :: proc(w: ^physics2d.World, span: f64) {
	add_static_box(w, STATIC_ID, {0.0, -0.5}, {span * 0.5 + 2.0, 0.5})
	add_static_box(w, STATIC_ID + 1, {-span * 0.5 - 0.5, span * 0.5}, {0.5, span * 0.5})
	add_static_box(w, STATIC_ID + 2, {span * 0.5 + 0.5, span * 0.5}, {0.5, span * 0.5})
}

// Circles packed shoulder to shoulder in a box.
@(private)
build_pile :: proc(w: ^physics2d.World, count: i32) {
	columns := grid_columns(count)
	add_container(w, f64(columns) * PILE_SPACING)
	jitter := Jitter{0x5EED_2D01}
	for i in 0 ..< count {
		x := (f64(i % columns) - (f64(columns) - 1.0) * 0.5) * PILE_SPACING + next_signed(&jitter) * PILE_JITTER
		y := RADIUS + f64(i / columns) * PILE_SPACING + next_signed(&jitter) * PILE_JITTER
		body := circle(i, {x, y})
		body.friction = 0.4
		physics2d.add_body(w, body)
	}
}

// Circles too far apart to meet: the cost of a body with no contacts.
@(private)
build_scatter :: proc(w: ^physics2d.World, count: i32) {
	columns := grid_columns(count)
	jitter := Jitter{0x5EED_2D02}
	for i in 0 ..< count {
		x := f64(i % columns) * SCATTER_SPACING + next_signed(&jitter) * PILE_JITTER
		y := f64(i / columns) * SCATTER_SPACING + next_signed(&jitter) * PILE_JITTER
		physics2d.add_body(w, circle(i, {x, y}))
	}
}

// Circles on a floor, each touching nothing else. They fall asleep.
@(private)
build_resting :: proc(w: ^physics2d.World, count: i32) {
	add_static_box(w, STATIC_ID, {0.0, -0.5}, {f64(count) * RESTING_SPACING * 0.5 + 2.0, 0.5})
	for i in 0 ..< count {
		body := circle(i, {(f64(i) - (f64(count) - 1.0) * 0.5) * RESTING_SPACING, RADIUS})
		body.friction = 0.4
		physics2d.add_body(w, body)
	}
}

// Body 0 is a static anchor and the rest hang from it.
@(private)
build_chain :: proc(w: ^physics2d.World, count: i32) {
	physics2d.add_body(w, physics2d.make_static(0, {}, physics2d.Circle{radius = RADIUS}))
	for i in 1 ..< count {
		physics2d.add_body(w, circle(i, {f64(i) * CHAIN_LINK, 0.0}))
	}
}

// Axis-aligned boxes and circles falling onto a floor and a moving belt.
@(private)
build_boxes :: proc(w: ^physics2d.World, count: i32) {
	add_container(w, 10.0)
	belt := physics2d.make_kinematic(STATIC_ID + 3, {-2.0, 0.6}, physics2d.Box{half_extents = {2.0, 0.2}})
	belt.velocity = {1.5, 0.0}
	belt.friction = 0.9
	physics2d.add_body(w, belt)
	jitter := Jitter{0x5EED_2D03}
	for i in 0 ..< count {
		position := Vec2{f64(i % 6) * 1.3 - 3.2 + next_signed(&jitter) * 0.2, 2.0 + f64(i / 6) * 1.2}
		body: physics2d.Rigid_Body
		if i % 3 == 2 {
			body = physics2d.make_dynamic(i, position, 0.8, physics2d.Circle{offset = {0.05, 0.0}, radius = 0.4})
		} else {
			half := Vec2{0.35 + 0.05 * f64(i % 4), 0.45}
			body = physics2d.make_dynamic(i, position, 1.0 + 0.25 * f64(i % 5), physics2d.Box{half_extents = half})
		}
		body.restitution = 0.2
		body.angular_velocity = next_signed(&jitter) * 3.0
		physics2d.add_body(w, body)
	}
}

// Every collider at an angle: oriented boxes, circles and axis-aligned boxes on a floor
// with a ramp.
@(private)
build_tumble :: proc(w: ^physics2d.World, count: i32) {
	add_container(w, 12.0)
	ramp := physics2d.make_static(STATIC_ID + 3, {-3.0, 1.5}, physics2d.Oriented_Box{half_extents = {2.5, 0.2}})
	ramp.angle = -0.4
	physics2d.add_body(w, ramp)
	jitter := Jitter{0x5EED_2D04}
	for i in 0 ..< count {
		position := Vec2{f64(i % 7) * 1.4 - 4.2 + next_signed(&jitter) * 0.2, 4.0 + f64(i / 7) * 1.3}
		collider: physics2d.Collider
		switch i % 4 {
		case 0, 1:
			collider = physics2d.Oriented_Box{half_extents = {0.55, 0.3}, offset = {0.05 * f64(i % 3), 0.0}}
		case 2:
			collider = physics2d.Circle{radius = 0.45}
		case:
			collider = physics2d.Box{half_extents = {0.4, 0.4}}
		}
		body := physics2d.make_dynamic(i, position, 1.0, collider)
		body.angle = next_signed(&jitter) * 3.0
		body.angular_velocity = next_signed(&jitter) * 2.0
		body.friction = 0.5
		physics2d.add_body(w, body)
	}
}

// Bullets fired at a thin wall, and at circles coming the other way.
@(private)
build_bullets :: proc(w: ^physics2d.World, count: i32) {
	add_static_box(w, STATIC_ID, {10.0, 0.0}, {0.05, 40.0})
	jitter := Jitter{0x5EED_2D05}
	for i in 0 ..< count {
		y := f64(i / 2) * 1.5
		body: physics2d.Rigid_Body
		if i % 2 == 0 {
			body = physics2d.make_dynamic(i, {0.0, y}, 0.2, physics2d.Circle{radius = 0.1})
			body.is_bullet = true
			physics2d.apply_impulse(&body, {40.0 + next_signed(&jitter) * 10.0, next_signed(&jitter)})
		} else {
			// Every other one stands clear of the bullet's way.
			body = physics2d.make_dynamic(i, {6.0, y + (0.0 if i % 4 == 1 else 0.7)}, 2.0, physics2d.Circle{radius = 0.3})
			body.velocity = {-3.0, 0.0}
		}
		physics2d.add_body(w, body)
	}
}

// Bullets and other bodies of every shape in a room with thin walls and a tiled floor. The
// bullets hit each other, what is already behind them, and several things in one substep.
@(private)
build_shots :: proc(w: ^physics2d.World, count: i32) {
	for i in i32(0) ..< 6 {
		tile: physics2d.Collider = physics2d.Box{half_extents = {2.0, 0.05}}
		if i % 2 == 0 {
			tile = physics2d.Oriented_Box{half_extents = {2.0, 0.05}}
		}
		body := physics2d.make_static(STATIC_ID + i, {f64(i) * 4.0 - 10.0, -0.05}, tile)
		body.friction = 0.0
		physics2d.add_body(w, body)
	}
	add_static_box(w, STATIC_ID + 6, {0.0, 10.05}, {12.0, 0.05})
	for i in i32(0) ..< 2 {
		wall := physics2d.make_static(STATIC_ID + 7 + i, {f64(i) * 24.1 - 12.05, 5.0}, physics2d.Oriented_Box{half_extents = {5.1, 0.05}})
		wall.angle = math.PI * 0.5
		wall.restitution = 0.8
		physics2d.add_body(w, wall)
	}
	jitter := Jitter{0x5EED_2D07}
	for i in 0 ..< count {
		at := Vec2{f64(i % 15) * 1.5 - 10.5, 0.295 + f64(i / 15) * 1.6}
		shape: physics2d.Collider
		switch i % 5 {
		case 0, 2:
			shape = physics2d.Circle{radius = 0.3, offset = {0.02, 0.0}}
		case 1:
			shape = physics2d.Box{half_extents = {0.3, 0.3}}
		case 3:
			shape = physics2d.Oriented_Box{half_extents = {0.4, 0.2}, offset = {0.05, 0.0}}
		case:
			shape = physics2d.Circle{radius = 0.06}
		}
		body := physics2d.make_dynamic(i, at, 1.0 + f64(i % 3), shape)
		if i % 5 == 0 || i % 5 == 4 {
			body.is_bullet = true
			body.velocity = {next_signed(&jitter) * 400.0, next_signed(&jitter) * 40.0}
			body.friction = 0.0
		} else {
			body.angular_velocity = next_signed(&jitter) * 5.0
			body.velocity.x = next_signed(&jitter) * 10.0
		}
		body.restitution = 0.25 * f64(i % 4)
		physics2d.add_body(w, body)
	}
	// Takes no part in the motion, though it has a velocity.
	lift := physics2d.make_kinematic(STATIC_ID + 9, {0.7, 8.0}, physics2d.Circle{radius = 0.6})
	lift.velocity = {-60.0, 0.0}
	physics2d.add_body(w, lift)
}

// Pairs that start deep in each other, which a settled scene never reaches: a circle's
// center inside a box, two thin boxes crossed with no corner inside, and a bullet meeting
// a box that moves.
@(private)
build_overlap :: proc(w: ^physics2d.World, count: i32) {
	jitter := Jitter{0x5EED_2D06}
	for pair in 0 ..< count / 2 {
		id := pair * 2
		at := Vec2{f64(pair % 6) * 6.0, f64(pair / 6) * 5.0}
		near := at + {next_signed(&jitter) * 0.5, next_signed(&jitter) * 0.4}
		angle := next_signed(&jitter) * 3.0
		a, b: physics2d.Rigid_Body
		switch pair % 4 {
		case 0:
			a = physics2d.make_dynamic(id, at, 1.0, physics2d.Box{half_extents = {0.8, 0.6}})
			b = physics2d.make_dynamic(id + 1, near, 1.0, physics2d.Circle{radius = 0.3})
		case 1:
			a = physics2d.make_dynamic(id, at, 1.0, physics2d.Oriented_Box{half_extents = {0.8, 0.6}})
			a.angle = angle
			b = physics2d.make_dynamic(id + 1, near, 1.0, physics2d.Circle{radius = 0.3})
		case 2:
			a = physics2d.make_dynamic(id, at, 1.0, physics2d.Oriented_Box{half_extents = {1.2, 0.1}})
			a.angle = angle
			b = physics2d.make_dynamic(id + 1, near, 1.0, physics2d.Oriented_Box{half_extents = {0.1, 1.2}})
			b.angle = angle
		case 3:
			a = physics2d.make_dynamic(id, at, 1.0, physics2d.Box{half_extents = {0.1, 1.0}})
			a.velocity = {-20.0, 0.0}
			b = physics2d.make_dynamic(id + 1, near - {2.2, 0.0}, 0.2, physics2d.Circle{radius = 0.1})
			b.velocity = {40.0, 0.0}
			b.is_bullet = true
		}
		physics2d.add_body(w, a)
		physics2d.add_body(w, b)
	}
}

@(private)
hash_2d :: proc(w: ^physics2d.World) -> u64 {
	h := HASH_START
	for &body in w.bodies {
		mix(
			&h,
			body.position.x,
			body.position.y,
			body.velocity.x,
			body.velocity.y,
			body.angle,
			body.angular_velocity,
			body.sleep_timer,
			f64(int(body.is_sleeping)),
		)
	}
	return h
}
