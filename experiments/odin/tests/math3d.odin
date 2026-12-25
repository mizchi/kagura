package tests

import "../math3d"
import "core:math"
import "core:testing"

@(private = "file")
near :: proc(a, b: math3d.Vec3) -> bool {
	return math3d.length(a - b) < 1.0e-9
}

@(test)
products_and_lengths_in_3d :: proc(t: ^testing.T) {
	testing.expect_value(t, math3d.dot({1, 2, 3}, {4, 5, 6}), 32.0)
	testing.expect_value(t, math3d.cross({1, 2, 3}, {4, 5, 6}), math3d.Vec3{-3, 6, -3})
	testing.expect_value(t, math3d.cross(math3d.UNIT_X, math3d.UNIT_Y), math3d.UNIT_Z)
	testing.expect_value(t, math3d.length({2, 3, 6}), 7.0)
	testing.expect(t, near(math3d.normalize(math3d.Vec3{0, 3, 4}), {0, 0.6, 0.8}))
	testing.expect_value(t, math3d.normalize(math3d.ZERO), math3d.ZERO)
	testing.expect_value(t, math3d.clamp_components({-5, 0.5, 5}, {-1, -1, -1}, {1, 1, 1}), math3d.Vec3{-1, 0.5, 1})
}

// The numbers of `core/geom/math3d/conventions_wbtest.mbt`.
@(test)
rotations_go_counterclockwise_seen_from_the_tip_of_the_axis :: proc(t: ^testing.T) {
	x, y, z := math3d.UNIT_X, math3d.UNIT_Y, math3d.UNIT_Z
	quarter := math.PI / 2.0
	testing.expect(t, near(math3d.rotate(math3d.from_axis_angle(z, quarter), x), y))
	testing.expect(t, near(math3d.rotate(math3d.from_axis_angle(y, quarter), x), -z))
	testing.expect(t, near(math3d.rotate(math3d.from_axis_angle(x, quarter), y), z))
	testing.expect_value(t, math3d.rotate(math3d.IDENTITY, {1, 2, 3}), math3d.Vec3{1, 2, 3})
	// The axis does not have to be a unit vector.
	testing.expect(t, near(math3d.rotate(math3d.from_axis_angle(z * 5.0, quarter), x), y))
}

@(test)
then_reads_in_the_order_the_rotations_apply :: proc(t: ^testing.T) {
	turn_z := math3d.from_axis_angle(math3d.UNIT_Z, math.PI / 2.0)
	turn_x := math3d.from_axis_angle(math3d.UNIT_X, math.PI / 2.0)
	// +Y -> -X -> -X, versus +Y -> +Z -> +Z.
	testing.expect(t, near(math3d.rotate(math3d.then(turn_z, turn_x), math3d.UNIT_Y), -math3d.UNIT_X))
	testing.expect(t, near(math3d.rotate(math3d.then(turn_x, turn_z), math3d.UNIT_Y), math3d.UNIT_Z))
}

@(test)
the_conjugate_turns_back :: proc(t: ^testing.T) {
	turn := math3d.from_axis_angle({1, 2, 3}, 0.7)
	v := math3d.Vec3{0.3, -2, 5}
	testing.expect(t, near(math3d.rotate(math3d.conjugate(turn), math3d.rotate(turn, v)), v))
	testing.expect_value(t, math3d.normalize(math3d.Quaternion{}), math3d.IDENTITY)
	testing.expect_value(t, math3d.normalize(math3d.Quaternion{0, 0, 0, 4}), math3d.IDENTITY)
}
