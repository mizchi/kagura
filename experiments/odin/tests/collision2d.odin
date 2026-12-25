package tests

import "../physics2d"
import common "../physics_common"
import "../vector"
import "core:math"
import "core:testing"

@(private = "file")
UNIT_CIRCLE :: physics2d.Circle{radius = 1.0}

@(private = "file")
UNIT_BOX :: physics2d.Box{half_extents = {1.0, 1.0}}

@(private = "file")
UNIT_ORIENTED_BOX :: physics2d.Oriented_Box{half_extents = {1.0, 1.0}}

@(private = "file")
contact_between :: proc(a, b: physics2d.Collider, b_at: physics2d.Vec2, angle_a := 0.0) -> (physics2d.Contact, bool) {
	body_a, body_b := physics2d.make_dynamic(0, {}, 1.0, a), physics2d.make_dynamic(1, b_at, 1.0, b)
	body_a.angle = angle_a
	return physics2d.generate_contact(&body_a, &body_b)
}

@(test)
overlapping_shapes_touch_and_the_normal_points_from_a_to_b :: proc(t: ^testing.T) {
	shapes := [?]physics2d.Collider{UNIT_CIRCLE, UNIT_BOX, UNIT_ORIENTED_BOX}
	for a in shapes {
		for b in shapes {
			contact, ok := contact_between(a, b, {1.5, 0.0})
			testing.expectf(t, ok, "%v and %v do not touch", a, b)
			testing.expectf(t, abs(contact.penetration - 0.5) < 1.0e-9, "%v and %v: %v", a, b, contact)
			testing.expectf(t, vector.approx_eq(contact.normal, {1.0, 0.0}, 1.0e-9), "%v and %v: %v", a, b, contact)

			_, ok = contact_between(a, b, {5.0, 0.0})
			testing.expectf(t, !ok, "%v and %v touch from afar", a, b)
		}
	}
}

@(test)
a_rotated_box_reaches_further :: proc(t: ^testing.T) {
	for b in ([?]physics2d.Collider{UNIT_BOX, UNIT_ORIENTED_BOX, UNIT_CIRCLE}) {
		_, ok := contact_between(UNIT_ORIENTED_BOX, b, {2.2, 0.0})
		testing.expect(t, !ok)
		_, ok = contact_between(UNIT_ORIENTED_BOX, b, {2.2, 0.0}, math.PI / 4)
		testing.expect(t, ok)
	}
}

@(test)
a_box_that_is_not_oriented_ignores_the_angle :: proc(t: ^testing.T) {
	_, ok := contact_between(UNIT_BOX, UNIT_BOX, {2.2, 0.0}, math.PI / 4)
	testing.expect(t, !ok)
}

@(test)
aabb_queries :: proc(t: ^testing.T) {
	box := physics2d.Aabb{{0, 0}, {2, 2}}
	testing.expect(t, physics2d.aabb_intersects(box, {{1, 1}, {3, 3}}))
	testing.expect(t, !physics2d.aabb_intersects(box, {{2.5, 2.5}, {3, 3}}))
	testing.expect_value(t, physics2d.aabb_closest_point(box, {3, 3}), physics2d.Vec2{2, 2})
	testing.expect_value(t, physics2d.aabb_closest_point(box, {1, 1}), physics2d.Vec2{1, 1})
	testing.expect_value(t, physics2d.aabb_merge(box, {{-1, 1}, {1, 3}}), physics2d.Aabb{{-1, 0}, {2, 3}})
}

@(test)
the_grid_reports_a_pair_once :: proc(t: ^testing.T) {
	grid: physics2d.Grid
	physics2d.grid_init(&grid, 1.0)
	defer physics2d.grid_destroy(&grid)
	// These share many cells.
	physics2d.grid_insert(&grid, 7, {{0, 0}, {5, 5}})
	physics2d.grid_insert(&grid, 3, {{1, 1}, {6, 6}})
	physics2d.grid_insert(&grid, 5, {{100, 100}, {101, 101}})
	pairs := physics2d.grid_find_pairs(&grid)
	testing.expect_value(t, len(pairs), 1)
	testing.expect_value(t, pairs[0], [2]i32{3, 7})
}

@(test)
the_grid_finds_what_a_box_covers :: proc(t: ^testing.T) {
	grid: physics2d.Grid
	physics2d.grid_init(&grid, 1.0)
	defer physics2d.grid_destroy(&grid)
	for i in i32(0) ..< 200 {
		x := f64(i) * 1.5
		physics2d.grid_insert(&grid, i, {{x, -1}, {x + 1, 1}})
	}
	found := physics2d.grid_query(&grid, {{-3.2, -3.2}, {3.2, 0}})
	defer delete(found)
	testing.expect_value(t, len(found), 3)
	for id, i in found {
		testing.expect_value(t, id, i32(i))
	}
}

@(test)
cells_round_down_and_saturate :: proc(t: ^testing.T) {
	testing.expect_value(t, common.floor_to_i32(-0.5), -1)
	testing.expect_value(t, common.floor_to_i32(-2.0), -2)
	testing.expect_value(t, common.floor_to_i32(2.9), 2)
	testing.expect_value(t, common.floor_to_i32(1.0e300), max(i32))
	testing.expect_value(t, common.floor_to_i32(-1.0e300), min(i32))
	testing.expect_value(t, common.floor_to_i32(math.nan_f64()), 0)
}

@(test)
sweeping_a_point_against_a_flat_box :: proc(t: ^testing.T) {
	SLOP :: 0.005
	half := [2]f64{1.0, 1.0}
	toi, hit := common.sweep_point_box([2]f64{-5.0, 0.0}, [2]f64{20.0, 0.0}, half, 0.5, SLOP)
	testing.expect(t, hit && abs(toi - 0.175) < 1.0e-9)
	// Past a corner: closer than the reach along both axes, and still clear of it.
	_, hit = common.sweep_point_box([2]f64{-5.0, 6.8}, [2]f64{10.0, -10.0}, half, 0.5, SLOP)
	testing.expect(t, hit)
	_, hit = common.sweep_point_box([2]f64{-5.0, 1.4 + 1.4 + 5.0}, [2]f64{10.0, -10.0}, half, 0.5, SLOP)
	testing.expect(t, !hit)
	// Moving away, too slow to matter, and not there yet.
	for move in ([?][2]f64{{-20.0, 0.0}, {0.004, 0.0}, {3.4, 0.0}}) {
		_, hit = common.sweep_point_box([2]f64{-5.0, 0.0}, move, half, 0.5, SLOP)
		testing.expect(t, !hit)
	}
	// Within reach from the start: at once, unless it moves away.
	toi, hit = common.sweep_point_box([2]f64{-1.2, 0.0}, [2]f64{1.0, 0.0}, half, 0.5, SLOP)
	testing.expect(t, hit && toi == 0.0)
	_, hit = common.sweep_point_box([2]f64{-1.2, 0.0}, [2]f64{-1.0, 0.0}, half, 0.5, SLOP)
	testing.expect(t, !hit)
}
