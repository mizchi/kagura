package tests

import "../random"
import "core:slice"
import "core:testing"

// The numbers `core/random/rng_test.mbt` expects.
@(test)
a_seed_gives_the_moonbit_numbers :: proc(t: ^testing.T) {
	rng := random.make_rng(1)
	for expected in ([?]i32{488, 961, 707, 671, 182, 327, 510, 239}) {
		testing.expect_value(t, random.below(&rng, 1000), expected)
	}
}

@(test)
choosing_from_nothing_uses_up_no_number :: proc(t: ^testing.T) {
	a, b := random.make_rng(5), random.make_rng(5)
	testing.expect_value(t, random.below(&a, 0), 0)
	testing.expect_value(t, random.below(&a, -3), 0)
	testing.expect_value(t, random.range(&a, 4, 3), 4)
	testing.expect_value(t, random.below(&a, 100), random.below(&b, 100))
}

@(test)
ranges_stay_inside_their_ends_and_reach_both :: proc(t: ^testing.T) {
	rng := random.make_rng(3)
	seen: [7]int
	for _ in 0 ..< 700 {
		seen[random.range(&rng, -3, 3) + 3] += 1
		x := random.between(&rng, 2.0, 2.5)
		testing.expect(t, x >= 2.0 && x < 2.5)
		u := random.unit(&rng)
		testing.expect(t, u >= 0.0 && u < 1.0)
	}
	for count in seen {
		testing.expect(t, count > 60 && count < 140)
	}
}

@(test)
never_and_always_are_exact_and_cost_one_number_each :: proc(t: ^testing.T) {
	a, b := random.make_rng(11), random.make_rng(11)
	for _ in 0 ..< 200 {
		testing.expect(t, !random.percent(&a, 0))
		testing.expect(t, random.percent(&a, 100))
		random.below(&b, 2)
		random.below(&b, 2)
	}
	testing.expect_value(t, random.below(&a, 1000), random.below(&b, 1000))
}

@(test)
weights_are_odds :: proc(t: ^testing.T) {
	rng := random.make_rng(9)
	picked: [4]int
	for _ in 0 ..< 4000 {
		picked[random.weighted(&rng, {1, 0, 2, 1})] += 1
	}
	testing.expect_value(t, picked[1], 0)
	testing.expect(t, abs(picked[2] - 2000) < 160)
}

@(test)
a_shuffle_keeps_every_item :: proc(t: ^testing.T) {
	rng := random.make_rng(2)
	items, sorted: [20]int
	for i in 0 ..< len(items) {
		items[i], sorted[i] = i, i
	}
	random.shuffle(&rng, items[:])
	testing.expect(t, items != sorted)
	testing.expect(t, slice.contains(sorted[:], random.pick(&rng, items[:])))
	slice.sort(items[:])
	testing.expect_value(t, items, sorted)
}
