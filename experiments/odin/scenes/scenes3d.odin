package scenes

import "../collision3d"
import "../math3d"
import "../physics3d"
import "core:math"

@(private)
Vec3 :: physics3d.Vec3

// The first five are the fixtures of `core/physics3d/bench_fixtures.mbt`. As in 2D, the
// rest reach what those do not.
Kind_3D :: enum {
	Pile,
	Scatter,
	Resting,
	Rope,
	Ball_Chain,
	Boxes,
	Tumble,
	Bullets,
	Walls,
	Slide,
	Relax,
	Overlap,
	Lean,
	Rigid,
	Hit,
	Stacks,
}

@(private)
drive_3d :: proc(w: ^physics3d.World, kind: Kind_3D, frame: i32) {
	#partial switch kind {
	case .Boxes, .Relax:
		if body := physics3d.get_body(w, 0); body != nil {
			physics3d.apply_force(body, {6.0 if frame % 40 < 20 else -6.0, 0.0, 2.0})
		}
	case .Tumble:
		if frame % 50 == 0 {
			if body := physics3d.get_body(w, frame / 50); body != nil {
				physics3d.apply_impulse(body, {1.5, 4.0, -1.0})
			}
		}
		if frame % 30 < 10 {
			w.bodies[6].torque = {0.5, 1.0, -0.3}
		}
	case .Lean:
		// Everything is asleep by now, and has to wake and roll.
		if frame == 60 {
			w.gravity = {2.0, -9.8, 1.0}
		}
	case .Rigid:
		// A paused game: no time passes, and the force is gone after it.
		if frame % 40 == 20 {
			if body := physics3d.get_body(w, 0); body != nil {
				physics3d.apply_force(body, {200.0, 0.0, 0.0})
			}
			physics3d.step(w, 0.0)
		}
	}
}

@(private)
build_3d :: proc(w: ^physics3d.World, kind: Kind_3D, count: i32) {
	config := physics3d.DEFAULT_SOLVER_CONFIG
	#partial switch kind {
	case .Relax:
		config.velocity_iterations = 2
		config.relax_iterations = 1
	case .Rigid:
		config.contact_hertz = 0.0
	}
	physics3d.init_world(w, {0.0, -9.8, 0.0}, 1.0, config)
	switch kind {
	case .Pile:
		build_pile_3d(w, count)
	case .Scatter:
		build_scatter_3d(w, count)
	case .Resting, .Lean:
		build_resting_3d(w, count)
	case .Rope:
		build_chain_3d(w, count)
		for i in 0 ..< count - 1 {
			physics3d.add_joint(w, physics3d.Distance_Joint {
				body_a_id     = i,
				body_b_id     = i + 1,
				rest_length   = CHAIN_LINK,
				hertz         = 60.0,
				damping_ratio = 1.0,
			})
		}
	case .Ball_Chain:
		build_chain_3d(w, count)
		for i in 0 ..< count - 1 {
			physics3d.add_joint(w, physics3d.Ball_Joint {
				body_a_id      = i,
				body_b_id      = i + 1,
				local_anchor_a = {CHAIN_LINK * 0.5, 0.0, 0.0},
				local_anchor_b = {-CHAIN_LINK * 0.5, 0.0, 0.0},
				hertz          = 60.0,
				damping_ratio  = 1.0,
			})
		}
	case .Boxes:
		build_boxes_3d(w, count)
	case .Tumble:
		build_tumble_3d(w, count)
	case .Bullets:
		build_bullets_3d(w, count)
	case .Walls:
		build_walls_3d(w, count)
	case .Slide:
		build_slide_3d(w, count)
	case .Overlap:
		build_overlap_3d(w, count)
	case .Relax:
		build_tumble_3d(w, count)
		add_joint_of_each_kind_3d(w, 20.0, 30.0)
	case .Rigid:
		build_tumble_3d(w, count)
		// To a body that does not exist: it must not disturb the joints after it.
		physics3d.add_joint(w, physics3d.Distance_Joint{body_a_id = 0, body_b_id = -1, rest_length = 5.0, hertz = 30.0, damping_ratio = 1.0})
		physics3d.add_joint(w, physics3d.Ball_Joint{body_a_id = -1, body_b_id = 0, hertz = 30.0, damping_ratio = 1.0})
		add_joint_of_each_kind_3d(w, 0.0, 0.0)
	case .Hit:
		add_falling_ball_3d(w, count, 0.3)
		build_resting_3d(w, count)
		for &body in w.bodies[2:] {
			body.angular_velocity.y = 0.4 // still turning when they fall asleep
		}
		add_falling_ball_3d(w, count + 1, 3.0)
	case .Stacks:
		build_stacks_3d(w, count)
	}
}

// Lands when the others have been asleep for a while. One comes before them in the order
// of the bodies and one after them.
@(private)
add_falling_ball_3d :: proc(w: ^physics3d.World, id: i32, x: f64) {
	ball := physics3d.make_dynamic(id, {x, 6.0, 0.2}, 5.0, physics3d.Sphere{radius = 0.6})
	ball.velocity = {0.0, 2.0, 0.0}
	physics3d.add_body(w, ball)
}

@(private)
add_joint_of_each_kind_3d :: proc(w: ^physics3d.World, distance_hertz, ball_hertz: f64) {
	physics3d.add_joint(w, physics3d.Distance_Joint {
		body_a_id      = 0,
		body_b_id      = 1,
		local_anchor_a = {0.2, 0.1, -0.1},
		local_anchor_b = {0.0, 0.2, 0.1},
		rest_length    = 1.5,
		hertz          = distance_hertz,
		damping_ratio  = 0.7,
	})
	physics3d.add_joint(w, physics3d.Ball_Joint {
		body_a_id      = 5,
		body_b_id      = 6,
		local_anchor_a = {0.7, 0.0, 0.1},
		local_anchor_b = {-0.7, 0.1, 0.0},
		hertz          = ball_hertz,
		damping_ratio  = 1.0,
	})
}

@(private)
next_vec3 :: proc(j: ^Jitter) -> Vec3 {
	x := next_signed(j)
	y := next_signed(j)
	z := next_signed(j)
	return {x, y, z}
}

@(private)
next_rotation :: proc(j: ^Jitter) -> physics3d.Quaternion {
	axis := next_vec3(j)
	return math3d.from_axis_angle(axis, next_signed(j) * 3.0)
}

@(private)
cube_side :: proc(count: i32) -> i32 {
	side: i32 = 1
	for side * side * side < count {
		side += 1
	}
	return side
}

@(private)
ball :: proc(id: i32, position: Vec3) -> physics3d.Rigid_Body {
	return physics3d.make_dynamic(id, position, 1.0, physics3d.Sphere{radius = RADIUS})
}

@(private)
add_static_box_3d :: proc(w: ^physics3d.World, id: i32, center, half_extents: Vec3) {
	physics3d.add_body(w, physics3d.make_static(id, center, physics3d.Aligned_Box{half_extents = half_extents}))
}

// A floor and four walls.
@(private)
add_container_3d :: proc(w: ^physics3d.World, span: f64) {
	margin, height, offset := span * 0.5 + 2.0, span * 0.5 + 1.0, span * 0.5 + 0.5
	add_static_box_3d(w, STATIC_ID, {0.0, -0.5, 0.0}, {margin, 0.5, margin})
	add_static_box_3d(w, STATIC_ID + 1, {-offset, height, 0.0}, {0.5, height, offset})
	add_static_box_3d(w, STATIC_ID + 2, {offset, height, 0.0}, {0.5, height, offset})
	add_static_box_3d(w, STATIC_ID + 3, {0.0, height, -offset}, {offset, height, 0.5})
	add_static_box_3d(w, STATIC_ID + 4, {0.0, height, offset}, {offset, height, 0.5})
}

// Spheres packed shoulder to shoulder in a box.
@(private)
build_pile_3d :: proc(w: ^physics3d.World, count: i32) {
	side := cube_side(count)
	add_container_3d(w, f64(side) * PILE_SPACING)
	jitter := Jitter{0x5EED_3D01}
	middle := (f64(side) - 1.0) * 0.5
	for i in 0 ..< count {
		offset := next_vec3(&jitter) * PILE_JITTER
		position := Vec3 {
			(f64(i % side) - middle) * PILE_SPACING + offset.x,
			RADIUS + f64(i / (side * side)) * PILE_SPACING + offset.y,
			(f64(i / side % side) - middle) * PILE_SPACING + offset.z,
		}
		body := ball(i, position)
		body.friction = 0.4
		physics3d.add_body(w, body)
	}
}

// Spheres too far apart to meet: the cost of a body with no contacts.
@(private)
build_scatter_3d :: proc(w: ^physics3d.World, count: i32) {
	side := cube_side(count)
	jitter := Jitter{0x5EED_3D02}
	for i in 0 ..< count {
		x := f64(i % side) * SCATTER_SPACING + next_signed(&jitter) * PILE_JITTER
		z := f64(i / side % side) * SCATTER_SPACING + next_signed(&jitter) * PILE_JITTER
		physics3d.add_body(w, ball(i, {x, f64(i / (side * side)) * SCATTER_SPACING, z}))
	}
}

// Spheres on a floor, each touching nothing else. They fall asleep.
@(private)
build_resting_3d :: proc(w: ^physics3d.World, count: i32) {
	side := grid_columns(count)
	margin := f64(side) * RESTING_SPACING * 0.5 + 2.0
	add_static_box_3d(w, STATIC_ID, {0.0, -0.5, 0.0}, {margin, 0.5, margin})
	middle := (f64(side) - 1.0) * 0.5
	for i in 0 ..< count {
		body := ball(i, {(f64(i % side) - middle) * RESTING_SPACING, RADIUS, (f64(i / side) - middle) * RESTING_SPACING})
		body.friction = 0.4
		physics3d.add_body(w, body)
	}
}

// Body 0 is a static anchor and the rest hang from it.
@(private)
build_chain_3d :: proc(w: ^physics3d.World, count: i32) {
	physics3d.add_body(w, physics3d.make_static(0, {}, physics3d.Sphere{radius = RADIUS}))
	for i in 1 ..< count {
		physics3d.add_body(w, ball(i, {f64(i) * CHAIN_LINK, 0.0, 0.0}))
	}
}

// Axis-aligned boxes and spheres falling onto a floor and a moving belt.
@(private)
build_boxes_3d :: proc(w: ^physics3d.World, count: i32) {
	add_container_3d(w, 6.0)
	belt := physics3d.make_kinematic(STATIC_ID + 5, {-1.0, 0.6, 0.0}, physics3d.Aligned_Box{half_extents = {2.0, 0.2, 1.0}})
	belt.velocity = {1.5, 0.0, 0.4}
	belt.friction = 0.9
	physics3d.add_body(w, belt)
	jitter := Jitter{0x5EED_3D03}
	for i in 0 ..< count {
		position := Vec3{f64(i % 4) * 1.4 - 2.1, 2.0 + f64(i / 16) * 1.2, f64(i / 4 % 4) * 1.4 - 2.1}
		position += next_vec3(&jitter) * 0.15
		body: physics3d.Rigid_Body
		if i % 3 == 2 {
			body = physics3d.make_dynamic(i, position, 0.8, physics3d.Sphere{offset = {0.05, 0.0, -0.03}, radius = 0.4})
		} else {
			shape := physics3d.Aligned_Box {
				half_extents = {0.35 + 0.05 * f64(i % 4), 0.45, 0.5 - 0.04 * f64(i % 5)},
				offset       = {0.0, 0.02 * f64(i % 2), 0.0},
			}
			body = physics3d.make_dynamic(i, position, 1.0 + 0.25 * f64(i % 5), shape)
		}
		body.restitution = 0.2
		body.angular_velocity = next_vec3(&jitter) * 3.0
		physics3d.add_body(w, body)
	}
}

// Every collider at an angle: oriented boxes, spheres and axis-aligned boxes on a floor
// with a ramp. Some start faster than a contact lets them spin.
@(private)
build_tumble_3d :: proc(w: ^physics3d.World, count: i32) {
	add_container_3d(w, 7.0)
	ramp := physics3d.make_static(STATIC_ID + 5, {-1.5, 1.2, 0.0}, physics3d.Oriented_Box{half_extents = {2.0, 0.15, 3.0}})
	ramp.rotation = math3d.from_axis_angle({0.2, 0.1, 1.0}, -0.4)
	physics3d.add_body(w, ramp)
	jitter := Jitter{0x5EED_3D04}
	for i in 0 ..< count {
		position := Vec3{f64(i % 4) * 1.6 - 2.4, 3.0 + f64(i / 16) * 1.5, f64(i / 4 % 4) * 1.6 - 2.4}
		position += next_vec3(&jitter) * 0.2
		collider: physics3d.Collider
		switch i % 5 {
		case 0, 1:
			collider = physics3d.Oriented_Box{half_extents = {0.6, 0.25, 0.4}, offset = {0.05 * f64(i % 3), 0.0, 0.02}}
		case 2:
			collider = physics3d.Sphere{offset = {0.0, 0.05, 0.0}, radius = 0.31 + 0.03 * f64(i % 4)}
		case 3:
			collider = physics3d.Aligned_Box{half_extents = {0.35, 0.4, 0.3}, offset = {0.05, 0.0, 0.0}}
		case:
			collider = physics3d.Oriented_Box{half_extents = {0.3, 0.3, 0.3}}
		}
		body := physics3d.make_dynamic(i, position, 1.0, collider)
		body.rotation = next_rotation(&jitter)
		body.angular_velocity = next_vec3(&jitter) * (40.0 if i % 8 == 0 else 2.0)
		body.friction = 0.5
		physics3d.add_body(w, body)
	}
}

// Bullets fired at a thin wall, through two spheres or plates coming the other way. The
// farther one comes first in the order of the bodies, and both are within one substep.
@(private)
build_bullets_3d :: proc(w: ^physics3d.World, count: i32) {
	add_static_box_3d(w, STATIC_ID, {4.0, 0.0, 0.0}, {0.05, 60.0, 5.0})
	jitter := Jitter{0x5EED_3D05}
	for i in 0 ..< count {
		row := i / 3
		y := f64(row) * 1.5
		body: physics3d.Rigid_Body
		if i % 3 == 0 {
			shape: physics3d.Collider = physics3d.Sphere{offset = {0.02, 0.0, 0.03}, radius = 0.1}
			if row % 5 == 4 { // only spheres are swept as bullets
				shape = physics3d.Aligned_Box{half_extents = {0.1, 0.1, 0.1}}
			}
			body = physics3d.make_dynamic(i, {-6.0, y, 0.0}, 0.2, shape)
			body.is_bullet = true
			physics3d.apply_impulse(&body, next_vec3(&jitter) * {10.0, 0.5, 0.5} * 0.2 + {8.0, 0.0, 0.0})
		} else {
			// Every fourth row stands clear of the bullet's way.
			far := i % 3 == 1
			at := Vec3{0.5 if far else 0.4, y + (0.7 if row % 4 == 3 else 0.0), 0.0}
			if row % 2 == 0 {
				at.z = 0.3 if far else -0.31
				body = physics3d.make_dynamic(i, at, 2.0, physics3d.Sphere{offset = {0.0, 0.05, 0.0}, radius = 0.3})
			} else {
				body = physics3d.make_dynamic(i, at, 2.0, physics3d.Aligned_Box{half_extents = {0.03, 0.4, 0.4}, offset = {0.0, 0.1, 0.0}})
			}
			body.velocity = {-3.0, 0.0, 0.0}
		}
		physics3d.add_body(w, body)
	}
}

// Bodies of every shape, some of them bullets, flying back and forth between a straight
// and a leaning wall that they would jump over in one substep.
@(private)
build_walls_3d :: proc(w: ^physics3d.World, count: i32) {
	add_static_box_3d(w, STATIC_ID, {5.0, 40.0, 0.0}, {0.02, 80.0, 40.0})
	leaning := physics3d.make_static(
		STATIC_ID + 1,
		{-5.0, 40.0, 0.0},
		physics3d.Oriented_Box{half_extents = {0.02, 80.0, 40.0}, offset = {0.1, 0.0, 0.0}},
	)
	leaning.rotation = math3d.from_axis_angle({0.1, 0.3, 1.0}, 0.05)
	leaning.restitution = 0.9
	physics3d.add_body(w, leaning)
	// Only static boxes are closed to fast bodies: this one lets some through.
	sliding := physics3d.make_kinematic(STATIC_ID + 2, {2.5, 40.0, 0.0}, physics3d.Aligned_Box{half_extents = {0.02, 80.0, 40.0}})
	sliding.velocity = {0.0, 0.0, 1.0}
	physics3d.add_body(w, sliding)

	// Two planks side by side, and what falls on their seam meets both at once.
	for i in i32(0) ..< 2 {
		plank := physics3d.make_static(STATIC_ID + 3 + i, {0.0, -20.0, f64(i) * 2.0 - 1.0}, physics3d.Aligned_Box{half_extents = {60.0, 0.1, 1.0}})
		plank.restitution = 0.2 * f64(i)
		physics3d.add_body(w, plank)
	}
	for kind in i32(0) ..< 3 {
		body := physics3d.make_dynamic(1000 + kind, {f64(kind) * 2.0, -18.0, 0.0}, 1.0, shape_of_kind(kind, {0.3, 0.3, 0.3}))
		body.velocity = {0.0, -90.0, 0.0}
		physics3d.add_body(w, body)
		// Slides on one plank fast enough to be swept.
		body.id += 10
		body.position = {-40.0, -19.6, f64(kind) * 0.7 - 1.7}
		body.velocity = {60.0, 0.0, 0.0}
		body.restitution = 0.0
		physics3d.add_body(w, body)
		// Meets two faces of a post at the same time.
		add_static_box_3d(w, STATIC_ID + 5 + kind, {0.0, f64(kind) * 3.0, 0.0}, {0.5, 1.0, 0.5})
		body.id += 10
		body.position = {-3.0, f64(kind) * 3.0, -3.0}
		body.velocity = {100.0, 0.0, 100.0}
		body.restitution = 0.6
		body.rotation = math3d.from_axis_angle(math3d.UNIT_Y, math.PI)
		physics3d.add_body(w, body)
	}

	jitter := Jitter{0x5EED_3D06}
	for i in 0 ..< count {
		position := Vec3{0.0, 20.0 + f64(i / 4) * 2.0, f64(i % 4) * 2.0}
		body := physics3d.make_dynamic(i, position, 1.0, shape_of_kind(i % 3, {0.3, 0.2, 0.25}))
		body.rotation = next_rotation(&jitter)
		body.velocity = next_vec3(&jitter) * 150.0
		body.angular_velocity = next_vec3(&jitter) * 5.0
		body.restitution = 0.5 + 0.1 * f64(i % 5)
		body.is_bullet = i % 4 == 0
		physics3d.add_body(w, body)
	}
}

// Bodies of every shape, some of them bullets, racing over the tiles of a walled floor. In
// a gap hardly wider than they are, a few others meet more walls in a substep than are
// looked at.
@(private)
build_slide_3d :: proc(w: ^physics3d.World, count: i32) {
	for i in i32(0) ..< 8 {
		tile := physics3d.make_static(STATIC_ID + i, {f64(i) * 4.0 - 14.0, -0.5, 0.0}, shape_of_kind(1 + i % 2, {2.0, 0.5, 6.0}))
		tile.friction = 0.0
		physics3d.add_body(w, tile)
	}
	for i in i32(0) ..< 2 {
		side := f64(i) * 2.0 - 1.0
		add_static_box_3d(w, STATIC_ID + 10 + i, {16.02 * side, 5.0, 0.0}, {0.02, 5.0, 6.0})
		add_static_box_3d(w, STATIC_ID + 12 + i, {0.0, 5.0, 6.02 * side}, {16.0, 5.0, 0.02})
		wall := physics3d.make_static(STATIC_ID + 14 + i, {30.0 + 0.45 * side, 0.0, 0.0}, physics3d.Aligned_Box{half_extents = {0.1, 5.0, 5.0}})
		wall.restitution = 1.0
		physics3d.add_body(w, wall)
	}
	for kind in i32(0) ..< 3 {
		body := physics3d.make_dynamic(1000 + kind, {30.0, 0.0, f64(kind) * 2.0}, 1.0, shape_of_kind(kind, {0.3, 0.3, 0.3}))
		body.velocity = {400.0, 0.0, 3.0}
		body.restitution = 1.0
		physics3d.add_body(w, body)
	}

	// Small bullets that in one substep reach a wall and a ball behind it, a ball and the wall
	// behind it, and a ball that has a velocity but does not move.
	add_static_box_3d(w, STATIC_ID + 16, {20.0, 40.0, 0.0}, {0.05, 5.0, 5.0})
	for i in i32(0) ..< 3 {
		y := f64(i) * 3.0 + 37.0
		bullet := physics3d.make_dynamic(1020 + i, {0.5, y, 0.0}, 0.2, physics3d.Sphere{radius = 0.06})
		bullet.is_bullet = true
		bullet.velocity = {300.0, 0.0, 0.0}
		physics3d.add_body(w, bullet)
		target := physics3d.make_dynamic(1010 + i, {20.5 - f64(i), y, 0.0}, 1.0, physics3d.Sphere{radius = 0.3})
		if i == 2 {
			target = physics3d.make_kinematic(1012, {10.0, y, 0.0}, physics3d.Sphere{radius = 0.3})
			target.velocity = {-90.0, 0.0, 0.0}
		}
		physics3d.add_body(w, target)
	}

	// Just before the edge of a tile, and more or less deep in the one they are on.
	for i in i32(0) ..< 5 {
		body := physics3d.make_dynamic(1030 + i, {f64(i) * 4.0 - 12.4, 0.288 - 0.002 * f64(i), 5.0}, 1.0, shape_of_kind(1 + i % 2, {0.3, 0.3, 0.3}))
		body.velocity = {60.0, 0.0, 0.0}
		body.friction = 0.0
		physics3d.add_body(w, body)
	}

	jitter := Jitter{0x5EED_3D08}
	for i in 0 ..< count {
		position := Vec3{f64(i % 6) * 4.0 - 10.0, 0.295 + f64(i / 12), f64(i / 6 % 2) * 4.0 - 2.0}
		size := 0.06 if i % 8 == 7 else 0.3
		body := physics3d.make_dynamic(i, position, 1.0, shape_of_kind(i % 3, size))
		body.velocity = next_vec3(&jitter) * {500.0 if i % 2 == 0 else 120.0, 0.0, 20.0}
		body.friction = 0.1 * f64(i % 4)
		body.restitution = 0.25 * f64(i % 5)
		body.is_bullet = i % 2 == 0
		physics3d.add_body(w, body)
	}
}

// Boxes on boxes, five high: cubes that are exactly straight, turned at random, and turned by
// an eighth in turn, whose faces share an octagon, and crossed planks. Half of the stacks stand
// on a floor that comes before them in the order of the bodies, the others on one after them.
// At the ends of the floors, other boxes slide, tip, spin, land and lie across a ridge, and two
// that do not turn slide and slip off the ridge.
@(private)
build_stacks_3d :: proc(w: ^physics3d.World, count: i32) {
	rows := f64((count + 19) / 20)
	add_static_box_3d(w, STATIC_ID, {-6.0, -0.5, 0.0}, {6.0, 0.5, rows * 1.5 + 6.0})
	jitter := Jitter{0x5EED_3D09}
	for i in 0 ..< count {
		column, level := i / 5, i % 5
		half_extents := Vec3{0.5, 0.5, 0.5}
		position := Vec3{f64(column % 4) * 3.0 - 4.5, 0.495 + f64(level) * 0.995, (f64(column / 4) - (rows - 1.0) * 0.5) * 3.0}
		aside := next_vec3(&jitter) * {0.1, 0.0, 0.1}
		angle := next_signed(&jitter) * 0.4
		switch column % 4 {
		case 0:
			angle, aside = 0.0, 0.0
		case 2:
			angle = f64(level % 2) * math.PI * 0.25
		case 3:
			angle = f64(level % 2) * math.PI * 0.5
			half_extents = {1.2, 0.5, 0.3}
		}
		add_box_3d(w, i, position + aside, half_extents, math3d.UNIT_Y, angle)
	}
	end := rows * 1.5 + 3.0
	for side in i32(0) ..< 2 {
		x, id := f64(side) * 12.0 - 10.0, 1000 + side * 10
		add_box_3d(w, id, {x, 0.495, -end}, {0.5, 0.5, 0.5}, math3d.UNIT_Y, 0.3).velocity = {5.0, 0.0, 0.0}
		add_box_3d(w, id + 1, {x, 0.995, 1.5 - end}, {0.25, 1.0, 0.25}, math3d.UNIT_Y, 0.0).velocity = {4.0, 0.0, 0.0}
		add_box_3d(w, id + 2, {x, 0.495, end}, {0.5, 0.5, 0.5}, math3d.UNIT_Y, 0.0).angular_velocity = {0.0, 9.0, 0.0}
		add_box_3d(w, id + 3, {x + 2.0, 1.5, end}, {0.5, 0.4, 0.3}, {0.6, 0.0, 0.8}, 0.7)
		ridge := add_box_3d(w, id + 4, {x + 6.0, 0.0, end}, {0.5, 0.5, 2.0}, math3d.UNIT_Z, math.PI * 0.25)
		ridge.type, ridge.inv_mass, ridge.inv_inertia = .Static, 0.0, 0.0
		add_box_3d(w, id + 5, {x + 6.02, 1.5, end + 0.1}, {2.0, 0.4, 0.4}, math3d.UNIT_X, math.PI * 0.25)
		for i in i32(0) ..< 2 {
			at := Vec3{x + 3.0, 0.29, -end} if i == 0 else Vec3{x + 6.1, 1.4, end + 1.5}
			crate := physics3d.make_dynamic(id + 6 + i, at, 1.0, physics3d.Aligned_Box{half_extents = {0.3, 0.3, 0.25}})
			crate.velocity = {2.0 * f64(1 - i), 0.0, 0.5}
			physics3d.add_body(w, crate)
		}
	}
	floor := physics3d.make_static(STATIC_ID + 1, {6.0, -0.5, 0.0}, physics3d.Oriented_Box{half_extents = {6.0, 0.5, rows * 1.5 + 6.0}})
	physics3d.add_body(w, floor)
}

// The pointer is valid until the next body is added.
@(private)
add_box_3d :: proc(w: ^physics3d.World, id: i32, position, half_extents, axis: Vec3, angle: f64) -> ^physics3d.Rigid_Body {
	body := physics3d.make_dynamic(id, position, 1.0, physics3d.Oriented_Box{half_extents = half_extents})
	body.rotation = math3d.from_axis_angle(axis, angle)
	body.friction = 0.5
	body.restitution = 0.0
	physics3d.add_body(w, body)
	return &w.bodies[len(w.bodies) - 1]
}

@(private)
shape_of_kind :: proc(kind: i32, half_extents: Vec3) -> physics3d.Collider {
	switch kind {
	case 0:
		return physics3d.Sphere{radius = half_extents.x}
	case 1:
		return physics3d.Aligned_Box{half_extents = half_extents}
	}
	return physics3d.Oriented_Box{half_extents = half_extents}
}

// Every pair of shapes, starting deep in each other, which a settled scene never reaches.
// Every fourth pair has one center and is as deep along two or three directions, so that
// the order in which they are tried decides. A spring pushes the first pairs apart.
@(private)
build_overlap_3d :: proc(w: ^physics3d.World, count: i32) {
	jitter := Jitter{0x5EED_3D07}
	for pair in 0 ..< count / 2 {
		id := pair * 2
		at := Vec3{f64(pair % 6) * 6.0, f64(pair / 6) * 6.0, 0.0}
		near := at + next_vec3(&jitter) * {0.5, 0.4, 0.45}
		wide, tall := Vec3{0.8, 0.6, 0.7}, Vec3{0.3, 0.9, 0.2}
		size_a, size_b := wide, tall
		if pair % 2 == 1 {
			size_a, size_b = tall, wide
		}
		turn_a, turn_b := next_rotation(&jitter), next_rotation(&jitter)
		if pair % 4 == 3 {
			near = at
			size_a = {0.5 if pair % 8 == 3 else 0.7, 0.5, 0.5}
			size_b = size_a
		}
		if pair % 8 == 3 {
			turn_a, turn_b = math3d.IDENTITY, math3d.from_axis_angle(math3d.UNIT_Z, math.PI)
		}
		a := physics3d.make_dynamic(id, at, 1.0, shape_of_kind(pair / 3 % 3, size_a))
		b := physics3d.make_dynamic(id + 1, near, 1.0, shape_of_kind(pair % 3, size_b))
		a.rotation, b.rotation = turn_a, turn_b
		physics3d.add_body(w, a)
		physics3d.add_body(w, b)
		if pair < 9 {
			physics3d.add_joint(w, physics3d.Distance_Joint {
				body_a_id     = id,
				body_b_id     = id + 1,
				rest_length   = 2.0,
				hertz         = 3.0,
				damping_ratio = 0.5,
			})
		}
	}
}

// Besides the state of the bodies, this covers what a ray and a sphere make of them.
@(private)
hash_3d :: proc(w: ^physics3d.World) -> u64 {
	h := HASH_START
	eye := Vec3{-3.0, 2.5, 7.0}
	for &body in w.bodies {
		mix(&h, body.position.x, body.position.y, body.position.z)
		mix(&h, body.velocity.x, body.velocity.y, body.velocity.z)
		mix(&h, body.rotation.x, body.rotation.y, body.rotation.z, body.rotation.w)
		mix(&h, body.angular_velocity.x, body.angular_velocity.y, body.angular_velocity.z)
		mix(&h, body.sleep_timer, f64(int(body.is_sleeping)))

		// Toward a point near the center of the body, so that some hit and some miss, and out
		// from inside it.
		rays := [?]collision3d.Ray {
			collision3d.make_ray(eye, body.position + {0.2, 0.25, 0.1} - eye),
			collision3d.make_ray(body.position + {0.05, 0.1, 0.02}, {0.3, 1.0, 0.2}),
		}
		for ray in rays {
			if hit, ok := physics3d.raycast(&body, ray); ok {
				mix(&h, hit.distance, hit.point.x, hit.point.y, hit.point.z)
			}
		}
		near := collision3d.Sphere{body.position + {0.5, 0.4, 0.3}, 0.3}
		mix(&h, f64(int(physics3d.overlaps_sphere(&body, near))))
	}
	return h
}
