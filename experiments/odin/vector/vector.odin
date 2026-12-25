// Port of `core/geom/vector/contracts.mbt`, `Vec2` only.
//
// `Vec2` is a plain array, so add / sub / scale / negate / component-wise mul and
// div are the language's own `+ - * /`. Only the operations the language does not
// spell are procedures here.
package vector

import "core:math"

Vec2 :: [2]f64

ZERO :: Vec2{0, 0}
ONE :: Vec2{1, 1}
UNIT_X :: Vec2{1, 0}
UNIT_Y :: Vec2{0, 1}

// The one place trigonometry comes from. `sin` and `cos` are not correctly rounded, so
// builds on different math libraries drift apart by a bit here and nowhere else.
//
// Each build uses the library the MoonBit build for the same place uses: libm on native,
// and `Math` in a JS host. Odin's own (the default on wasm) agrees with neither.
when ODIN_OS == .JS {
	foreign import host "kagura_host"

	@(default_calling_convention = "contextless")
	foreign host {
		sin :: proc(radians: f64) -> f64 ---
		cos :: proc(radians: f64) -> f64 ---
	}
} else {
	sin :: #force_inline proc "contextless" (radians: f64) -> f64 {
		return math.sin(radians)
	}
	cos :: #force_inline proc "contextless" (radians: f64) -> f64 {
		return math.cos(radians)
	}
}

dot :: #force_inline proc "contextless" (a, b: Vec2) -> f64 {
	return a.x * b.x + a.y * b.y
}

// The z component of the 3D cross product.
cross :: #force_inline proc "contextless" (a, b: Vec2) -> f64 {
	return a.x * b.y - a.y * b.x
}

// `omega` x `r`: the velocity a rotation gives to a point at `r`.
cross_scalar :: #force_inline proc "contextless" (omega: f64, r: Vec2) -> Vec2 {
	return {-omega * r.y, omega * r.x}
}

length_squared :: #force_inline proc "contextless" (v: Vec2) -> f64 {
	return v.x * v.x + v.y * v.y
}

length :: #force_inline proc "contextless" (v: Vec2) -> f64 {
	return math.sqrt(length_squared(v))
}

normalize :: proc "contextless" (v: Vec2) -> Vec2 {
	len := length(v)
	return ZERO if len < 1.0e-12 else v * (1.0 / len)
}

distance :: proc "contextless" (a, b: Vec2) -> f64 {
	return length(a - b)
}

distance_squared :: proc "contextless" (a, b: Vec2) -> f64 {
	return length_squared(a - b)
}

lerp :: proc "contextless" (a, b: Vec2, t: f64) -> Vec2 {
	return a + (b - a) * t
}

// A quarter turn counterclockwise.
perpendicular :: #force_inline proc "contextless" (v: Vec2) -> Vec2 {
	return {-v.y, v.x}
}

rotate :: proc "contextless" (v: Vec2, radians: f64) -> Vec2 {
	c, s := cos(radians), sin(radians)
	return {v.x * c - v.y * s, v.x * s + v.y * c}
}

angle :: proc "contextless" (v: Vec2) -> f64 {
	return math.atan2(v.y, v.x)
}

angle_between :: proc "contextless" (a, b: Vec2) -> f64 {
	return math.atan2(cross(a, b), dot(a, b))
}

// Ties go the way `@cmp.minimum` / `@cmp.maximum` send them, which is visible when
// the two operands are 0.0 and -0.0.
min_components :: #force_inline proc "contextless" (a, b: Vec2) -> Vec2 {
	return {b.x if a.x > b.x else a.x, b.y if a.y > b.y else a.y}
}

max_components :: #force_inline proc "contextless" (a, b: Vec2) -> Vec2 {
	return {a.x if a.x > b.x else b.x, a.y if a.y > b.y else b.y}
}

clamp_components :: #force_inline proc "contextless" (v, lo, hi: Vec2) -> Vec2 {
	return min_components(max_components(v, lo), hi)
}

reflect :: proc "contextless" (v, normal: Vec2) -> Vec2 {
	return v - normal * (2.0 * dot(v, normal))
}

approx_eq :: proc "contextless" (a, b: Vec2, epsilon: f64) -> bool {
	return abs(a.x - b.x) < epsilon && abs(a.y - b.y) < epsilon
}
