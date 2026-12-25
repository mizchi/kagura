package tests

import "../physics2d"
import "../vector"
import "core:mem"
import "core:testing"

@(private = "file")
DT :: 1.0 / 60.0

@(private = "file")
GRAVITY :: physics2d.Vec2{0.0, -9.8}

@(private = "file")
BALL :: physics2d.Circle{radius = 0.5}

@(private = "file")
run :: proc(w: ^physics2d.World, frames: int) {
	for _ in 0 ..< frames {
		physics2d.step(w, DT)
	}
}

// A floor whose top is at y = 0.
@(private = "file")
add_floor :: proc(w: ^physics2d.World) {
	physics2d.add_body(w, physics2d.make_static(0, {0.0, -0.5}, physics2d.Box{half_extents = {10.0, 0.5}}))
}

@(private = "file")
add_dynamic :: proc(w: ^physics2d.World, id: i32, position: physics2d.Vec2, collider: physics2d.Collider, velocity := physics2d.Vec2{}) -> ^physics2d.Rigid_Body {
	physics2d.add_body(w, physics2d.make_dynamic(id, position, 1.0, collider))
	body := &w.bodies[len(w.bodies) - 1]
	body.velocity = velocity
	body.restitution = 0.0
	return body
}

@(test)
only_dynamic_bodies_fall :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 4.0)
	defer physics2d.destroy_world(&w)
	add_dynamic(&w, 0, {0.0, 0.0}, BALL).linear_damping = 0.0
	physics2d.add_body(&w, physics2d.make_kinematic(1, {5.0, 5.0}, BALL))
	physics2d.add_body(&w, physics2d.make_static(2, {9.0, 5.0}, BALL))
	run(&w, 60)
	testing.expect(t, abs(physics2d.get_body(&w, 0).velocity.y - -9.8) < 1.0e-9)
	testing.expect_value(t, physics2d.get_body(&w, 1).position, physics2d.Vec2{5.0, 5.0})
	testing.expect_value(t, physics2d.get_body(&w, 2).position, physics2d.Vec2{9.0, 5.0})
}

@(test)
a_force_lasts_one_step :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, {}, 4.0)
	defer physics2d.destroy_world(&w)
	add_dynamic(&w, 0, {}, BALL).linear_damping = 0.0
	physics2d.apply_force(physics2d.get_body(&w, 0), {60.0, 0.0})
	run(&w, 3)
	testing.expect(t, abs(physics2d.get_body(&w, 0).velocity.x - 1.0) < 1.0e-9)
}

@(test)
elastic_bodies_bounce_apart :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, {}, 10.0)
	defer physics2d.destroy_world(&w)
	add_dynamic(&w, 0, {-0.5, 0.0}, physics2d.Circle{radius = 1.0}, {2.0, 0.0}).restitution = 1.0
	add_dynamic(&w, 1, {0.5, 0.0}, physics2d.Circle{radius = 1.0}, {-2.0, 0.0}).restitution = 1.0
	physics2d.step(&w, DT)
	testing.expect(t, physics2d.get_body(&w, 0).velocity.x < 0.0)
	testing.expect(t, physics2d.get_body(&w, 1).velocity.x > 0.0)
}

@(test)
friction_slows_a_sliding_box :: proc(t: ^testing.T) {
	slide :: proc(friction: f64) -> f64 {
		w: physics2d.World
		physics2d.init_world(&w, GRAVITY, 4.0)
		defer physics2d.destroy_world(&w)
		add_floor(&w)
		w.bodies[0].friction = friction
		add_dynamic(&w, 1, {0.0, 0.5}, physics2d.Oriented_Box{half_extents = {0.5, 0.5}}, {3.0, 0.0}).friction = friction
		run(&w, 60)
		return physics2d.get_body(&w, 1).position.x
	}
	testing.expect(t, slide(0.8) < 1.0)
	testing.expect(t, slide(0.0) > 2.5)
}

@(test)
a_stack_stands :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 4.0)
	defer physics2d.destroy_world(&w)
	add_floor(&w)
	for i in i32(1) ..= 3 {
		add_dynamic(&w, i, {0.0, f64(i) * 1.5}, physics2d.Box{half_extents = {0.5, 0.5}})
	}
	run(&w, 180)
	for i in i32(1) ..= 3 {
		box := physics2d.get_body(&w, i)
		testing.expect(t, vector.length(box.velocity) < 1.0)
		testing.expectf(t, abs(box.position.y - (f64(i) - 0.5)) < 0.1, "box %d is at %v", i, box.position)
	}
	testing.expect_value(t, physics2d.contact_count(&w), 3)
}

@(test)
a_resting_ball_sleeps_until_something_lands_on_it :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 4.0)
	defer physics2d.destroy_world(&w)
	add_floor(&w)
	add_dynamic(&w, 1, {0.0, 1.0}, BALL)
	run(&w, 300)
	testing.expect(t, physics2d.get_body(&w, 1).is_sleeping)
	asleep_at := physics2d.get_body(&w, 1).position
	run(&w, 10)
	testing.expect_value(t, physics2d.get_body(&w, 1).position, asleep_at)

	add_dynamic(&w, 2, {0.1, 3.0}, BALL, {0.0, -5.0})
	woke := false
	for _ in 0 ..< 30 {
		physics2d.step(&w, DT)
		woke ||= !physics2d.get_body(&w, 1).is_sleeping
	}
	testing.expect(t, woke)
}

// Rolling without slipping, a solid disc gains 2/3 of the pull along the floor.
@(test)
a_sleeping_ball_rolls_when_gravity_turns :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, {0.0, -20.0}, 2.0)
	defer physics2d.destroy_world(&w)
	add_floor(&w)
	ball := add_dynamic(&w, 1, {0.0, 0.5}, BALL)
	ball.linear_damping, ball.angular_damping = 0.0, 0.0
	run(&w, 90)
	testing.expect(t, ball.is_sleeping)
	w.gravity.x = 4.0
	run(&w, 60)
	expected := 4.0 * 2.0 / 3.0
	testing.expectf(t, abs(ball.velocity.x - expected) < expected * 0.05, "speed %v", ball.velocity.x)
}

@(test)
a_sleeping_ball_moves_when_given_a_velocity :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 4.0)
	defer physics2d.destroy_world(&w)
	add_floor(&w)
	ball := add_dynamic(&w, 1, {0.0, 0.5}, BALL)
	run(&w, 90)
	testing.expect(t, ball.is_sleeping)
	physics2d.set_velocity(ball, {2.0, 0.0})
	run(&w, 1)
	testing.expect(t, !ball.is_sleeping && ball.position.x > 0.02)
}

@(test)
only_a_bullet_stops_at_a_thin_wall :: proc(t: ^testing.T) {
	fire :: proc(bullet: bool) -> f64 {
		w: physics2d.World
		physics2d.init_world(&w, {}, 10.0)
		defer physics2d.destroy_world(&w)
		physics2d.add_body(&w, physics2d.make_static(0, {2.0, 0.0}, physics2d.Box{half_extents = {0.05, 5.0}}))
		add_dynamic(&w, 1, {}, physics2d.Circle{radius = 0.3}, {1000.0, 0.0}).is_bullet = bullet
		physics2d.step(&w, DT)
		return physics2d.get_body(&w, 1).position.x
	}
	testing.expect(t, fire(true) < 2.0)
	testing.expect(t, fire(false) > 2.0)
}

@(test)
a_bullet_hits_what_is_in_its_way :: proc(t: ^testing.T) {
	for shape in ([?]physics2d.Collider{BALL, physics2d.Box{half_extents = {0.5, 0.5}}, physics2d.Oriented_Box{half_extents = {0.5, 0.5}}}) {
		for speed in ([?]f64{40.0, 200.0, 1000.0}) {
			for flees in ([?]bool{false, true}) {
				w: physics2d.World
				physics2d.init_world(&w, {}, 2.0)
				defer physics2d.destroy_world(&w)
				target_speed := speed * 0.5 if flees else 0.0
				add_dynamic(&w, 1, {5.0, 0.0}, shape, {target_speed, 0.0})
				add_dynamic(&w, 2, {}, BALL, {speed, 0.0}).is_bullet = true
				for &body in w.bodies {
					body.restitution, body.linear_damping = 0.5, 0.0
				}
				run(&w, 60)
				// Equal masses: the bullet keeps a quarter of the difference.
				difference := speed - target_speed
				target, bullet := w.bodies[0].velocity.x - target_speed, w.bodies[1].velocity.x - target_speed
				testing.expectf(t, abs(bullet - difference * 0.25) < 0.01 * speed, "%v at %v: the bullet has %v", shape, speed, bullet)
				testing.expectf(t, abs(target - difference * 0.75) < 0.01 * speed, "%v at %v: the target has %v", shape, speed, target)
			}
		}
	}
}

@(test)
a_bullet_slides_over_a_tiled_floor :: proc(t: ^testing.T) {
	for speed in ([?]f64{60.0, 150.0}) {
		for height in ([?]f64{0.5, 1.5}) { // on the floor, and dropped onto it
			w: physics2d.World
			physics2d.init_world(&w, GRAVITY, 2.0)
			defer physics2d.destroy_world(&w)
			for i in i32(0) ..< 80 {
				physics2d.add_body(&w, physics2d.make_static(i + 1, {f64(i) * 4.0, -0.5}, physics2d.Box{half_extents = {2.0, 0.5}}))
			}
			bullet := add_dynamic(&w, 0, {0.0, height}, BALL, {speed, 0.0})
			bullet.is_bullet, bullet.friction = true, 0.0
			run(&w, 60)
			testing.expectf(t, bullet.position.x > 0.95 * speed, "at %v it went %v", speed, bullet.position.x)
			testing.expect(t, bullet.position.y > 0.4)
		}
	}
}

@(test)
a_distance_joint_keeps_its_length :: proc(t: ^testing.T) {
	swing_on_a_rod(t, 30.0)
	swing_on_a_rod(t, 0.0) // rigid
}

@(private = "file")
swing_on_a_rod :: proc(t: ^testing.T, hertz: f64) {
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 10.0)
	defer physics2d.destroy_world(&w)
	physics2d.add_body(&w, physics2d.make_static(0, {0.0, 5.0}, physics2d.Circle{radius = 0.1}))
	add_dynamic(&w, 1, {2.0, 5.0}, physics2d.Circle{radius = 0.2})
	physics2d.add_joint(&w, physics2d.Distance_Joint{body_a_id = 0, body_b_id = 1, rest_length = 2.0, hertz = hertz, damping_ratio = 1.0})
	lowest := 5.0
	for _ in 0 ..< 180 {
		physics2d.step(&w, DT)
		length := vector.distance(physics2d.get_body(&w, 1).position, {0.0, 5.0})
		testing.expectf(t, abs(length - 2.0) < 0.05, "the rod is %v long", length)
		lowest = min(lowest, physics2d.get_body(&w, 1).position.y)
	}
	testing.expect(t, abs(lowest - 3.0) < 0.05)
}

@(test)
a_revolute_joint_keeps_its_anchors_together :: proc(t: ^testing.T) {
	for radius in ([?]f64{0.2, 0.05}) {
		for relax in i32(0) ..= 1 {
			swing_on_a_pin(t, 30.0, radius, relax)
			swing_on_a_pin(t, 0.0, radius, relax) // rigid
		}
	}
}

@(private = "file")
swing_on_a_pin :: proc(t: ^testing.T, hertz, radius: f64, relax: i32) {
	config := physics2d.DEFAULT_SOLVER_CONFIG
	config.relax_iterations = relax
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 10.0, config)
	defer physics2d.destroy_world(&w)
	physics2d.add_body(&w, physics2d.make_static(0, {0.0, 5.0}, physics2d.Circle{radius = 0.1}))
	add_dynamic(&w, 1, {0.75, 5.0}, physics2d.Circle{radius = radius})
	physics2d.add_joint(&w, physics2d.Revolute_Joint{body_a_id = 0, body_b_id = 1, local_anchor_b = {-0.75, 0.0}, hertz = hertz, damping_ratio = 1.0})
	for _ in 0 ..< 180 {
		physics2d.step(&w, DT)
		link := physics2d.get_body(&w, 1)
		gap := vector.distance(link.position + vector.rotate({-0.75, 0.0}, link.angle), {0.0, 5.0})
		testing.expectf(t, gap < 0.05, "the gap is %v", gap)
	}
	testing.expect(t, abs(physics2d.get_body(&w, 1).angle) > 0.5)
}

@(test)
a_joint_to_a_missing_body_leaves_the_others_alone :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, {}, 1.0)
	defer physics2d.destroy_world(&w)
	physics2d.add_body(&w, physics2d.make_static(0, {}, physics2d.Circle{radius = 0.1}))
	add_dynamic(&w, 1, {3.0, 0.0}, physics2d.Circle{radius = 0.1})
	physics2d.add_joint(&w, physics2d.Distance_Joint{body_a_id = 0, body_b_id = 99, rest_length = 8.0, hertz = 30.0, damping_ratio = 1.0})
	physics2d.add_joint(&w, physics2d.Distance_Joint{body_a_id = 0, body_b_id = 1, rest_length = 3.0, hertz = 30.0, damping_ratio = 1.0})
	run(&w, 240)
	testing.expect(t, abs(physics2d.get_body(&w, 1).position.x - 3.0) < 1.0e-6)
}

@(test)
bodies_are_found_by_id :: proc(t: ^testing.T) {
	w: physics2d.World
	physics2d.init_world(&w, {}, 1.0)
	defer physics2d.destroy_world(&w)
	for i in i32(0) ..< 500 {
		physics2d.add_body(&w, physics2d.make_static(i * 7 - 900, {f64(i), 0.0}, BALL))
		if i % 100 == 0 {
			testing.expect(t, physics2d.get_body(&w, i * 7 - 900) != nil)
		}
	}
	// A repeated id finds the body that had it first.
	physics2d.add_body(&w, physics2d.make_static(-900, {-1.0, 0.0}, BALL))
	for i in i32(0) ..< 500 {
		testing.expect_value(t, physics2d.get_body(&w, i * 7 - 900).position.x, f64(i))
	}
	testing.expect(t, physics2d.get_body(&w, 1) == nil)
}

@(test)
a_steady_scene_stops_allocating :: proc(t: ^testing.T) {
	counting := Counting_Allocator{context.allocator, 0}
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 1.0, allocator = counting_allocator(&counting))
	defer physics2d.destroy_world(&w)
	add_floor(&w)
	for i in i32(0) ..< 16 {
		add_dynamic(&w, i + 1, {f64(i % 4) * 1.1, 0.5 + f64(i / 4) * 1.1}, BALL)
	}
	physics2d.add_joint(&w, physics2d.Distance_Joint{body_a_id = 1, body_b_id = 2, rest_length = 1.1, hertz = 30.0, damping_ratio = 1.0})
	run(&w, 300)
	testing.expect(t, physics2d.contact_count(&w) >= 16)
	testing.expect(t, counting.count > 0)

	counting.count = 0
	{
		// A stray allocation from anywhere else would panic.
		context.allocator = mem.panic_allocator()
		context.temp_allocator = mem.panic_allocator()
		run(&w, 60)
	}
	testing.expect_value(t, counting.count, 0)
}

// What a paused game asks for.
@(test)
a_step_of_no_time_only_drops_the_forces :: proc(t: ^testing.T) {
	paused, straight: physics2d.World
	for w in ([?]^physics2d.World{&paused, &straight}) {
		physics2d.init_world(w, GRAVITY, 2.0)
		add_floor(w)
		add_dynamic(w, 1, {0.0, 0.45}, BALL)
		run(w, 1)
	}
	defer physics2d.destroy_world(&paused)
	defer physics2d.destroy_world(&straight)
	for _ in 0 ..< 3 {
		physics2d.apply_force(physics2d.get_body(&paused, 1), {50.0, 0.0})
		physics2d.step(&paused, 0.0)
		testing.expect_value(t, physics2d.get_body(&paused, 1)^, physics2d.get_body(&straight, 1)^)
	}
	run(&paused, 60)
	run(&straight, 60)
	testing.expect_value(t, physics2d.get_body(&paused, 1)^, physics2d.get_body(&straight, 1)^)
	testing.expect(t, abs(physics2d.get_body(&paused, 1).position.y - 0.5) < 0.02)
}

@(test)
contacts_at_0_hertz_are_rigid :: proc(t: ^testing.T) {
	config := physics2d.DEFAULT_SOLVER_CONFIG
	config.contact_hertz = 0.0
	w: physics2d.World
	physics2d.init_world(&w, GRAVITY, 2.0, config)
	defer physics2d.destroy_world(&w)
	add_floor(&w)
	add_dynamic(&w, 1, {-3.0, 0.6}, BALL)
	add_dynamic(&w, 2, {3.0, 0.4}, BALL)
	run(&w, 120)
	// They hold a body up, and leave one that starts in the floor where it is.
	testing.expect(t, abs(physics2d.get_body(&w, 1).position.y - 0.5) < 0.05)
	testing.expect(t, abs(physics2d.get_body(&w, 2).position.y - 0.4) < 1.0e-9)
}
