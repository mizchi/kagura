package physics3d

import "../math3d"
import common "../physics_common"

// How deep a bullet goes into what it hits. More than the `SLOP` that a body rests in
// another, or the bullet would run into the side of every box in a row that it slides on.
// The price: a bullet that would graze something and not even get this deep flies past it.
@(private)
BULLET_DEPTH :: 4.0 * SLOP

// Carries a fast body through one substep and tells where it ends up, if anything is in
// its way. Slow motion is left to the contact solver.
//
// A static box takes away only the motion into it, and the body goes on along its surface,
// or away from it with restitution. Ending the substep at the box instead would hold a body
// that slides on a floor in place for good: gravity makes it hit the floor every time.
//
// A bullet is stopped by all other bodies too. It stays with what it hits for the rest of
// the substep, a little way in, so that the next `step` finds the two in contact and the
// solver settles the hit. Stopping short of it would leave them apart for good: the bullet
// would stand still at full speed.
//
// `start` holds where all bodies were at the beginning of the substep, if there is a
// bullet: those before the body have moved already.
@(private)
move_fast_body :: proc(index: int, bodies: []Rigid_Body, start: []Vec3, dt: f64) -> (position: Vec3, hit: bool) {
	body := &bodies[index]
	move := body.velocity * dt
	limit := slow_motion_limit(body)
	if math3d.length_squared(move) < limit * limit {
		return
	}
	position = body.position
	left := dt
	for _ in 0 ..< common.MAX_SWEEP_HITS {
		wall, at_wall := sweep_static_boxes(body, position, bodies, move)
		if body.is_bullet {
			other, at_other := sweep_bullet(index, position, move, left / dt, bodies, start, dt)
			if at_other && !(at_wall && wall.toi < other.toi) {
				hit = true
				position += move * other.toi
				left *= 1.0 - other.toi
				move = other.other_move * (left / dt)
				continue
			}
		}
		if !at_wall {
			return position + move, hit
		}
		hit = true
		position += move * wall.toi
		if closing := math3d.dot(body.velocity, wall.normal); closing < 0.0 {
			body.velocity += wall.normal * (-(1.0 + wall.restitution) * closing)
		}
		left *= 1.0 - wall.toi
		move = body.velocity * left
	}
	return
}

@(private)
Bullet_Hit :: struct {
	toi:        f64, // as a fraction of what is left of the bullet's move
	other_move: Vec3, // how far what it hits goes in the whole substep
}

// The first body that a bullet at `position` hits along `move`, in the last fraction `left`
// of the substep. Static boxes are left to `sweep_static_boxes`. Only spheres are swept.
@(private)
sweep_bullet :: proc(
	index: int,
	position, move: Vec3,
	left: f64,
	bodies: []Rigid_Body,
	start: []Vec3,
	dt: f64,
) -> (
	hit: Bullet_Hit,
	ok: bool,
) {
	bullet := bodies[index].collider.(Sphere) or_return
	center := position + bullet.offset
	depth := min(bullet.radius * 0.25, BULLET_DEPTH)
	hit.toi = 1.0
	for &other, i in bodies {
		sphere, is_sphere := other.collider.(Sphere)
		if i == index || other.type == .Static && !is_sphere {
			continue
		}
		other_move: Vec3
		if i < index {
			other_move = other.position - start[i]
		} else if is_awake_dynamic(&other) {
			other_move = other.velocity * dt
		}
		target := place_box_at(&other, start[i] + other_move * (1.0 - left))
		if is_sphere { // a point with a rounding
			target.half_extents = {}
		}
		into_box := math3d.conjugate(target.rotation)
		toi, touched := common.sweep_point_box(
			math3d.rotate(into_box, center - target.center),
			math3d.rotate(into_box, move - other_move * left),
			target.half_extents,
			bullet.radius + sphere.radius - depth,
			SLOP,
		)
		if touched && toi <= hit.toi {
			hit, ok = {toi, other_move}, true
		}
	}
	return
}

// Whether a bullet closes in too fast for a soft contact, which would leave it almost a
// third of its speed after a whole `step` and hold it in place for several of them. A rigid
// one stops it at once, and makes it bounce as far as its restitution says.
@(private)
is_bullet_hit :: proc "contextless" (a, b: ^Rigid_Body, normal: Vec3, dt: f64) -> bool {
	return (a.is_bullet || b.is_bullet) && math3d.dot(a.velocity - b.velocity, normal) * dt > SLOP
}

// A quarter of the smallest half extent. A body that moves less than this in a substep
// cannot get past the contact solver.
@(private)
slow_motion_limit :: proc(body: ^Rigid_Body) -> f64 {
	half := place_box(body).half_extents
	return min(half.x, half.y, half.z) * 0.25
}

@(private)
Static_Hit :: struct {
	toi:         f64,
	normal:      Vec3, // out of the static box
	restitution: f64,
}

// The first static box that a body at `position` runs into on its way along `move`, which
// keeps thin floors and walls closed to fast bodies. The body does not turn on the way. A
// sphere is tested as a point against the static box grown by the radius (with square
// corners).
//
// What overlaps from the start is left to the contact solver.
@(private)
sweep_static_boxes :: proc(
	body: ^Rigid_Body,
	position: Vec3,
	bodies: []Rigid_Body,
	move: Vec3,
) -> (
	hit: Static_Hit,
	ok: bool,
) {
	moving := place_box_at(body, position)
	// A body that rests on a box is about `SLOP` deep in it. Along the surface it must not
	// run into the side of the next box, which is as high.
	skim_depth := min(slow_motion_limit(body), 4.0 * SLOP)
	_, is_sphere := body.collider.(Sphere)
	moving_axes := box_axes(moving.rotation)
	hit.toi = 1.0
	for &other in bodies {
		if _, other_is_sphere := other.collider.(Sphere); other.type != .Static || other_is_sphere {
			continue
		}
		target := place_box(&other)
		target_axes := box_axes(target.rotation)
		tests: Separating_Axes
		add_face_axes(&tests, target_axes)
		if !is_sphere {
			add_face_axes(&tests, moving_axes)
			add_edge_axes(&tests, moving_axes, target_axes)
		}
		delta := moving.center - target.center
		enter, leave := -1.0e30, 1.0
		normal: Vec3
		apart := false
		for axis in tests.axes[:tests.count] {
			reach :=
				box_reach(target_axes, target.half_extents, axis) +
				(moving.half_extents.x if is_sphere else box_reach(moving_axes, moving.half_extents, axis))
			offset := math3d.dot(delta, axis)
			speed := math3d.dot(move, axis)
			if abs(speed) <= SLOP && abs(offset + speed) >= reach - skim_depth {
				// Apart, or no deeper than what the contact solver takes care of.
				apart = true
				break
			}
			if abs(speed) < 1.0e-12 {
				continue
			}
			t1, t2 := (-reach - offset) / speed, (reach - offset) / speed
			if near := min(t1, t2); near > enter {
				enter = near
				normal = -axis if speed > 0.0 else axis
			}
			leave = min(leave, max(t1, t2))
			if enter > leave {
				apart = true
				break
			}
		}
		if !apart && enter >= -1.0e-9 && enter <= hit.toi && leave > 0.0 {
			hit = {max(enter, 0.0), normal, min(body.restitution, other.restitution)}
			ok = true
		}
	}
	return
}
