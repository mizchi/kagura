package physics2d

import "../vector"
import "core:math"

// When two moving circles first touch, as a fraction of the step: 0 at its start, 1 at
// its end. `move_a` and `move_b` are how far each goes in the step.
sweep_circle_circle :: proc(
	center_a, move_a: Vec2,
	radius_a: f64,
	center_b, move_b: Vec2,
	radius_b: f64,
) -> (
	toi: f64,
	hit: bool,
) {
	r := radius_a + radius_b
	d := center_a - center_b
	v := move_a - move_b
	// |d + v t|^2 = r^2
	a := vector.dot(v, v)
	b := vector.dot(d, v)
	c := vector.dot(d, d) - r * r
	if c <= 0.0 {
		return 0.0, true // touching from the start
	}
	if a < 1.0e-12 {
		return 0.0, false
	}
	discriminant := b * b - a * c
	if discriminant < 0.0 {
		return 0.0, false
	}
	t := (-b - math.sqrt(discriminant)) / a
	return t, t >= 0.0 && t <= 1.0
}

// When a moving circle first touches a box that stays put: a ray against the box grown
// by the radius (with square corners).
sweep_circle_aabb :: proc(center, move: Vec2, radius: f64, box: Aabb) -> (toi: f64, hit: bool) {
	grown := Aabb{box.min - radius, box.max + radius}
	if aabb_contains(grown, center) {
		return 0.0, true
	}
	t_min, t_max := 0.0, 1.0
	for axis in 0 ..< 2 {
		if abs(move[axis]) < 1.0e-12 {
			if center[axis] < grown.min[axis] || center[axis] > grown.max[axis] {
				return 0.0, false
			}
			continue
		}
		inv := 1.0 / move[axis]
		t1 := (grown.min[axis] - center[axis]) * inv
		t2 := (grown.max[axis] - center[axis]) * inv
		if t1 > t2 {
			t1, t2 = t2, t1
		}
		if t1 > t_min {
			t_min = t1
		}
		if t2 < t_max {
			t_max = t2
		}
		if t_min > t_max {
			return 0.0, false
		}
	}
	return t_min, t_min >= 0.0 && t_min <= 1.0
}

// The earliest touch of a bullet with any other body in the next `dt`. Only circle
// bullets against circles and axis-aligned boxes are swept.
@(private)
sweep_body :: proc(bullet_index: int, bodies: []Rigid_Body, dt: f64) -> (toi: f64, hit: bool) {
	bullet := &bodies[bullet_index]
	move := bullet.velocity * dt
	// A step shorter than half the body cannot jump over anything.
	size: f64
	switch s in bullet.collider {
	case Circle:
		size = s.radius
	case Box:
		size = vector.length(s.half_extents)
		size = 0.5 if size < 1.0e-8 else size
	case Oriented_Box:
		size = vector.length(s.half_extents)
		size = 0.5 if size < 1.0e-8 else size
	}
	if vector.length(move) < size * 0.5 {
		return
	}
	circle := bullet.collider.(Circle) or_return
	center := bullet.position + circle.offset
	for &other, i in bodies {
		if i == bullet_index {
			continue
		}
		other_move := other.velocity * dt
		t: f64
		touched: bool
		switch s in other.collider {
		case Circle:
			t, touched = sweep_circle_circle(
				center, move, circle.radius,
				other.position + s.offset, other_move, s.radius,
			)
		case Box:
			at := other.position + s.offset
			box := Aabb{at - s.half_extents, at + s.half_extents}
			t, touched = sweep_circle_aabb(center, move - other_move, circle.radius, box)
		case Oriented_Box:
		}
		if touched && (!hit || t < toi) {
			toi, hit = t, true
		}
	}
	return
}
