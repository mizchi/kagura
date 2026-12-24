// Port of `core/random/rng.mbt`: seeded random numbers for game rules.
//
// The same seed gives the same numbers as the MoonBit version, so a saved seed
// means the same run in both. A 32-bit xorshift: small and fast, not for secrets.
package random

Rng :: struct {
	state: u32,
}

make_rng :: proc(seed: i32) -> Rng {
	rng := Rng{u32(seed) * 2654435761 + 0x9e3779b9}
	// Zero is the one state xorshift never leaves.
	if rng.state == 0 {
		rng.state = 1
	}
	// Seeds next to each other start alike; a few steps pull them apart.
	for _ in 0 ..< 4 {
		next(&rng)
	}
	return rng
}

@(private)
next :: proc(rng: ^Rng) -> u32 {
	x := rng.state
	x ~= x << 13
	x ~= x >> 17
	x ~= x << 5
	rng.state = x
	return x
}

// 0 to `limit - 1`. With nothing to choose from (`limit` of 0 or less) it is 0 and
// no number is used up.
below :: proc(rng: ^Rng, limit: i32) -> i32 {
	if limit <= 0 {
		return 0
	}
	return i32((next(rng) >> 4) % u32(limit))
}

// `low` to `high`, both included.
range :: proc(rng: ^Rng, low, high: i32) -> i32 {
	return low + below(rng, high - low + 1)
}

// 0.0 up to but not including 1.0, in steps of 2^-24.
unit :: proc(rng: ^Rng) -> f64 {
	return f64(below(rng, 1 << 24)) / (1 << 24)
}

// `low` up to but not including `high`.
between :: proc(rng: ^Rng, low, high: f64) -> f64 {
	return low + (high - low) * f64(below(rng, 1 << 24)) / (1 << 24)
}

// True with this probability, 0.0 to 1.0.
chance :: proc(rng: ^Rng, probability: f64) -> bool {
	return unit(rng) < probability
}

// True this many times out of a hundred. A number is used up even at 0 and 100, so
// changing a percentage does not shift the numbers after it.
percent :: proc(rng: ^Rng, percent: i32) -> bool {
	return below(rng, 100) < percent
}

// One element. `items` must not be empty.
pick :: proc(rng: ^Rng, items: []$T) -> T {
	return items[below(rng, i32(len(items)))]
}

// An index, each as likely as its weight. Weights are 0 or more, and at least one is
// positive.
weighted :: proc(rng: ^Rng, weights: []i32) -> int {
	total: i32
	for w in weights {
		total += w
	}
	roll := below(rng, total)
	for w, i in weights {
		if roll < w {
			return i
		}
		roll -= w
	}
	return len(weights) - 1
}

// Fisher-Yates, in place.
shuffle :: proc(rng: ^Rng, items: []$T) {
	for i := len(items) - 1; i > 0; i -= 1 {
		j := int(below(rng, i32(i + 1)))
		items[i], items[j] = items[j], items[i]
	}
}
