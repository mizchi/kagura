package physics2d

import "../vector"
import "core:math"

// The contact between two bodies, or `ok == false` when they do not touch.
generate_contact :: proc(a, b: ^Rigid_Body) -> (contact: Contact, ok: bool) {
	switch sa in a.collider {
	case Circle:
		switch sb in b.collider {
		case Circle:
			return circle_circle(a.position + sa.offset, sa.radius, b.position + sb.offset, sb.radius)
		case Box:
			return flip(box_circle(place_box(b, sb), a.position + sa.offset, sa.radius))
		case Oriented_Box:
			return flip(oriented_box_circle(place_oriented_box(b, sb), a.position + sa.offset, sa.radius))
		}
	case Box:
		switch sb in b.collider {
		case Circle:
			return box_circle(place_box(a, sa), b.position + sb.offset, sb.radius)
		case Box:
			return box_box(place_box(a, sa), place_box(b, sb))
		case Oriented_Box:
			return oriented_box_oriented_box(place_unrotated(a, sa), place_oriented_box(b, sb))
		}
	case Oriented_Box:
		switch sb in b.collider {
		case Circle:
			return oriented_box_circle(place_oriented_box(a, sa), b.position + sb.offset, sb.radius)
		case Box:
			return oriented_box_oriented_box(place_oriented_box(a, sa), place_unrotated(b, sb))
		case Oriented_Box:
			return oriented_box_oriented_box(place_oriented_box(a, sa), place_oriented_box(b, sb))
		}
	}
	return
}

// The same contact with the bodies the other way round.
@(private = "file")
flip :: proc(contact: Contact, ok: bool) -> (Contact, bool) {
	return {-contact.normal, contact.penetration, contact.point}, ok
}

@(private = "file")
Placed_Box :: struct {
	center, half_extents: Vec2,
	angle:                f64,
}

@(private = "file")
place_box :: proc(body: ^Rigid_Body, s: Box) -> Placed_Box {
	return {body.position + s.offset, s.half_extents, 0.0}
}

@(private = "file")
place_oriented_box :: proc(body: ^Rigid_Body, s: Oriented_Box) -> Placed_Box {
	return {body.position + vector.rotate(s.offset, body.angle), s.half_extents, body.angle}
}

// An axis-aligned box, for a test against an oriented one.
@(private = "file")
place_unrotated :: proc(body: ^Rigid_Body, s: Box) -> Placed_Box {
	return {body.position + vector.rotate(s.offset, 0.0), s.half_extents, 0.0}
}

@(private = "file")
circle_circle :: proc(center_a: Vec2, r_a: f64, center_b: Vec2, r_b: f64) -> (contact: Contact, ok: bool) {
	diff := center_b - center_a
	dist_sq := vector.length_squared(diff)
	r_sum := r_a + r_b
	if dist_sq >= r_sum * r_sum {
		return
	}
	dist := math.sqrt(dist_sq)
	normal := vector.UNIT_Y if dist < 1.0e-12 else diff * (1.0 / dist)
	penetration := r_sum - dist
	return {normal, penetration, center_a + normal * (r_a - penetration * 0.5)}, true
}

@(private = "file")
box_box :: proc(a, b: Placed_Box) -> (contact: Contact, ok: bool) {
	diff := b.center - a.center
	overlap_x := a.half_extents.x + b.half_extents.x - abs(diff.x)
	overlap_y := a.half_extents.y + b.half_extents.y - abs(diff.y)
	if overlap_x <= 0.0 || overlap_y <= 0.0 {
		return
	}
	contact.point = (a.center + b.center) * 0.5
	if overlap_x <= overlap_y {
		contact.normal = {1.0 if diff.x >= 0.0 else -1.0, 0.0}
		contact.penetration = overlap_x
	} else {
		contact.normal = {0.0, 1.0 if diff.y >= 0.0 else -1.0}
		contact.penetration = overlap_y
	}
	return contact, true
}

// `normal` points from the box to the circle.
@(private = "file")
box_circle :: proc(b: Placed_Box, center: Vec2, radius: f64) -> (contact: Contact, ok: bool) {
	box := Aabb{b.center - b.half_extents, b.center + b.half_extents}
	if aabb_contains(box, center) {
		// The circle's center is inside: leave through the nearest face.
		depth := center.x - box.min.x
		outward := Vec2{-1.0, 0.0}
		if d := box.max.x - center.x; d < depth {
			depth, outward = d, Vec2{1.0, 0.0}
		}
		if d := center.y - box.min.y; d < depth {
			depth, outward = d, Vec2{0.0, -1.0}
		}
		if d := box.max.y - center.y; d < depth {
			depth, outward = d, Vec2{0.0, 1.0}
		}
		return {outward, depth + radius, center + outward * depth}, true
	}
	closest := aabb_closest_point(box, center)
	normal, penetration := surface_to_center(center - closest, radius) or_return
	return {normal, penetration, closest}, true
}

// `normal` points from the box to the circle.
@(private = "file")
oriented_box_circle :: proc(b: Placed_Box, center: Vec2, radius: f64) -> (contact: Contact, ok: bool) {
	he := b.half_extents
	local := vector.rotate(center - b.center, -b.angle)
	closest := Vec2{clamp_symmetric(local.x, he.x), clamp_symmetric(local.y, he.y)}
	normal: Vec2
	penetration: f64
	if local == closest {
		// The circle's center is inside: leave through the nearest face.
		depth := he.x - local.x
		normal = {1.0, 0.0}
		if d := he.x + local.x; d < depth {
			depth, normal = d, Vec2{-1.0, 0.0}
		}
		if d := he.y - local.y; d < depth {
			depth, normal = d, Vec2{0.0, 1.0}
		}
		if d := he.y + local.y; d < depth {
			depth, normal = d, Vec2{0.0, -1.0}
		}
		penetration = depth + radius
	} else {
		normal, penetration = surface_to_center(local - closest, radius) or_return
	}
	return {vector.rotate(normal, b.angle), penetration, b.center + vector.rotate(closest, b.angle)}, true
}

@(private = "file")
clamp_symmetric :: proc(x, limit: f64) -> f64 {
	return limit if x > limit else -limit if x < -limit else x
}

// The contact normal and depth of a circle whose center is `diff` from the closest point
// of a surface.
@(private = "file")
surface_to_center :: proc(diff: Vec2, radius: f64) -> (normal: Vec2, penetration: f64, ok: bool) {
	dist_sq := vector.length_squared(diff)
	if dist_sq >= radius * radius {
		return
	}
	dist := math.sqrt(dist_sq)
	normal = vector.UNIT_Y if dist < 1.0e-12 else diff * (1.0 / dist)
	return normal, radius - dist, true
}

// Separating axis test. The contact point is the average of the corners of either box
// that lie inside the other.
@(private = "file")
oriented_box_oriented_box :: proc(a, b: Placed_Box) -> (contact: Contact, ok: bool) {
	axes_a := box_axes(a.angle)
	axes_b := box_axes(b.angle)
	dir := b.center - a.center
	contact.penetration = 1.0e30
	for axis in ([?]Vec2{axes_a[0], axes_a[1], axes_b[0], axes_b[1]}) {
		min_a, max_a := project(a, axes_a, axis)
		min_b, max_b := project(b, axes_b, axis)
		if max_a < min_b || max_b < min_a {
			return {}, false
		}
		o1, o2 := max_a - min_b, max_b - min_a
		overlap := o1 if o1 < o2 else o2
		if overlap < contact.penetration {
			contact.penetration = overlap
			contact.normal = axis if vector.dot(dir, axis) >= 0.0 else -axis
		}
	}

	sum: Vec2
	count := 0
	add_corners_inside :: proc(of, inside: Placed_Box, sum: ^Vec2, count: ^int) {
		he := of.half_extents
		for corner in ([?]Vec2{{-he.x, -he.y}, {he.x, -he.y}, {he.x, he.y}, {-he.x, he.y}}) {
			p := of.center + vector.rotate(corner, of.angle)
			local := vector.rotate(p - inside.center, -inside.angle)
			if abs(local.x) <= inside.half_extents.x && abs(local.y) <= inside.half_extents.y {
				sum^ += p
				count^ += 1
			}
		}
	}
	add_corners_inside(a, b, &sum, &count)
	add_corners_inside(b, a, &sum, &count)
	if count > 0 {
		contact.point = sum * (1.0 / f64(count))
	} else {
		// Edges cross with no corner inside.
		mid := (a.center + b.center) * 0.5
		contact.point = mid - contact.normal * (vector.dot(dir, contact.normal) * 0.5)
	}
	return contact, true
}

@(private = "file")
box_axes :: proc(angle: f64) -> [2]Vec2 {
	c, s := vector.cos(angle), vector.sin(angle)
	return {{c, s}, {-s, c}}
}

@(private = "file")
project :: proc(b: Placed_Box, axes: [2]Vec2, axis: Vec2) -> (lo, hi: f64) {
	c := vector.dot(b.center, axis)
	r := abs(vector.dot(axes[0], axis) * b.half_extents.x) + abs(vector.dot(axes[1], axis) * b.half_extents.y)
	return c - r, c + r
}
