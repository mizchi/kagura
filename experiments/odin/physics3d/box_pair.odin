package physics3d

import "../math3d"
import "core:math"

// Two boxes that touch, and the direction in which they overlap least.
@(private)
Box_Pair :: struct {
	a, b:             Box_Frame,
	turn:             [3][3]f64, // [i][j]: axis i of A dot axis j of B
	delta_a, delta_b: Vec3, // from A to B, along the axes of each
	separation:       Separation,
	overlap:          f64,
}

@(private)
Box_Frame :: struct {
	center, half_extents: Vec3,
	axes:                 [3]Vec3,
}

// The direction to push two boxes apart in: the normal `i` of a face of A, the normal `j`
// of a face of B, or at right angles to the edge `i` of A and the edge `j` of B.
@(private)
Separation :: struct {
	kind: enum u8 {
		Face_Of_A,
		Face_Of_B,
		Edges,
	},
	i, j: int,
}

// The part of the face of one box that lies over a face of the other: `x` and `y` along
// that face, and `z` above it.
@(private = "file")
Outline :: struct {
	// Four cuts leave a square with eight corners at most. Where rounding dents it, a cut
	// can add half as many as there are: 4, 6, 9, 13, 19.
	corners: [20]Vec3,
	count:   int,
}

// The same axes as those of `box_axes`, but rounded as in the MoonBit version, which has
// both ways too.
@(private = "file")
box_frame :: proc "contextless" (box: Placed_Box) -> Box_Frame {
	q := box.rotation
	x2, y2, z2 := q.x + q.x, q.y + q.y, q.z + q.z
	return {
		box.center,
		box.half_extents,
		{
			{1.0 - (q.y * y2 + q.z * z2), q.x * y2 + q.w * z2, q.x * z2 - q.w * y2},
			{q.x * y2 - q.w * z2, 1.0 - (q.x * x2 + q.z * z2), q.y * z2 + q.w * x2},
			{q.x * z2 + q.w * y2, q.y * z2 - q.w * x2, 1.0 - (q.x * x2 + q.y * y2)},
		},
	}
}

// Separating axis test. False if some direction has the boxes apart: if any has, one of
// the six face normals or of the nine pairs of edges does.
@(private)
make_box_pair :: proc "contextless" (box_a, box_b: Placed_Box) -> (pair: Box_Pair, touch: bool) {
	pair.a, pair.b = box_frame(box_a), box_frame(box_b)
	half_a, half_b := pair.a.half_extents, pair.b.half_extents
	delta := pair.b.center - pair.a.center
	for i in 0 ..< 3 {
		pair.delta_a[i] = math3d.dot(delta, pair.a.axes[i])
		pair.delta_b[i] = math3d.dot(delta, pair.b.axes[i])
		for j in 0 ..< 3 {
			pair.turn[i][j] = math3d.dot(pair.a.axes[i], pair.b.axes[j])
		}
	}
	turn := &pair.turn
	pair.overlap = 1.0e30

	// How much less than the ones before it a direction has to overlap to be chosen. Two
	// faces that lie on each other overlap by the same amount, and so do the edges around
	// them. Rounding would choose between them anew every step, which takes the contacts of
	// a box at rest from one box to the other.
	PREFERENCE :: 0.95

	for i in 0 ..< 3 {
		reach := half_a[i] + half_b[0] * abs(turn[i][0]) + half_b[1] * abs(turn[i][1]) + half_b[2] * abs(turn[i][2])
		try_separation(&pair, reach - abs(pair.delta_a[i]), 1.0, {.Face_Of_A, i, 0}) or_return
	}
	for j in 0 ..< 3 {
		reach := half_b[j] + half_a[0] * abs(turn[0][j]) + half_a[1] * abs(turn[1][j]) + half_a[2] * abs(turn[2][j])
		try_separation(&pair, reach - abs(pair.delta_b[j]), PREFERENCE, {.Face_Of_B, 0, j}) or_return
	}
	for i in 0 ..< 3 {
		i1, i2 := (i + 1) % 3, (i + 2) % 3
		for j in 0 ..< 3 {
			c := turn[i][j]
			length_sq := 1.0 - c * c
			// Edges that run the same way span no direction that the faces lack.
			if length_sq < 1.0e-12 {
				continue
			}
			j1, j2 := (j + 1) % 3, (j + 2) % 3
			reach :=
				half_a[i1] * abs(turn[i2][j]) +
				half_a[i2] * abs(turn[i1][j]) +
				half_b[j1] * abs(turn[i][j2]) +
				half_b[j2] * abs(turn[i][j1])
			distance := pair.delta_a[i2] * turn[i1][j] - pair.delta_a[i1] * turn[i2][j]
			room := reach - abs(distance)
			if room <= 0.0 {
				return pair, false
			}
			// If they almost do, it can still have long boxes apart, but it is no good as a
			// normal: the least turn of a box would swing it around.
			if length_sq < 1.0e-6 {
				continue
			}
			try_separation(&pair, room / math.sqrt(length_sq), PREFERENCE, {.Edges, i, j}) or_return
		}
	}
	return pair, true
}

// False if the boxes are apart.
@(private = "file")
try_separation :: #force_inline proc "contextless" (
	pair: ^Box_Pair,
	overlap, preference: f64,
	separation: Separation,
) -> bool {
	if overlap <= 0.0 {
		return false
	}
	if overlap < pair.overlap * preference {
		pair.overlap = overlap
		pair.separation = separation
	}
	return true
}

// From A to B.
@(private = "file")
pair_normal :: proc "contextless" (pair: ^Box_Pair) -> (normal: Vec3) {
	s := pair.separation
	switch s.kind {
	case .Face_Of_A:
		normal = pair.a.axes[s.i]
	case .Face_Of_B:
		normal = pair.b.axes[s.j]
	case .Edges:
		normal = math3d.normalize(math3d.cross(pair.a.axes[s.i], pair.b.axes[s.j]))
	}
	return normal if math3d.dot(pair.b.center - pair.a.center, normal) >= 0.0 else -normal
}

// One contact for the whole pair: on the larger box, next to the center of the smaller one,
// so that a small box on a large slab is held up from below, not from the middle of the slab.
@(private)
middle_contact :: proc "contextless" (pair: ^Box_Pair) -> Contact {
	box, across := pair.b, -pair.delta_b
	if math3d.length_squared(pair.a.half_extents) > math3d.length_squared(pair.b.half_extents) {
		box, across = pair.a, pair.delta_a
	}
	point := box.center
	for axis, i in box.axes {
		point += axis * clamp(across[i], -box.half_extents[i], box.half_extents[i])
	}
	return {pair_normal(pair), pair.overlap, point}
}

// Where the boxes touch: at up to four corners of the area that two faces share, or
// between two edges that cross.
@(private)
pair_contacts :: proc "contextless" (pair: ^Box_Pair, buffer: ^[4]Contact) -> []Contact {
	if pair.separation.kind == .Edges {
		buffer[0] = edge_contact(pair)
		return buffer[:1]
	}
	return face_contacts(pair, buffer)
}

// Halfway between the nearest points of the two edges.
@(private = "file")
edge_contact :: proc "contextless" (pair: ^Box_Pair) -> Contact {
	normal := pair_normal(pair)
	i, j := pair.separation.i, pair.separation.j
	on_a, on_b := pair.a.center, pair.b.center
	for k in 0 ..< 3 {
		if axis, half := pair.a.axes[k], pair.a.half_extents[k]; k != i {
			on_a += axis * (half if math3d.dot(axis, normal) >= 0.0 else -half)
		}
		if axis, half := pair.b.axes[k], pair.b.half_extents[k]; k != j {
			on_b += axis * (-half if math3d.dot(axis, normal) >= 0.0 else half)
		}
	}
	u, v := pair.a.axes[i], pair.b.axes[j]
	c := math3d.dot(u, v)
	between := on_b - on_a
	du, dv := math3d.dot(between, u), math3d.dot(between, v)
	end_a, end_b := pair.a.half_extents[i], pair.b.half_extents[j]
	// The nearest point of A, then the nearest of B to that one, and back: edges that run
	// almost the same way can be nearest far beyond their ends.
	along_a := clamp((du - c * dv) / (1.0 - c * c), -end_a, end_a)
	along_b := clamp(c * along_a - dv, -end_b, end_b)
	along_a = clamp(c * along_b + du, -end_a, end_a)
	on_a += u * along_a
	on_b += v * along_b
	return {normal, pair.overlap, (on_a + on_b) * 0.5}
}

@(private = "file")
face_contacts :: proc "contextless" (pair: ^Box_Pair, buffer: ^[4]Contact) -> []Contact {
	normal := pair_normal(pair)
	// The box whose face was chosen, the other one, and that one as seen along the axes of
	// the first.
	box, other := pair.a, pair.b
	k, outward := pair.separation.i, normal
	across, turn := pair.delta_a, pair.turn
	if pair.separation.kind == .Face_Of_B {
		box, other = pair.b, pair.a
		k, outward = pair.separation.j, -normal
		across = -pair.delta_b
		for i in 0 ..< 3 {
			for j in 0 ..< 3 {
				turn[i][j] = pair.turn[j][i]
			}
		}
	}
	up := 1.0 if math3d.dot(box.axes[k], outward) > 0.0 else -1.0
	// The face of the other box that looks against the chosen one most.
	m := 0
	for j in 1 ..< 3 {
		if abs(turn[k][j]) > abs(turn[k][m]) {
			m = j
		}
	}
	u, v := (k + 1) % 3, (k + 2) % 3
	p, q := (m + 1) % 3, (m + 2) % 3
	half_m := other.half_extents[m] if turn[k][m] * up < 0.0 else -other.half_extents[m]
	outline, spare: Outline = ---, ---
	outline.count = 0
	for sign in ([4][2]f64{{1, 1}, {-1, 1}, {-1, -1}, {1, -1}}) {
		half_p, half_q := other.half_extents[p] * sign[0], other.half_extents[q] * sign[1]
		at: Vec3 // along the axes of the box
		for i in 0 ..< 3 {
			at[i] = across[i] + turn[i][m] * half_m + turn[i][p] * half_p + turn[i][q] * half_q
		}
		push_corner(&outline, {at[u], at[v], at[k] * up - box.half_extents[k]})
	}
	cut(&outline, &spare, 0, 1.0, box.half_extents[u])
	cut(&spare, &outline, 1, 1.0, box.half_extents[v])
	cut(&outline, &spare, 0, -1.0, box.half_extents[u])
	cut(&spare, &outline, 1, -1.0, box.half_extents[v])
	keep_corners_below(&outline)
	for corner, i in outline.corners[:outline.count] {
		height := box.half_extents[k] + corner.z * 0.5 // halfway between the corner and the face
		buffer[i] = {
			normal      = normal,
			penetration = -corner.z,
			point       = box.center + box.axes[u] * corner.x + box.axes[v] * corner.y + outward * height,
		}
	}
	return buffer[:outline.count]
}

@(private = "file")
push_corner :: #force_inline proc "contextless" (o: ^Outline, corner: Vec3) {
	o.corners[o.count] = corner
	o.count += 1
}

// Write to `to` the part of `from` where `sign` times the coordinate `axis` is at most `limit`.
@(private = "file")
cut :: proc "contextless" (from, to: ^Outline, axis: int, sign, limit: f64) {
	to.count = 0
	for corner, i in from.corners[:from.count] {
		next := from.corners[0 if i + 1 == from.count else i + 1]
		room, next_room := limit - corner[axis] * sign, limit - next[axis] * sign
		if room >= 0.0 {
			push_corner(to, corner)
		}
		if (room >= 0.0) != (next_room >= 0.0) {
			push_corner(to, corner + (next - corner) * (room / (room - next_room)))
		}
	}
}

// Those above the face do not touch it. Four are enough: more would hold the box no better,
// and cost a constraint each.
@(private = "file")
keep_corners_below :: proc "contextless" (o: ^Outline) {
	count := 0
	for corner in o.corners[:o.count] {
		if corner.z < 0.0 {
			o.corners[count] = corner
			count += 1
		}
	}
	o.count = count
	if count > 4 {
		widest := widest_corners(o.corners[:count])
		copy(o.corners[:], widest[:])
		o.count = 4
	}
}

// The deepest corner, the one farthest from it, and the two that with them span the widest
// area, in the order in which they lie around it. Stacks stood better when the solver took
// neighbours one after the other than with opposite corners first.
@(private = "file")
widest_corners :: proc "contextless" (corners: []Vec3) -> [4]Vec3 {
	deepest := corners[0]
	for corner in corners {
		if corner.z < deepest.z {
			deepest = corner
		}
	}
	farthest, far := corners[0], math.NEG_INF_F64
	for corner in corners {
		dx, dy := corner.x - deepest.x, corner.y - deepest.y
		if distance_sq := dx * dx + dy * dy; distance_sq > far {
			farthest, far = corner, distance_sq
		}
	}
	one, wide := corners[0], math.NEG_INF_F64
	for corner in corners {
		if area := abs(double_area(deepest, farthest, corner)); area > wide {
			one, wide = corner, area
		}
	}
	// The last lies outside the triangle of the others, as far as possible.
	side := -1.0 if double_area(deepest, farthest, one) >= 0.0 else 1.0
	other := corners[0]
	wide = math.NEG_INF_F64
	for corner in corners {
		area := max(
			double_area(deepest, farthest, corner) * side,
			double_area(farthest, one, corner) * side,
			double_area(one, deepest, corner) * side,
		)
		if area > wide {
			other, wide = corner, area
		}
	}
	return {deepest, one, farthest, other}
}

// Twice the area of a triangle, seen from above. Negative if it turns clockwise.
@(private = "file")
double_area :: #force_inline proc "contextless" (a, b, c: Vec3) -> f64 {
	return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
}
