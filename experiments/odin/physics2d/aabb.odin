package physics2d

import "../vector"

Aabb :: struct {
	min, max: Vec2,
}

aabb_contains :: proc "contextless" (box: Aabb, p: Vec2) -> bool {
	return p.x >= box.min.x && p.x <= box.max.x && p.y >= box.min.y && p.y <= box.max.y
}

aabb_intersects :: #force_inline proc "contextless" (a, b: Aabb) -> bool {
	return a.min.x <= b.max.x && a.max.x >= b.min.x && a.min.y <= b.max.y && a.max.y >= b.min.y
}

aabb_closest_point :: proc "contextless" (box: Aabb, p: Vec2) -> Vec2 {
	return vector.clamp_components(p, box.min, box.max)
}

aabb_merge :: proc "contextless" (a, b: Aabb) -> Aabb {
	return {vector.min_components(a.min, b.min), vector.max_components(a.max, b.max)}
}
