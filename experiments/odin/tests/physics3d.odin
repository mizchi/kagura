package tests

import "../math3d"
import "../physics3d"
import "core:math"
import "core:mem"
import "core:testing"

@(private = "file")
DT :: 1.0 / 60.0

@(private = "file")
Vec3 :: physics3d.Vec3

@(private = "file")
GRAVITY :: Vec3{0.0, -9.8, 0.0}

@(private = "file")
BALL :: physics3d.Sphere{radius = 0.5}

@(private = "file")
CRATE :: physics3d.Aligned_Box{half_extents = {0.5, 0.5, 0.5}}

@(private = "file")
DIE :: physics3d.Oriented_Box{half_extents = {0.5, 0.5, 0.5}}

@(private = "file")
run :: proc(w: ^physics3d.World, frames: int) {
	for _ in 0 ..< frames {
		physics3d.step(w, DT)
	}
}

// A floor whose top is at y = 0.
@(private = "file")
add_floor :: proc(w: ^physics3d.World, thickness := 1.0) {
	floor := physics3d.Aligned_Box{half_extents = {10.0, thickness * 0.5, 10.0}}
	physics3d.add_body(w, physics3d.make_static(0, {0.0, -thickness * 0.5, 0.0}, floor))
}

@(private = "file")
add_dynamic :: proc(w: ^physics3d.World, id: i32, position: Vec3, collider: physics3d.Collider, velocity := Vec3{}) -> ^physics3d.Rigid_Body {
	physics3d.add_body(w, physics3d.make_dynamic(id, position, 1.0, collider))
	body := &w.bodies[len(w.bodies) - 1]
	body.velocity = velocity
	body.restitution = 0.0
	return body
}

@(test)
only_dynamic_solids_fall :: proc(t: ^testing.T) {
	w: physics3d.World
	physics3d.init_world(&w, GRAVITY, 4.0)
	defer physics3d.destroy_world(&w)
	add_dynamic(&w, 0, {}, BALL).linear_damping = 0.0
	physics3d.add_body(&w, physics3d.make_kinematic(1, {5.0, 5.0, 0.0}, BALL))
	physics3d.add_body(&w, physics3d.make_static(2, {9.0, 5.0, 0.0}, BALL))
	run(&w, 60)
	testing.expect(t, abs(physics3d.get_body(&w, 0).velocity.y - -9.8) < 1.0e-9)
	testing.expect_value(t, physics3d.get_body(&w, 1).position, Vec3{5.0, 5.0, 0.0})
	testing.expect_value(t, physics3d.get_body(&w, 2).position, Vec3{9.0, 5.0, 0.0})
}

@(test)
elastic_solids_bounce_apart :: proc(t: ^testing.T) {
	w: physics3d.World
	physics3d.init_world(&w, {}, 10.0)
	defer physics3d.destroy_world(&w)
	add_dynamic(&w, 0, {-0.45, 0.0, 0.0}, BALL, {2.0, 0.0, 0.0}).restitution = 1.0
	add_dynamic(&w, 1, {0.45, 0.0, 0.0}, BALL, {-2.0, 0.0, 0.0}).restitution = 1.0
	physics3d.step(&w, DT)
	testing.expect(t, physics3d.get_body(&w, 0).velocity.x < -1.0)
	testing.expect(t, physics3d.get_body(&w, 1).velocity.x > 1.0)
}

@(test)
friction_slows_a_sliding_crate :: proc(t: ^testing.T) {
	slide :: proc(friction: f64) -> f64 {
		w: physics3d.World
		physics3d.init_world(&w, GRAVITY, 4.0)
		defer physics3d.destroy_world(&w)
		add_floor(&w)
		w.bodies[0].friction = friction
		add_dynamic(&w, 1, {0.0, 0.5, 0.0}, CRATE, {3.0, 0.0, 0.0}).friction = friction
		run(&w, 60)
		return physics3d.get_body(&w, 1).position.x
	}
	testing.expect(t, slide(0.8) < 1.0)
	testing.expect(t, slide(0.0) > 2.5)
}

// Its corners hold a die down. At one point below its center friction would tip it over.
@(test)
a_die_slides_flat_and_stops_where_friction_says :: proc(t: ^testing.T) {
	for friction in ([?]f64{0.1, 0.5}) {
		w: physics3d.World
		physics3d.init_world(&w, GRAVITY, 4.0)
		defer physics3d.destroy_world(&w)
		add_floor(&w)
		w.bodies[0].friction = friction
		die := add_dynamic(&w, 1, {-6.0, 0.495, 0.0}, DIE, {3.0, 0.0, 0.0})
		die.friction = friction
		die.linear_damping = 0.0
		for _ in 0 ..< 300 {
			physics3d.step(&w, DT)
			testing.expect(t, die.position.y < 0.51)
		}
		distance := 3.0 * 3.0 / (2.0 * friction * 9.8)
		testing.expect(t, die.is_sleeping)
		testing.expectf(t, abs(die.position.x + 6.0 - distance) < distance * 0.02, "%v for %v", die.position.x + 6.0, distance)
	}
}

@(test)
friction_stops_a_die_that_spins_on_its_face :: proc(t: ^testing.T) {
	spin_after_a_second :: proc(friction: f64) -> f64 {
		w: physics3d.World
		physics3d.init_world(&w, GRAVITY, 4.0)
		defer physics3d.destroy_world(&w)
		add_floor(&w)
		w.bodies[0].friction = friction
		die := add_dynamic(&w, 1, {0.0, 0.495, 0.0}, DIE)
		die.friction = friction
		die.angular_velocity = {0.0, 6.0, 0.0}
		run(&w, 60)
		return math3d.length(die.angular_velocity)
	}
	testing.expect(t, spin_after_a_second(0.0) > 5.0)
	testing.expect(t, spin_after_a_second(0.5) < 0.05)
}

@(test)
a_die_that_lands_on_a_corner_comes_to_rest_on_a_face :: proc(t: ^testing.T) {
	for angle in ([?]f64{0.05, 0.3, 0.7}) {
		w: physics3d.World
		physics3d.init_world(&w, GRAVITY, 4.0)
		defer physics3d.destroy_world(&w)
		add_floor(&w)
		die := add_dynamic(&w, 1, {0.0, 1.5, 0.0}, DIE)
		die.rotation = math3d.from_axis_angle({0.6, 0.0, 0.8}, angle)
		run(&w, 300)
		testing.expect(t, die.is_sleeping)
		testing.expectf(t, abs(die.position.y - 0.495) < 0.005, "%v", die.position)
	}
}

// In steps this long the solver has to follow how the dice turn within one.
@(test)
stacks_of_dice_stand_and_fall_asleep :: proc(t: ^testing.T) {
	for angle in ([?]f64{0.0, 0.2, 0.4}) {
		for aside in ([?]f64{0.0, 0.05, 0.1}) {
			w: physics3d.World
			physics3d.init_world(&w, GRAVITY, 4.0)
			defer physics3d.destroy_world(&w)
			add_floor(&w)
			for i in i32(0) ..< 5 {
				side := 1.0 if i % 2 == 0 else -1.0
				die := add_dynamic(&w, i + 1, {side * aside, 0.495 + f64(i) * 0.995, side * aside * 0.5}, DIE)
				die.rotation = math3d.from_axis_angle(math3d.UNIT_Y, side * angle)
				die.friction = 0.5
			}
			w.bodies[0].friction = 0.5
			for _ in 0 ..< 90 {
				physics3d.step(&w, 1.0 / 30.0)
			}
			top := physics3d.get_body(&w, 5)
			testing.expectf(t, top.is_sleeping && top.position.y > 4.2, "%v aside and turned by %v: %v", aside, angle, top.position)
		}
	}
}

// The contact point has to be under the crate, not halfway to the middle of the floor.
@(test)
a_crate_stays_on_a_thin_floor_far_from_its_middle :: proc(t: ^testing.T) {
	for shape in ([?]physics3d.Collider{CRATE, DIE}) {
		for x in ([?]f64{-6.0, 0.0, 3.0}) {
			w: physics3d.World
			physics3d.init_world(&w, GRAVITY, 2.0)
			defer physics3d.destroy_world(&w)
			add_floor(&w, 0.25)
			add_dynamic(&w, 1, {x, 0.5, -2.0}, shape)
			run(&w, 120)
			physics3d.apply_impulse(physics3d.get_body(&w, 1), {0.0, -12.0, 0.0})
			for _ in 0 ..< 240 {
				physics3d.step(&w, DT)
				testing.expect(t, physics3d.get_body(&w, 1).position.y >= 0.4)
			}
			testing.expect(t, abs(physics3d.get_body(&w, 1).position.x - x) < 0.1)
		}
	}
}

@(test)
fast_bodies_stop_at_thin_static_boxes :: proc(t: ^testing.T) {
	turn := math3d.from_axis_angle({0.3, 1.0, 0.2}, 0.5)
	for shape in ([?]physics3d.Collider{BALL, CRATE, DIE}) {
		for rotation in ([?]physics3d.Quaternion{math3d.IDENTITY, turn}) {
			w: physics3d.World
			physics3d.init_world(&w, {}, 2.0)
			defer physics3d.destroy_world(&w)
			wall := physics3d.make_static(0, {}, physics3d.Oriented_Box{half_extents = {0.05, 6.0, 6.0}})
			wall.rotation = rotation
			wall.restitution = 0.0
			physics3d.add_body(&w, wall)
			out := math3d.rotate(rotation, -math3d.UNIT_X)
			body := add_dynamic(&w, 1, out * 1.5, shape, out * -200.0)
			for _ in 0 ..< 30 {
				physics3d.step(&w, DT)
				testing.expect(t, math3d.dot(body.position, out) > 0.5)
			}
			// It does not stick: it can still move along the wall.
			physics3d.apply_impulse(body, math3d.rotate(rotation, math3d.UNIT_Z) * 20.0)
			run(&w, 6)
			testing.expect(t, math3d.length(body.position - math3d.dot(body.position, out) * out) > 1.0)
		}
	}
}

@(test)
fast_bodies_slide_over_a_tiled_floor :: proc(t: ^testing.T) {
	for shape in ([?]physics3d.Collider{BALL, CRATE, DIE}) {
		for speed in ([?]f64{40.0, 150.0}) {
			for height in ([?]f64{0.5, 1.5}) { // on the floor, and dropped onto it
				w: physics3d.World
				physics3d.init_world(&w, GRAVITY, 2.0)
				defer physics3d.destroy_world(&w)
				for i in i32(0) ..< 80 {
					physics3d.add_body(&w, physics3d.make_static(i + 1, {f64(i) * 4.0, -0.5, 0.0}, physics3d.Aligned_Box{half_extents = {2.0, 0.5, 4.0}}))
				}
				body := add_dynamic(&w, 0, {0.0, height, 0.0}, shape, {speed, 0.0, 0.0})
				body.friction = 0.0
				for _ in 0 ..< 60 {
					physics3d.step(&w, DT)
					testing.expect(t, body.position.y > 0.4)
				}
				testing.expectf(t, body.position.x > 0.95 * speed, "%v at %v went %v", shape, speed, body.position.x)
			}
		}
	}
}

@(test)
only_a_bullet_stops_at_a_ball_in_its_way :: proc(t: ^testing.T) {
	fire :: proc(bullet: bool) -> f64 {
		w: physics3d.World
		physics3d.init_world(&w, {}, 2.0)
		defer physics3d.destroy_world(&w)
		physics3d.add_body(&w, physics3d.make_static(0, {6.0, 0.0, 0.0}, BALL))
		add_dynamic(&w, 1, {}, BALL, {1000.0, 0.0, 0.0}).is_bullet = bullet
		physics3d.step(&w, DT)
		return physics3d.get_body(&w, 1).position.x
	}
	testing.expect(t, fire(true) < 5.05) // a little way in
	testing.expect(t, fire(false) > 7.0)
}

@(test)
a_bullet_hits_what_is_in_its_way_3d :: proc(t: ^testing.T) {
	for shape in ([?]physics3d.Collider{BALL, CRATE, DIE}) {
		for speed in ([?]f64{40.0, 200.0, 1000.0}) {
			for flees in ([?]bool{false, true}) {
				w: physics3d.World
				physics3d.init_world(&w, {}, 2.0)
				defer physics3d.destroy_world(&w)
				target_speed := speed * 0.5 if flees else 0.0
				add_dynamic(&w, 1, {5.0, 0.0, 0.0}, shape, {target_speed, 0.0, 0.0})
				add_dynamic(&w, 2, {}, BALL, {speed, 0.0, 0.0}).is_bullet = true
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
a_body_spins_around_the_axes_of_the_world :: proc(t: ^testing.T) {
	w: physics3d.World
	physics3d.init_world(&w, {}, 2.0)
	defer physics3d.destroy_world(&w)
	body := add_dynamic(&w, 0, {}, BALL)
	body.rotation = math3d.from_axis_angle(math3d.UNIT_Z, math.PI / 2.0)
	body.angular_velocity = {0.0, math.PI / 2.0, 0.0}
	body.angular_damping = 0.0
	run(&w, 60)
	x, z := math3d.rotate(body.rotation, math3d.UNIT_X), math3d.rotate(body.rotation, math3d.UNIT_Z)
	testing.expect(t, math3d.length(x - math3d.UNIT_Y) < 1.0e-9)
	testing.expect(t, math3d.length(z - math3d.UNIT_X) < 1.0e-9)
}

@(test)
a_ball_rolls_down_a_ramp :: proc(t: ^testing.T) {
	w: physics3d.World
	physics3d.init_world(&w, GRAVITY, 2.0)
	defer physics3d.destroy_world(&w)
	ramp := physics3d.make_static(0, {0.0, 2.0, 0.0}, physics3d.Oriented_Box{half_extents = {2.0, 0.12, 4.0}})
	ramp.rotation = math3d.from_axis_angle(math3d.UNIT_X, 0.45)
	physics3d.add_body(&w, ramp)
	ball := add_dynamic(&w, 1, {0.0, 4.0, -2.0}, BALL)
	run(&w, 90)
	testing.expect(t, ball.position.z > 0.0 && ball.velocity.z > 0.5)
	testing.expect(t, ball.angular_velocity.x > 1.0)
	testing.expect(t, ball.position.y > 0.0)
}

// Rolling without slipping, a solid ball gains 5/7 of the pull along the floor.
@(test)
a_sleeping_solid_ball_rolls_when_gravity_turns :: proc(t: ^testing.T) {
	w: physics3d.World
	physics3d.init_world(&w, {0.0, -20.0, 0.0}, 2.0)
	defer physics3d.destroy_world(&w)
	add_floor(&w)
	ball := add_dynamic(&w, 1, {0.0, 0.5, 0.0}, BALL)
	ball.linear_damping, ball.angular_damping = 0.0, 0.0
	run(&w, 90)
	testing.expect(t, ball.is_sleeping)
	w.gravity.x = 4.0
	run(&w, 60)
	expected := 4.0 * 5.0 / 7.0
	testing.expectf(t, abs(ball.velocity.x - expected) < expected * 0.05, "speed %v", ball.velocity.x)
	testing.expect(t, abs(ball.velocity.x + ball.angular_velocity.z * 0.5) < expected * 0.05)
}

@(test)
a_sleeping_solid_wakes_when_pushed_or_hit :: proc(t: ^testing.T) {
	w: physics3d.World
	physics3d.init_world(&w, GRAVITY, 4.0)
	defer physics3d.destroy_world(&w)
	add_floor(&w)
	reserve(&w.bodies, 3) // so that `ball` stays valid
	ball := add_dynamic(&w, 1, {0.0, 0.5, 0.0}, BALL)
	rest :: proc(t: ^testing.T, w: ^physics3d.World, ball: ^physics3d.Rigid_Body) {
		run(w, 120)
		testing.expect(t, ball.is_sleeping)
		asleep_at := ball.position
		run(w, 10)
		testing.expect_value(t, ball.position, asleep_at)
	}
	rest(t, &w, ball)

	physics3d.apply_force(ball, {})
	physics3d.apply_impulse(ball, {})
	testing.expect(t, ball.is_sleeping)
	physics3d.apply_force(ball, {100.0, 0.0, 0.0})
	testing.expect(t, !ball.is_sleeping)
	run(&w, 1)
	testing.expect(t, ball.velocity.x > 0.5)
	physics3d.set_velocity(ball, {})
	ball.angular_velocity = {}
	rest(t, &w, ball)

	physics3d.apply_impulse(ball, {0.0, 1.0, 0.0})
	testing.expect(t, !ball.is_sleeping)
	rest(t, &w, ball)

	physics3d.set_velocity(ball, {1.0, 0.0, 0.0})
	testing.expect(t, !ball.is_sleeping)
	physics3d.set_velocity(ball, {})
	rest(t, &w, ball)

	add_dynamic(&w, 2, ball.position + {0.1, 3.0, 0.0}, BALL, {0.0, -5.0, 0.0})
	woke := false
	for _ in 0 ..< 30 {
		physics3d.step(&w, DT)
		woke ||= !ball.is_sleeping
	}
	testing.expect(t, woke)
}

@(private = "file")
config_with_relax :: proc(relax: i32) -> physics3d.Solver_Config {
	config := physics3d.DEFAULT_SOLVER_CONFIG
	config.relax_iterations = relax
	return config
}

// At 0 hertz both kinds of joint are rigid.
@(test)
a_solid_swings_on_a_joint_of_either_kind :: proc(t: ^testing.T) {
	for hertz in ([?]f64{30.0, 0.0}) {
		for relax in i32(0) ..= 1 {
			w: physics3d.World
			physics3d.init_world(&w, GRAVITY, 10.0, config_with_relax(relax))
			defer physics3d.destroy_world(&w)
			small := physics3d.Sphere{radius = 0.05} // easy to turn, and on a long arm
			hook := physics3d.make_static(0, {0.0, 5.0, 0.0}, physics3d.Sphere{radius = 0.1})
			physics3d.add_body(&w, hook)
			add_dynamic(&w, 1, {2.0, 5.0, 0.0}, BALL)
			hook.id, hook.position.z = 2, 5.0
			physics3d.add_body(&w, hook)
			add_dynamic(&w, 3, {0.75, 5.0, 5.0}, small)
			physics3d.add_joint(&w, physics3d.Distance_Joint{body_a_id = 0, body_b_id = 1, rest_length = 2.0, hertz = hertz, damping_ratio = 1.0})
			physics3d.add_joint(&w, physics3d.Ball_Joint{body_a_id = 2, body_b_id = 3, local_anchor_b = {-0.75, 0.0, 0.0}, hertz = hertz, damping_ratio = 1.0})
			rod_lowest, link_lowest := 5.0, 5.0
			for _ in 0 ..< 180 {
				physics3d.step(&w, DT)
				rod := physics3d.get_body(&w, 1).position
				testing.expect(t, abs(math3d.length(rod - {0.0, 5.0, 0.0}) - 2.0) < 0.05)
				link := physics3d.get_body(&w, 3)
				end := link.position + math3d.rotate(link.rotation, {-0.75, 0.0, 0.0})
				testing.expect(t, math3d.length(end - {0.0, 5.0, 5.0}) < 0.05)
				rod_lowest, link_lowest = min(rod_lowest, rod.y), min(link_lowest, link.position.y)
			}
			testing.expect(t, abs(rod_lowest - 3.0) < 0.05)
			testing.expect(t, link_lowest < 4.3)
		}
	}
}

@(test)
joints_turn_their_anchors_with_the_bodies :: proc(t: ^testing.T) {
	anchor_a, anchor_b := Vec3{1.0, 2.0, 3.0}, Vec3{-0.3, 0.2, 0.4}
	turn_a := math3d.from_axis_angle({1.0, 2.0, 3.0}, 0.7)
	turn_b := math3d.from_axis_angle({-2.0, 1.0, 0.5}, 1.9)
	for gap in ([?]f64{0.0, 0.5}) {
		w: physics3d.World
		physics3d.init_world(&w, {}, 2.0)
		defer physics3d.destroy_world(&w)
		base := physics3d.make_static(0, {}, physics3d.Sphere{radius = 0.1})
		base.rotation = turn_a
		physics3d.add_body(&w, base)
		start := math3d.rotate(turn_a, anchor_a) - math3d.rotate(turn_b, anchor_b) + {0.0, 0.0, gap}
		body := add_dynamic(&w, 1, start, physics3d.Sphere{radius = 0.2})
		body.rotation = turn_b
		if gap == 0.0 {
			physics3d.add_joint(&w, physics3d.Ball_Joint{0, 1, anchor_a, anchor_b, 30.0, 1.0})
		} else {
			physics3d.add_joint(&w, physics3d.Distance_Joint{0, 1, anchor_a, anchor_b, gap, 30.0, 1.0})
		}
		// The joint is satisfied from the start, so nothing has to move.
		run(&w, 60)
		testing.expect(t, math3d.length(body.position - start) < 1.0e-9)
	}
}

@(test)
a_steady_3d_scene_stops_allocating :: proc(t: ^testing.T) {
	counting := Counting_Allocator{context.allocator, 0}
	w: physics3d.World
	physics3d.init_world(&w, GRAVITY, 1.0, allocator = counting_allocator(&counting))
	defer physics3d.destroy_world(&w)
	add_floor(&w)
	shapes := [?]physics3d.Collider{BALL, CRATE, DIE}
	for i in i32(0) ..< 24 {
		position := Vec3{f64(i % 3), f64(i / 9), f64(i / 3 % 3)} * 1.1 + {0.0, 0.5, 0.0}
		add_dynamic(&w, i + 1, position, shapes[i % 3]).is_bullet = i % 6 == 0
	}
	physics3d.add_joint(&w, physics3d.Distance_Joint{body_a_id = 1, body_b_id = 2, rest_length = 1.1, hertz = 30.0, damping_ratio = 1.0})
	physics3d.add_joint(&w, physics3d.Ball_Joint{body_a_id = 4, body_b_id = 5, local_anchor_a = {0.55, 0.0, 0.0}, local_anchor_b = {-0.55, 0.0, 0.0}, hertz = 30.0, damping_ratio = 1.0})
	// A sleeping scene would skip most of the work.
	keep_awake :: proc(w: ^physics3d.World) {
		for &body in w.bodies {
			physics3d.wake(&body)
		}
	}
	for _ in 0 ..< 300 {
		keep_awake(&w)
		run(&w, 1)
	}
	testing.expectf(t, physics3d.contact_count(&w) >= 24, "%v contacts", physics3d.contact_count(&w))
	testing.expect(t, counting.count > 0)

	counting.count = 0
	{
		// A stray allocation from anywhere else would panic.
		context.allocator = mem.panic_allocator()
		context.temp_allocator = mem.panic_allocator()
		for _ in 0 ..< 60 {
			keep_awake(&w)
			run(&w, 1)
		}
	}
	testing.expect_value(t, counting.count, 0)
}

// What a paused game asks for.
@(test)
a_3d_step_of_no_time_only_drops_the_forces :: proc(t: ^testing.T) {
	paused, straight: physics3d.World
	for w in ([?]^physics3d.World{&paused, &straight}) {
		physics3d.init_world(w, GRAVITY, 2.0)
		add_floor(w)
		add_dynamic(w, 1, {0.0, 0.45, 0.0}, BALL)
		run(w, 1)
	}
	defer physics3d.destroy_world(&paused)
	defer physics3d.destroy_world(&straight)
	for _ in 0 ..< 3 {
		physics3d.apply_force(physics3d.get_body(&paused, 1), {50.0, 0.0, 0.0})
		physics3d.step(&paused, 0.0)
		testing.expect_value(t, physics3d.get_body(&paused, 1)^, physics3d.get_body(&straight, 1)^)
	}
	run(&paused, 60)
	run(&straight, 60)
	testing.expect_value(t, physics3d.get_body(&paused, 1)^, physics3d.get_body(&straight, 1)^)
	testing.expect(t, abs(physics3d.get_body(&paused, 1).position.y - 0.5) < 0.02)
}

@(test)
solid_contacts_at_0_hertz_are_rigid :: proc(t: ^testing.T) {
	config := physics3d.DEFAULT_SOLVER_CONFIG
	config.contact_hertz = 0.0
	w: physics3d.World
	physics3d.init_world(&w, GRAVITY, 2.0, config)
	defer physics3d.destroy_world(&w)
	add_floor(&w)
	add_dynamic(&w, 1, {-3.0, 0.6, 0.0}, BALL)
	add_dynamic(&w, 2, {3.0, 0.4, 0.0}, BALL)
	run(&w, 120)
	// They hold a body up, and leave one that starts in the floor where it is.
	testing.expect(t, abs(physics3d.get_body(&w, 1).position.y - 0.5) < 0.05)
	testing.expect(t, abs(physics3d.get_body(&w, 2).position.y - 0.4) < 1.0e-9)
}
