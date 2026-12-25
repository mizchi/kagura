package tests

import "../collision3d"
import "../math3d"
import "../physics3d"
import common "../physics_common"
import "core:math"
import "core:testing"

@(private = "file")
Vec3 :: math3d.Vec3

@(private = "file")
UNIT_SPHERE :: physics3d.Sphere{radius = 1.0}

@(private = "file")
UNIT_BOX :: physics3d.Aligned_Box{half_extents = {1.0, 1.0, 1.0}}

@(private = "file")
UNIT_ORIENTED_BOX :: physics3d.Oriented_Box{half_extents = {1.0, 1.0, 1.0}}

@(private = "file")
near :: proc(a, b: Vec3) -> bool {
	return math3d.length(a - b) < 1.0e-9
}

@(private = "file")
contact_between :: proc(
	a, b: physics3d.Collider,
	b_at: Vec3,
	turn_a := math3d.IDENTITY,
) -> (
	physics3d.Contact,
	bool,
) {
	body_a, body_b := physics3d.make_dynamic(0, {}, 1.0, a), physics3d.make_dynamic(1, b_at, 1.0, b)
	body_a.rotation = turn_a
	return physics3d.generate_contact(&body_a, &body_b)
}

@(test)
overlapping_solids_touch_and_the_normal_points_from_a_to_b :: proc(t: ^testing.T) {
	shapes := [?]physics3d.Collider{UNIT_SPHERE, UNIT_BOX, UNIT_ORIENTED_BOX}
	for a in shapes {
		for b in shapes {
			for direction in ([?]Vec3{{1, 0, 0}, {0, -1, 0}, {0, 0, 1}}) {
				contact, ok := contact_between(a, b, direction * 1.5)
				testing.expectf(t, ok, "%v and %v do not touch", a, b)
				testing.expectf(t, abs(contact.penetration - 0.5) < 1.0e-9, "%v and %v: %v", a, b, contact)
				testing.expectf(t, near(contact.normal, direction), "%v and %v: %v", a, b, contact)

				_, ok = contact_between(a, b, direction * 5.0)
				testing.expectf(t, !ok, "%v and %v touch from afar", a, b)
			}
		}
	}
}

@(test)
only_an_oriented_box_turns :: proc(t: ^testing.T) {
	turn := math3d.from_axis_angle(math3d.UNIT_Y, math.PI / 4)
	for b in ([?]physics3d.Collider{UNIT_BOX, UNIT_ORIENTED_BOX, UNIT_SPHERE}) {
		_, ok := contact_between(UNIT_ORIENTED_BOX, b, {2.2, 0, 0})
		testing.expect(t, !ok)
		_, ok = contact_between(UNIT_ORIENTED_BOX, b, {2.2, 0, 0}, turn)
		testing.expect(t, ok)
	}
	_, ok := contact_between(UNIT_BOX, UNIT_BOX, {2.2, 0, 0}, turn)
	testing.expect(t, !ok)
}

// Two long boxes that cross: no corner of one is inside the other, and the direction that
// separates them is a face normal of neither.
@(test)
crossed_edges_are_told_apart :: proc(t: ^testing.T) {
	beam := physics3d.Oriented_Box{half_extents = {5.0, 0.5, 0.5}}
	touch :: proc(beam: physics3d.Collider, height: f64) -> (physics3d.Contact, bool) {
		a, b := physics3d.make_dynamic(0, {}, 1.0, beam), physics3d.make_dynamic(1, {0, height, 0}, 1.0, beam)
		// Each stands on an edge, one along x and the other along z.
		on_edge := math3d.from_axis_angle(math3d.UNIT_X, math.PI / 4)
		a.rotation = on_edge
		b.rotation = math3d.then(on_edge, math3d.from_axis_angle(math3d.UNIT_Y, math.PI / 2))
		return physics3d.generate_contact(&a, &b)
	}
	apart := math.SQRT_TWO // twice from the center to an edge
	contact, ok := touch(beam, apart - 0.1)
	testing.expect(t, ok)
	testing.expect(t, near(contact.normal, math3d.UNIT_Y))
	testing.expect(t, abs(contact.penetration - 0.1) < 1.0e-9)
	_, ok = touch(beam, apart + 0.01)
	testing.expect(t, !ok)
}

// A cube over a floor whose top is at y = 0, or a cube of the same size as the floor.
@(private = "file")
make_cube :: proc(position: Vec3, angle := 0.0, axis := math3d.UNIT_Y) -> physics3d.Rigid_Body {
	cube := physics3d.make_dynamic(1, position, 1.0, physics3d.Oriented_Box{half_extents = 0.5})
	cube.rotation = math3d.from_axis_angle(axis, angle)
	return cube
}

@(private = "file")
expect_points :: proc(t: ^testing.T, contacts: []physics3d.Contact, points: []Vec3, loc := #caller_location) {
	testing.expect_value(t, len(contacts), len(points), loc)
	for point in points {
		found := false
		for contact in contacts {
			found ||= near(contact.point, point)
		}
		testing.expectf(t, found, "no contact at %v: %v", point, contacts, loc = loc)
	}
}

@(test)
a_cube_stands_on_the_corners_of_its_face :: proc(t: ^testing.T) {
	floor := physics3d.make_static(0, {0, -0.5, 0}, physics3d.Aligned_Box{half_extents = {4.0, 0.5, 4.0}})
	buffer: [4]physics3d.Contact

	cube := make_cube({3, 0.48, 2})
	corners := [?]Vec3{{2.5, -0.01, 1.5}, {3.5, -0.01, 1.5}, {2.5, -0.01, 2.5}, {3.5, -0.01, 2.5}}
	for floor_first in ([?]bool{true, false}) {
		contacts :=
			physics3d.generate_contacts(&floor, &cube, &buffer) if floor_first else physics3d.generate_contacts(&cube, &floor, &buffer)
		expect_points(t, contacts, corners[:])
		for contact in contacts {
			testing.expect(t, near(contact.normal, {0, 1 if floor_first else -1, 0}))
			testing.expect(t, abs(contact.penetration - 0.02) < 1.0e-9)
		}
	}

	// Over the edge, only up to the edge.
	cube = make_cube({3.8, 0.48, 0})
	expect_points(t, physics3d.generate_contacts(&floor, &cube, &buffer), {{3.3, -0.01, -0.5}, {4, -0.01, -0.5}, {3.3, -0.01, 0.5}, {4, -0.01, 0.5}})

	// Tilted, only the lower edge.
	cube = make_cube({0, 0.58, 0}, -0.2, math3d.UNIT_Z)
	low := math3d.rotate(cube.rotation, {0.5, -0.5, 0.5}) + cube.position
	contacts := physics3d.generate_contacts(&floor, &cube, &buffer)
	expect_points(t, contacts, {{low.x, low.y * 0.5, -0.5}, {low.x, low.y * 0.5, 0.5}})
	testing.expect(t, abs(contacts[0].penetration + low.y) < 1.0e-9)

	cube.position.y = 0.61
	testing.expect_value(t, len(physics3d.generate_contacts(&floor, &cube, &buffer)), 0)
}

// Their faces share an octagon, of which four corners are kept.
@(test)
four_contacts_span_the_faces_of_turned_cubes :: proc(t: ^testing.T) {
	below, above := make_cube({}), make_cube({0, 0.99, 0}, math.PI / 4)
	buffer: [4]physics3d.Contact
	contacts := physics3d.generate_contacts(&below, &above, &buffer)
	testing.expect_value(t, len(contacts), 4)
	area := 0.0
	for contact, i in contacts {
		p, q := contact.point, contacts[(i + 1) % 4].point
		area += (p.x * q.z - p.z * q.x) * 0.5
	}
	// The octagon has 0.828, and no four corners of it more than 0.586.
	testing.expectf(t, abs(area) > 0.5, "%v", contacts)
}

@(test)
two_edges_touch_between_them :: proc(t: ^testing.T) {
	buffer: [4]physics3d.Contact
	half_diagonal := math.SQRT_TWO * 0.5
	along_x := physics3d.make_dynamic(0, {0, 0, 0.3}, 1.0, physics3d.Oriented_Box{half_extents = {4.0, 0.5, 0.5}})
	along_z := physics3d.make_dynamic(1, {1.5, half_diagonal * 2 - 0.02, 0}, 1.0, physics3d.Oriented_Box{half_extents = {0.5, 0.5, 4.0}})
	along_x.rotation = math3d.from_axis_angle(math3d.UNIT_X, math.PI / 4)
	along_z.rotation = math3d.from_axis_angle(math3d.UNIT_Z, math.PI / 4)
	contacts := physics3d.generate_contacts(&along_x, &along_z, &buffer)
	expect_points(t, contacts, {{1.5, half_diagonal - 0.01, 0.3}})
	testing.expect(t, near(contacts[0].normal, math3d.UNIT_Y))

	// These lines come nearest beyond the end of one edge, of A and then of B. The point
	// still has to lie in both boxes, or nearly so.
	Box :: struct {
		at, half_extents, axis: Vec3,
		angle:                  f64,
	}
	pairs := [?][2]Box {
		{{{}, {0.45, 0.595, 0.595}, {0.21, -0.13, -0.55}, 0.155}, {{1.29, 0.78, -0.705}, {0.61, 0.81, 0.5}, {-0.43, -0.69, -0.13}, 0.527}},
		{{{}, {0.9, 0.31, 0.085}, {0.01, -0.56, -0.43}, -2.976}, {{0.465, -1.41, 0.195}, {0.39, 1.025, 0.91}, {0.63, -0.01, 0.0}, -2.759}},
	}
	for pair in pairs {
		bodies: [2]physics3d.Rigid_Body
		for box, i in pair {
			bodies[i] = physics3d.make_dynamic(i32(i), box.at, 1.0, physics3d.Oriented_Box{half_extents = box.half_extents})
			bodies[i].rotation = math3d.from_axis_angle(box.axis, box.angle)
		}
		contacts = physics3d.generate_contacts(&bodies[0], &bodies[1], &buffer)
		testing.expect_value(t, len(contacts), 1)
		for body, i in bodies {
			local := math3d.rotate(math3d.conjugate(body.rotation), contacts[0].point - body.position)
			outside := math3d.abs_components(local) - pair[i].half_extents
			testing.expectf(t, max(outside.x, outside.y, outside.z) < 0.02, "%v", outside)
		}
	}
}

// Only a direction across the long edges has these apart, and those are almost parallel.
@(test)
long_boxes_that_are_almost_parallel_do_not_touch_across_a_gap :: proc(t: ^testing.T) {
	touches :: proc(t: ^testing.T, distance, angle: f64) -> bool {
		LONG :: physics3d.Oriented_Box{half_extents = {20.0, 0.1, 0.1}}
		buffer: [4]physics3d.Contact
		below := physics3d.make_dynamic(0, {}, 1.0, LONG)
		above := physics3d.make_dynamic(1, {0, distance, distance}, 1.0, LONG)
		above.rotation = math3d.from_axis_angle({0, 1, 1}, angle)
		_, touch := physics3d.generate_contact(&below, &above)
		testing.expect_value(t, len(physics3d.generate_contacts(&below, &above, &buffer)) > 0, touch)
		return touch
	}
	for angle in ([?]f64{0.0001, 0.0009, 0.0011, 0.01}) {
		testing.expect(t, !touches(t, 0.201, angle))
		testing.expect(t, touches(t, 0.199, angle))
	}
}

@(test)
what_cannot_turn_or_is_round_touches_once :: proc(t: ^testing.T) {
	buffer: [4]physics3d.Contact
	floor := physics3d.make_static(0, {0, -0.5, 0}, physics3d.Oriented_Box{half_extents = {40.0, 0.5, 40.0}})
	crate := physics3d.make_dynamic(1, {30, 0.48, 9}, 1.0, physics3d.Aligned_Box{half_extents = 0.5})
	expect_points(t, physics3d.generate_contacts(&floor, &crate, &buffer), {{30, 0, 9}})
	expect_points(t, physics3d.generate_contacts(&crate, &floor, &buffer), {{30, 0, 9}})
	ball := physics3d.make_dynamic(1, {30, 0.48, 9}, 1.0, physics3d.Sphere{radius = 0.5})
	expect_points(t, physics3d.generate_contacts(&floor, &ball, &buffer), {{30, 0, 9}})
	ball.position.y = 0.6
	testing.expect_value(t, len(physics3d.generate_contacts(&floor, &ball, &buffer)), 0)
}

@(private = "file")
make_ramp :: proc() -> physics3d.Rigid_Body {
	ramp := physics3d.make_static(0, {0, 2, 0}, physics3d.Oriented_Box{half_extents = {2.0, 0.12, 4.0}})
	ramp.rotation = math3d.from_axis_angle(math3d.UNIT_X, 0.45)
	return ramp
}

@(test)
rays_and_spheres_meet_the_leaning_face_of_a_box :: proc(t: ^testing.T) {
	ramp := make_ramp()
	up := math3d.rotate(ramp.rotation, math3d.UNIT_Y)
	ball := physics3d.make_dynamic(1, ramp.position + up * 0.5, 1.0, physics3d.Sphere{radius = 0.5})
	contact, ok := physics3d.generate_contact(&ramp, &ball)
	testing.expect(t, ok && near(contact.normal, up) && abs(contact.penetration - 0.12) < 1.0e-9)
	contact, ok = physics3d.generate_contact(&ball, &ramp)
	testing.expect(t, ok && near(contact.normal, -up))

	hit, struck := physics3d.raycast(&ramp, collision3d.make_ray({0, 6, 0}, {0, -1, 0}))
	testing.expect(t, struck && abs(hit.point.y - (2.0 + 0.12 / up.y)) < 1.0e-9)
	testing.expect(t, abs(hit.distance - (6.0 - hit.point.y)) < 1.0e-9)
	_, struck = physics3d.raycast(&ramp, collision3d.make_ray({3, 6, 0}, {0, -1, 0}))
	testing.expect(t, !struck)

	// Inside the box around the ramp, but clear of the ramp.
	corner := collision3d.Sphere{{0, 3.4, 3.0}, 0.2}
	testing.expect(t, collision3d.aabb_intersects_sphere(physics3d.world_aabb(&ramp), corner))
	testing.expect(t, !physics3d.overlaps_sphere(&ramp, corner))
	testing.expect(t, physics3d.overlaps_sphere(&ramp, {ramp.position, 0.2}))
	crate := physics3d.make_dynamic(1, corner.center, 1.0, physics3d.Aligned_Box{half_extents = {0.2, 0.2, 0.2}})
	_, ok = physics3d.generate_contact(&ramp, &crate)
	testing.expect(t, !ok)
}

@(test)
rays_hit_where_they_enter_or_leave_what_they_start_in :: proc(t: ^testing.T) {
	box := collision3d.Aabb{{-1, -1, -1}, {1, 1, 1}}
	sphere := collision3d.Sphere{{0, 0, 0}, 1.0}
	from :: proc(x: f64) -> collision3d.Ray {
		return collision3d.make_ray({x, 0, 0}, {3, 0, 0})
	}
	// From before both, from their middle, and from behind them.
	for start_and_distance in ([?][2]f64{{-5, 4}, {0, 1}, {5, 0}}) {
		start, distance := start_and_distance[0], start_and_distance[1]
		hit, ok := collision3d.ray_aabb(from(start), box)
		testing.expect_value(t, ok, distance > 0)
		testing.expect_value(t, hit.distance, distance)
		hit, ok = collision3d.ray_sphere(from(start), sphere)
		testing.expect_value(t, ok, distance > 0)
		testing.expect_value(t, hit.distance, distance)
	}
	_, ok := collision3d.ray_aabb(collision3d.make_ray({-5, 2, 0}, {1, 0, 0}), box)
	testing.expect(t, !ok)
	_, ok = collision3d.ray_sphere(collision3d.make_ray({-5, 2, 0}, {1, 0, 0}), sphere)
	testing.expect(t, !ok)
}

@(test)
the_3d_grid_reports_every_overlap_once :: proc(t: ^testing.T) {
	grid: collision3d.Grid
	collision3d.grid_init(&grid, 1.0)
	defer collision3d.grid_destroy(&grid)
	// These share many cells, on both sides of the origin.
	collision3d.grid_insert(&grid, 7, {{-3, -3, -3}, {2, 2, 2}})
	collision3d.grid_insert(&grid, 3, {{-1, -2, 0}, {4, 3, 3}})
	collision3d.grid_insert(&grid, 5, {{100, 100, 100}, {101, 101, 101}})
	// In a cell of the first one, but clear of it.
	collision3d.grid_insert(&grid, 1, {{2.5, -1, -1}, {2.9, -0.5, -0.5}})
	pairs := collision3d.grid_find_pairs(&grid)
	testing.expect_value(t, len(pairs), 1)
	testing.expect_value(t, pairs[0], [2]i32{3, 7})

	collision3d.grid_clear(&grid)
	testing.expect_value(t, len(collision3d.grid_find_pairs(&grid)), 0)
	// Slightly wider than their distance, so that each meets the next one along each axis.
	for i in i32(0) ..< 512 {
		at := Vec3{f64(i % 8), f64(i / 8 % 8), f64(i / 64)} * 1.5
		collision3d.grid_insert(&grid, i, {at, at + {1.6, 1.4, 1.6}})
	}
	// In each of 8 layers: 7 * 8 neighbours along x, as many along z, and 7 * 7 * 2
	// across a corner.
	testing.expect_value(t, len(collision3d.grid_find_pairs(&grid)), 8 * (56 + 56 + 98))
}

@(test)
sweeping_a_point_against_a_solid_box :: proc(t: ^testing.T) {
	SLOP :: 0.005
	toi, hit := common.sweep_point_box(Vec3{}, Vec3{10.0, 0.0, 0.0}, Vec3{}, 0.5, SLOP)
	testing.expect(t, !hit) // from the very center it only moves away
	toi, hit = common.sweep_point_box(Vec3{0.0, 0.0, -6.0}, Vec3{0.0, 0.0, 10.0}, Vec3{}, 1.0, SLOP)
	testing.expect(t, hit && abs(toi - 0.5) < 1.0e-9)
	_, hit = common.sweep_point_box(Vec3{0.0, 1.1, -6.0}, Vec3{0.0, 0.0, 10.0}, Vec3{}, 1.0, SLOP)
	testing.expect(t, !hit)
	// Against an edge, straight at it: from 3 * sqrt(2) away to 0.5.
	toi, hit = common.sweep_point_box(Vec3{-4.0, 0.3, -4.0}, Vec3{4.0, 0.0, 4.0}, Vec3{1.0, 1.0, 1.0}, 0.5, SLOP)
	testing.expect(t, hit && abs(toi - (3.0 - 0.5 / math.SQRT_TWO) / 4.0) < 1.0e-9)
}
