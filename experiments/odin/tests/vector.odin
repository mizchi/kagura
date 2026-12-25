package tests

import "../vector"
import "core:math"
import "core:testing"

@(private = "file")
near :: proc(a, b: vector.Vec2) -> bool {
	return vector.approx_eq(a, b, 1.0e-9)
}

@(test)
products_and_lengths :: proc(t: ^testing.T) {
	testing.expect_value(t, vector.dot(vector.Vec2{3, 4}, vector.Vec2{2, 1}), 10.0)
	testing.expect_value(t, vector.cross(vector.Vec2{3, 4}, vector.Vec2{2, 1}), -5.0)
	testing.expect_value(t, vector.cross_scalar(2, {3, 4}), vector.Vec2{-8, 6})
	testing.expect_value(t, vector.length({3, 4}), 5.0)
	testing.expect_value(t, vector.distance_squared({0, 0}, {3, 4}), 25.0)
	testing.expect(t, near(vector.normalize({3, 4}), {0.6, 0.8}))
	testing.expect_value(t, vector.normalize(vector.ZERO), vector.ZERO)
}

@(test)
rotations_go_counterclockwise :: proc(t: ^testing.T) {
	testing.expect(t, near(vector.rotate(vector.UNIT_X, math.PI / 2), vector.UNIT_Y))
	testing.expect(t, near(vector.rotate({3, 4}, math.PI * 2), {3, 4}))
	testing.expect_value(t, vector.perpendicular(vector.UNIT_X), vector.Vec2{0, 1})
	testing.expect(t, abs(vector.angle(vector.UNIT_Y) - math.PI / 2) < 1.0e-9)
	testing.expect(t, abs(vector.angle_between(vector.UNIT_X, vector.UNIT_Y) - math.PI / 2) < 1.0e-9)
}

@(test)
component_wise :: proc(t: ^testing.T) {
	testing.expect_value(t, vector.min_components({1, 5}, {3, 2}), vector.Vec2{1, 2})
	testing.expect_value(t, vector.max_components({1, 5}, {3, 2}), vector.Vec2{3, 5})
	testing.expect_value(t, vector.clamp_components({-1, 10}, vector.ZERO, vector.ONE), vector.Vec2{0, 1})
	testing.expect_value(t, vector.lerp({0, 0}, {10, 20}, 0.5), vector.Vec2{5, 10})
	testing.expect(t, near(vector.reflect({1, -1}, vector.UNIT_Y), {1, 1}))
}
