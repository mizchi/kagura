package physics3d

import "../collision3d"
import "../math3d"
import "core:math"

// When two moving spheres first touch, as a fraction of the step: 0 at its start, 1 at
// its end. `move_a` and `move_b` are how far each goes in the step.
sweep_sphere_sphere :: proc(
	center_a, move_a: Vec3,
	radius_a: f64,
	center_b, move_b: Vec3,
	radius_b: f64,
) -> (
	toi: f64,
	hit: bool,
) {
	r := radius_a + radius_b
	d := center_a - center_b
	v := move_a - move_b
	// |d + v t|^2 = r^2
	a := math3d.dot(v, v)
	b := math3d.dot(d, v)
	c := math3d.dot(d, d) - r * r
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

// When a moving sphere first touches a box that stays put: a ray against the box grown
// by the radius (with square corners).
sweep_sphere_aabb :: proc(center, move: Vec3, radius: f64, box: collision3d.Aabb) -> (toi: f64, hit: bool) {
	grown := collision3d.Aabb{box.min - radius, box.max + radius}
	if collision3d.aabb_contains(grown, center) {
		return 0.0, true
	}
	t_min, t_max := 0.0, 1.0
	if !collision3d.clip_to_slabs(center, move, grown, &t_min, &t_max) {
		return 0.0, false
	}
	return t_min, t_min >= 0.0 && t_min <= 1.0
}

// The earliest touch of a bullet with any other body in the next `dt`. Only sphere
// bullets against spheres and axis-aligned boxes are swept.
//
// Static boxes are left to `move_past_static_boxes`. One that the bullet slides on would
// hold it in place here.
@(private)
sweep_bullet :: proc(bullet_index: int, bodies: []Rigid_Body, dt: f64) -> (toi: f64, hit: bool) {
	bullet := &bodies[bullet_index]
	sphere := bullet.collider.(Sphere) or_return
	move := bullet.velocity * dt
	// A step shorter than half the body cannot jump over anything.
	if math3d.length(move) < sphere.radius * 0.5 {
		return
	}
	center := bullet.position + sphere.offset
	for &other, i in bodies {
		if _, is_sphere := other.collider.(Sphere); i == bullet_index || other.type == .Static && !is_sphere {
			continue
		}
		other_move := other.velocity * dt
		t: f64
		touched: bool
		switch s in other.collider {
		case Sphere:
			t, touched = sweep_sphere_sphere(
				center, move, sphere.radius,
				other.position + s.offset, other_move, s.radius,
			)
		case Aligned_Box:
			at := other.position + s.offset
			box := collision3d.Aabb{at - s.half_extents, at + s.half_extents}
			t, touched = sweep_sphere_aabb(center, move - other_move, sphere.radius, box)
		case Oriented_Box:
		}
		if touched && (!hit || t < toi) {
			toi, hit = t, true
		}
	}
	return
}

// What is left of a body's motion after this many static boxes in one substep is dropped.
MAX_STATIC_HITS :: 4

// Carries a fast body through one substep and tells where it ends up, if there is a static
// box in its way. Slow motion is left to the contact solver.
//
// A box takes away only the motion into it, and the body goes on along its surface, or
// away from it with restitution. Ending the substep at the box instead would hold a body
// that slides on a floor in place for good: gravity makes it hit the floor every time.
@(private)
move_past_static_boxes :: proc(body: ^Rigid_Body, bodies: []Rigid_Body, dt: f64) -> (position: Vec3, hit: bool) {
	move := body.velocity * dt
	limit := slow_motion_limit(body)
	if math3d.length_squared(move) < limit * limit {
		return
	}
	position = body.position
	left := dt
	for _ in 0 ..< MAX_STATIC_HITS {
		wall, found := sweep_static_boxes(body, position, bodies, move)
		if !found {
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
