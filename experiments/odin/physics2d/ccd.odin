package physics2d

import common "../physics_common"
import "../vector"

// How deep a bullet goes into what it hits. More than the `SLOP` that a body rests in a
// floor, or the bullet would run into the side of every tile of the floor it slides on.
// The price: a bullet that would graze something and not even get this deep flies past it.
@(private)
BULLET_DEPTH :: 4.0 * SLOP

// Moves a bullet through one substep and tells where it ends up. `start` holds where all
// bodies were at the beginning of the substep: those before the bullet have moved already.
//
// The bullet stays with what it hits for the rest of the substep, a little way in, so that
// the next `step` finds the two in contact and the solver settles the hit. Stopping short
// of it would leave them apart for good: the bullet would stand still at full speed.
@(private)
move_bullet :: proc(index: int, bodies: []Rigid_Body, start: []Vec2, dt: f64) -> Vec2 {
	bullet := &bodies[index]
	position, move := bullet.position, bullet.velocity * dt
	// Only circles are swept. One that moves less than a quarter of its radius in a substep
	// cannot get past the contact solver.
	circle, is_circle := bullet.collider.(Circle)
	if !is_circle || vector.length(move) < circle.radius * 0.25 {
		return position + move
	}
	left := 1.0
	for _ in 0 ..< common.MAX_SWEEP_HITS {
		hit, found := sweep_bullet(index, position + circle.offset, circle.radius, move, left, bodies, start, dt)
		if !found {
			return position + move
		}
		position += move * hit.toi
		left *= 1.0 - hit.toi
		move = hit.other_move * left
	}
	return position
}

@(private)
Bullet_Hit :: struct {
	toi:        f64, // as a fraction of what is left of the bullet's move
	other_move: Vec2, // how far what it hits goes in the whole substep
}

// The first body that a bullet hits along `move`, in the last fraction `left` of the
// substep.
@(private)
sweep_bullet :: proc(
	index: int,
	center: Vec2,
	radius: f64,
	move: Vec2,
	left: f64,
	bodies: []Rigid_Body,
	start: []Vec2,
	dt: f64,
) -> (
	hit: Bullet_Hit,
	ok: bool,
) {
	depth := min(radius * 0.25, BULLET_DEPTH)
	hit.toi = 1.0
	for &other, i in bodies {
		if i == index {
			continue
		}
		other_move: Vec2
		if i < index {
			other_move = other.position - start[i]
		} else if is_awake_dynamic(&other) {
			other_move = other.velocity * dt
		}
		// A circle is a point with a rounding.
		offset, half_extents: Vec2
		angle, rounding: f64
		switch s in other.collider {
		case Circle:
			offset, rounding = s.offset, s.radius
		case Box:
			offset, half_extents = s.offset, s.half_extents
		case Oriented_Box:
			offset, half_extents, angle = vector.rotate(s.offset, other.angle), s.half_extents, other.angle
		}
		target := start[i] + offset + other_move * (1.0 - left)
		toi, touched := common.sweep_point_box(
			vector.rotate(center - target, -angle),
			vector.rotate(move - other_move * left, -angle),
			half_extents,
			radius + rounding - depth,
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
is_bullet_hit :: proc "contextless" (a, b: ^Rigid_Body, normal: Vec2, dt: f64) -> bool {
	return (a.is_bullet || b.is_bullet) && vector.dot(a.velocity - b.velocity, normal) * dt > SLOP
}
