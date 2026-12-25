// Port of what `physics3d` uses of `core/collision3d`: boxes, spheres, rays and a
// uniform-grid broadphase.
package collision3d

import "../math3d"
import "core:math"

Vec3 :: math3d.Vec3

Aabb :: struct {
	min, max: Vec3,
}

Sphere :: struct {
	center: Vec3,
	radius: f64,
}

// Make one with `make_ray`: `direction` has to be a unit vector.
Ray :: struct {
	origin, direction: Vec3,
}

Ray_Hit :: struct {
	distance: f64,
	point:    Vec3,
}

aabb_contains :: proc "contextless" (box: Aabb, p: Vec3) -> bool {
	return(
		p.x >= box.min.x && p.x <= box.max.x &&
		p.y >= box.min.y && p.y <= box.max.y &&
		p.z >= box.min.z && p.z <= box.max.z \
	)
}

aabb_intersects :: #force_inline proc "contextless" (a, b: Aabb) -> bool {
	return(
		a.min.x <= b.max.x && a.max.x >= b.min.x &&
		a.min.y <= b.max.y && a.max.y >= b.min.y &&
		a.min.z <= b.max.z && a.max.z >= b.min.z \
	)
}

aabb_closest_point :: proc "contextless" (box: Aabb, p: Vec3) -> Vec3 {
	return math3d.clamp_components(p, box.min, box.max)
}

aabb_intersects_sphere :: proc "contextless" (box: Aabb, sphere: Sphere) -> bool {
	closest := aabb_closest_point(box, sphere.center)
	return math3d.length_squared(closest - sphere.center) <= sphere.radius * sphere.radius
}

sphere_intersects :: proc "contextless" (a, b: Sphere) -> bool {
	r_sum := a.radius + b.radius
	return math3d.length_squared(a.center - b.center) <= r_sum * r_sum
}

make_ray :: proc "contextless" (origin, direction: Vec3) -> Ray {
	return {origin, math3d.normalize(direction)}
}

// Where a ray enters a box, or where it leaves one it starts in.
ray_aabb :: proc "contextless" (ray: Ray, box: Aabb) -> (hit: Ray_Hit, ok: bool) {
	t_min, t_max := -1.0e308, 1.0e308
	clip_to_slabs(ray.origin, ray.direction, box, &t_min, &t_max) or_return
	if t_max < 0.0 {
		return
	}
	return hit_at(ray, t_min if t_min >= 0.0 else t_max), true
}

// Where a ray enters a sphere, or where it leaves one it starts in.
ray_sphere :: proc "contextless" (ray: Ray, sphere: Sphere) -> (hit: Ray_Hit, ok: bool) {
	oc := ray.origin - sphere.center
	b := math3d.dot(oc, ray.direction)
	c := math3d.dot(oc, oc) - sphere.radius * sphere.radius
	discriminant := b * b - c
	if discriminant < 0.0 {
		return
	}
	root := math.sqrt(discriminant)
	near, far := -b - root, -b + root
	if far < 0.0 {
		return
	}
	return hit_at(ray, near if near >= 0.0 else far), true
}

@(private)
hit_at :: proc "contextless" (ray: Ray, t: f64) -> Ray_Hit {
	return {t, ray.origin + ray.direction * t}
}

// Narrow `t_min ..= t_max` to the part of the line `origin + move * t` that is in the box.
// False if nothing is left.
clip_to_slabs :: proc "contextless" (origin, move: Vec3, box: Aabb, t_min, t_max: ^f64) -> bool {
	for axis in 0 ..< 3 {
		if abs(move[axis]) < 1.0e-12 {
			if origin[axis] < box.min[axis] || origin[axis] > box.max[axis] {
				return false
			}
			continue
		}
		inv := 1.0 / move[axis]
		t1 := (box.min[axis] - origin[axis]) * inv
		t2 := (box.max[axis] - origin[axis]) * inv
		if t1 > t2 {
			t1, t2 = t2, t1
		}
		if t1 > t_min^ {
			t_min^ = t1
		}
		if t2 < t_max^ {
			t_max^ = t2
		}
		if t_min^ > t_max^ {
			return false
		}
	}
	return true
}
