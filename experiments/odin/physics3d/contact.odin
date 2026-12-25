package physics3d

import "../collision3d"
import "../math3d"
import "core:math"

// Where two bodies touch: once, or up to four times between two boxes. The result is part of
// `buffer`.
//
// Once is enough for a ball, and for boxes that cannot turn. A box that can needs the corners
// of the face it lies on: held at one point below its center it has nothing to stand on, so
// friction tips it over and it comes to rest on an edge.
generate_contacts :: proc(a, b: ^Rigid_Body, buffer: ^[4]Contact) -> []Contact {
	_, ball_a := a.collider.(Sphere)
	_, ball_b := b.collider.(Sphere)
	if !ball_a && !ball_b && (a.inv_inertia > 0.0 || b.inv_inertia > 0.0) {
		pair, touch := make_box_pair(place_box(a), place_box(b))
		return pair_contacts(&pair, buffer) if touch else nil
	}
	contact, touch := generate_contact(a, b)
	buffer[0] = contact
	return buffer[:1] if touch else nil
}

// One contact that stands for all those of two bodies, or `ok == false` when they do not
// touch.
generate_contact :: proc(a, b: ^Rigid_Body) -> (contact: Contact, ok: bool) {
	switch sa in a.collider {
	case Sphere:
		center := a.position + sa.offset
		switch sb in b.collider {
		case Sphere:
			return sphere_sphere(center, sa.radius, b.position + sb.offset, sb.radius)
		case Aligned_Box:
			contact = box_sphere(b.position + sb.offset, sb.half_extents, center, sa.radius) or_return
			contact.normal = -contact.normal
			return contact, true
		case Oriented_Box:
			return oriented_box_sphere(place_box(b), center, sa.radius, sphere_is_a = true)
		}
	case Aligned_Box:
		switch sb in b.collider {
		case Sphere:
			return box_sphere(a.position + sa.offset, sa.half_extents, b.position + sb.offset, sb.radius)
		case Aligned_Box:
			return box_box(a.position + sa.offset, sa.half_extents, b.position + sb.offset, sb.half_extents)
		case Oriented_Box:
			return oriented_box_oriented_box(place_box(a), place_box(b))
		}
	case Oriented_Box:
		switch sb in b.collider {
		case Sphere:
			return oriented_box_sphere(place_box(a), b.position + sb.offset, sb.radius, sphere_is_a = false)
		case Aligned_Box, Oriented_Box:
			return oriented_box_oriented_box(place_box(a), place_box(b))
		}
	}
	return
}

@(private = "file")
sphere_sphere :: proc(center_a: Vec3, r_a: f64, center_b: Vec3, r_b: f64) -> (contact: Contact, ok: bool) {
	diff := center_b - center_a
	dist_sq := math3d.length_squared(diff)
	r_sum := r_a + r_b
	if dist_sq >= r_sum * r_sum {
		return
	}
	dist := math.sqrt(dist_sq)
	normal := math3d.UNIT_Y if dist < 1.0e-12 else diff * (1.0 / dist)
	penetration := r_sum - dist
	return {normal, penetration, center_a + normal * (r_a - penetration * 0.5)}, true
}

// Two boxes with the axes of the world.
@(private = "file")
box_box :: proc(center_a, half_a, center_b, half_b: Vec3) -> (contact: Contact, ok: bool) {
	diff := center_b - center_a
	overlap := half_a + half_b - math3d.abs_components(diff)
	if overlap.x <= 0.0 || overlap.y <= 0.0 || overlap.z <= 0.0 {
		return
	}
	axis := 2
	if overlap.x <= overlap.y && overlap.x <= overlap.z {
		axis = 0
	} else if overlap.y <= overlap.z {
		axis = 1
	}
	contact.normal[axis] = 1.0 if diff[axis] >= 0.0 else -1.0
	contact.penetration = overlap[axis]
	// The middle of the overlap. Halfway between the centers would be far from a small box
	// near the edge of a wide floor, and turn the floor's support into spin.
	lo := math3d.max_components(center_a - half_a, center_b - half_b)
	hi := math3d.min_components(center_a + half_a, center_b + half_b)
	contact.point = (lo + hi) * 0.5
	return contact, true
}

// A box with the axes of the world, and a sphere. `normal` points from the box to the
// sphere.
@(private = "file")
box_sphere :: proc(box_center, half_extents, center: Vec3, radius: f64) -> (contact: Contact, ok: bool) {
	box := collision3d.Aabb{box_center - half_extents, box_center + half_extents}
	if collision3d.aabb_contains(box, center) {
		// The sphere's center is inside: leave through the nearest face.
		depth := math.INF_F64
		outward: Vec3
		for axis in 0 ..< 3 {
			if d := center[axis] - box.min[axis]; d < depth {
				depth, outward = d, 0.0
				outward[axis] = -1.0
			}
			if d := box.max[axis] - center[axis]; d < depth {
				depth, outward = d, 0.0
				outward[axis] = 1.0
			}
		}
		return {outward, depth + radius, center + outward * depth}, true
	}
	closest := collision3d.aabb_closest_point(box, center)
	diff := center - closest
	dist_sq := math3d.length_squared(diff)
	if dist_sq >= radius * radius {
		return
	}
	dist := math.sqrt(dist_sq)
	normal := math3d.UNIT_Y if dist < 1.0e-12 else diff * (1.0 / dist)
	return {normal, radius - dist, closest}, true
}

@(private = "file")
oriented_box_sphere :: proc(
	box: Placed_Box,
	center: Vec3,
	radius: f64,
	sphere_is_a: bool,
) -> (
	contact: Contact,
	ok: bool,
) {
	local := math3d.rotate(math3d.conjugate(box.rotation), center - box.center)
	contact = box_sphere(math3d.ZERO, box.half_extents, local, radius) or_return
	if sphere_is_a {
		// Before the normal is rotated, because after it a zero would get the other sign.
		contact.normal = -contact.normal
	}
	contact.normal = math3d.rotate(box.rotation, contact.normal)
	contact.point = box.center + math3d.rotate(box.rotation, contact.point)
	return contact, true
}

@(private = "file")
oriented_box_oriented_box :: proc(a, b: Placed_Box) -> (contact: Contact, ok: bool) {
	pair := make_box_pair(a, b) or_return
	return middle_contact(&pair), true
}
