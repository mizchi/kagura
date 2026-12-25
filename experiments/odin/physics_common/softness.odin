package physics_common

import "core:math"

// A spring and damper folded into a constraint row (TGS Soft).
Softness :: struct {
	gamma: f64,
	beta:  f64,
}

make_softness :: proc(hertz, damping_ratio, sub_dt: f64) -> Softness {
	if hertz == 0.0 {
		return {} // no spring: a rigid row that leaves the position error alone
	}
	omega := 2.0 * math.PI * hertz
	gamma := 1.0 / (sub_dt * (2.0 * damping_ratio * omega + sub_dt * omega * omega))
	return {gamma, sub_dt * omega * omega * gamma}
}

// A rigid joint still has to close its position error, or it would drift apart. It does so
// at the rate of a joint with 60 hertz and a damping ratio of 2, the defaults of Box2D v3
// for rigid joints.
make_joint_softness :: proc(hertz, damping_ratio, sub_dt: f64) -> Softness {
	if hertz == 0.0 {
		omega := 2.0 * math.PI * f64(60.0)
		return {gamma = 0.0, beta = omega / (2.0 * 2.0 + sub_dt * omega)}
	}
	return make_softness(hertz, damping_ratio, sub_dt)
}

// 1 / k, or 0 for a row nothing can move.
inverse_or_zero :: #force_inline proc "contextless" (k: f64) -> f64 {
	return 1.0 / k if k > 1.0e-12 else 0.0
}
