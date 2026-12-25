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
