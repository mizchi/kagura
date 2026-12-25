package physics_common

import "core:math"

// What is left of a body's motion after this many hits in one substep is dropped.
MAX_SWEEP_HITS :: 4

// When a point that moves by `move` first comes within `reach` of a box around the origin,
// as a fraction of the move. A point that closes in by less than `slop` does not count: the
// contact solver can deal with it.
//
// The distance to a box is a convex function of time, so Newton's method comes up to the
// hit from below and never skips it.
sweep_point_box :: proc "contextless" (point, move, half_extents: [$N]f64, reach, slop: f64) -> (toi: f64, hit: bool) {
	for _ in 0 ..< 32 {
		at := point + move * toi
		square, approach: f64
		for axis in 0 ..< N {
			away := at[axis] - clamp(at[axis], -half_extents[axis], half_extents[axis])
			square += away * away
			approach += move[axis] * away
		}
		distance := math.sqrt(square)
		closing := -approach / distance
		if !(closing > slop) { // not `<=`: inside the box this is NaN
			return 0.0, false
		}
		gap := distance - reach
		if gap < 1.0e-9 {
			return toi, true
		}
		toi += gap / closing
		if toi > 1.0 {
			return 0.0, false
		}
	}
	return 0.0, false
}
