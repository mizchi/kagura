package physics3d

import "../math3d"

// A collider as a box in the world.
@(private)
Placed_Box :: struct {
	center, half_extents: Vec3,
	rotation:             Quaternion,
}

// For a sphere, the box around it.
@(private)
place_box :: proc "contextless" (body: ^Rigid_Body) -> Placed_Box {
	return place_box_at(body, body.position)
}

// As if the body was at `position`.
@(private)
place_box_at :: proc "contextless" (body: ^Rigid_Body, position: Vec3) -> Placed_Box {
	switch s in body.collider {
	case Sphere:
		return {position + s.offset, s.radius, math3d.IDENTITY}
	case Aligned_Box:
		return {position + s.offset, s.half_extents, math3d.IDENTITY}
	case Oriented_Box:
		return {position + math3d.rotate(body.rotation, s.offset), s.half_extents, body.rotation}
	}
	return {}
}

@(private)
box_axes :: proc "contextless" (rotation: Quaternion) -> [3]Vec3 {
	return {
		math3d.rotate(rotation, math3d.UNIT_X),
		math3d.rotate(rotation, math3d.UNIT_Y),
		math3d.rotate(rotation, math3d.UNIT_Z),
	}
}

// How far a box reaches from its center along `direction`.
@(private)
box_reach :: #force_inline proc "contextless" (axes: [3]Vec3, half_extents, direction: Vec3) -> f64 {
	return(
		abs(math3d.dot(axes[0], direction)) * half_extents.x +
		abs(math3d.dot(axes[1], direction)) * half_extents.y +
		abs(math3d.dot(axes[2], direction)) * half_extents.z \
	)
}

// The directions to test two boxes along. If they are apart, they are apart along the
// normal of a face of one of them, or at right angles to an edge of each.
@(private)
Separating_Axes :: struct {
	axes:  [15]Vec3,
	count: int,
}

@(private)
add_face_axes :: proc "contextless" (s: ^Separating_Axes, box: [3]Vec3) {
	for axis in box {
		s.axes[s.count] = axis
		s.count += 1
	}
}

@(private)
add_edge_axes :: proc "contextless" (s: ^Separating_Axes, box_a, box_b: [3]Vec3) {
	for a in box_a {
		for b in box_b {
			axis := math3d.cross(a, b)
			if math3d.length_squared(axis) > 1.0e-12 { // else the edges are parallel
				s.axes[s.count] = math3d.normalize(axis)
				s.count += 1
			}
		}
	}
}
