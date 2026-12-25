package physics3d

import "../collision3d"
import "../math3d"
import "core:math"

// The contact between two bodies, or `ok == false` when they do not touch. There is one
// at most, even between two faces.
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

// Separating axis test.
@(private = "file")
oriented_box_oriented_box :: proc(a, b: Placed_Box) -> (contact: Contact, ok: bool) {
	axes_a, axes_b := box_axes(a.rotation), box_axes(b.rotation)
	tests: Separating_Axes
	add_face_axes(&tests, axes_a)
	add_face_axes(&tests, axes_b)
	add_edge_axes(&tests, axes_a, axes_b)
	delta := b.center - a.center
	contact.penetration = 1.0e30
	for axis in tests.axes[:tests.count] {
		along := math3d.dot(delta, axis)
		overlap := box_reach(axes_a, a.half_extents, axis) + box_reach(axes_b, b.half_extents, axis) - abs(along)
		if overlap <= 0.0 {
			return {}, false
		}
		if overlap < contact.penetration {
			contact.penetration = overlap
			contact.normal = axis if along >= 0.0 else -axis
		}
	}
	// The point of the larger box that is closest to the center of the smaller one, so that
	// a small box on a large slab is held up from below, not from the middle of the slab.
	surface, point := b, a.center
	if math3d.length_squared(a.half_extents) > math3d.length_squared(b.half_extents) {
		surface, point = a, b.center
	}
	local := math3d.rotate(math3d.conjugate(surface.rotation), point - surface.center)
	closest := math3d.clamp_components(local, -surface.half_extents, surface.half_extents)
	contact.point = surface.center + math3d.rotate(surface.rotation, closest)
	return contact, true
}
