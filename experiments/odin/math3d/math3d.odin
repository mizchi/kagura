// Port of what `physics3d` uses of `core/geom/math3d/contracts.mbt`.
//
// Right-handed, with +Y up. `Vec3` is a plain array, so add / sub / scale / negate are the
// language's own `+ - * /`.
package math3d

import "../vector"
import "core:math"

Vec3 :: [3]f64

ZERO :: Vec3{0, 0, 0}
UNIT_X :: Vec3{1, 0, 0}
UNIT_Y :: Vec3{0, 1, 0}
UNIT_Z :: Vec3{0, 0, 1}

dot :: #force_inline proc "contextless" (a, b: Vec3) -> f64 {
	return a.x * b.x + a.y * b.y + a.z * b.z
}

cross :: #force_inline proc "contextless" (a, b: Vec3) -> Vec3 {
	return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}
}

length_squared :: #force_inline proc "contextless" (v: Vec3) -> f64 {
	return v.x * v.x + v.y * v.y + v.z * v.z
}

length :: #force_inline proc "contextless" (v: Vec3) -> f64 {
	return math.sqrt(length_squared(v))
}

normalize :: proc {
	normalize_vec3,
	normalize_quaternion,
}

normalize_vec3 :: proc "contextless" (v: Vec3) -> Vec3 {
	len := length(v)
	return ZERO if len < 1.0e-12 else v * (1.0 / len)
}

abs_components :: #force_inline proc "contextless" (v: Vec3) -> Vec3 {
	return {abs(v.x), abs(v.y), abs(v.z)}
}

// Ties go the way `@cmp.minimum` / `@cmp.maximum` send them, which is visible when
// the two operands are 0.0 and -0.0.
min_components :: #force_inline proc "contextless" (a, b: Vec3) -> Vec3 {
	return {b.x if a.x > b.x else a.x, b.y if a.y > b.y else a.y, b.z if a.z > b.z else a.z}
}

max_components :: #force_inline proc "contextless" (a, b: Vec3) -> Vec3 {
	return {a.x if a.x > b.x else b.x, a.y if a.y > b.y else b.y, a.z if a.z > b.z else b.z}
}

clamp_components :: #force_inline proc "contextless" (v, lo, hi: Vec3) -> Vec3 {
	return min_components(max_components(v, lo), hi)
}

// A unit quaternion, as a rotation. Not Odin's own `quaternion256`, whose product adds its
// terms in another order and so rounds differently.
Quaternion :: struct {
	x, y, z, w: f64,
}

IDENTITY :: Quaternion{0, 0, 0, 1}

// Counterclockwise when seen from the tip of `axis`, which need not be a unit vector.
from_axis_angle :: proc "contextless" (axis: Vec3, radians: f64) -> Quaternion {
	half := radians / 2.0
	v := normalize_vec3(axis) * vector.sin(half)
	return {v.x, v.y, v.z, vector.cos(half)}
}

normalize_quaternion :: proc "contextless" (q: Quaternion) -> Quaternion {
	len := math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w)
	if len < 1.0e-12 {
		return IDENTITY
	}
	inv := 1.0 / len
	return {q.x * inv, q.y * inv, q.z * inv, q.w * inv}
}

// The rotation that turns by `first`, and then by `next`.
then :: proc "contextless" (first, next: Quaternion) -> Quaternion {
	a, b := next, first
	return {
		a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
		a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
		a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
		a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
	}
}

// The opposite rotation.
conjugate :: proc "contextless" (q: Quaternion) -> Quaternion {
	return {-q.x, -q.y, -q.z, q.w}
}

rotate :: proc "contextless" (q: Quaternion, v: Vec3) -> Vec3 {
	axis := Vec3{q.x, q.y, q.z}
	uv := cross(axis, v)
	uuv := cross(axis, uv)
	return v + uv * (2.0 * q.w) + uuv * 2.0
}
