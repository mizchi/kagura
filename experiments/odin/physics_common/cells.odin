package physics_common

// Rounds down, and saturates like MoonBit's `Double::to_int`: converting an
// out-of-range float is undefined in Odin.
floor_to_i32 :: #force_inline proc "contextless" (x: f64) -> i32 {
	switch {
	case x != x:
		return 0
	case x >= f64(max(i32)):
		return max(i32)
	case x <= f64(min(i32)):
		return min(i32)
	}
	i := i32(x)
	return i - 1 if x < f64(i) else i
}
