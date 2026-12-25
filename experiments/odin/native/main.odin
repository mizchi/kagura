// `kagura_odin fingerprint` prints the state of every scene as it runs, one line per
// checkpoint. `kagura_odin bench` times one step of each benchmark scene.
//
// `../moonbit` prints the same lines; `../compare.mjs` runs both.
package main

import "../physics2d"
import "../random"
import "../scenes"
import "../timestep"
import "core:fmt"
import "core:os"
import "core:slice"
import "core:time"

main :: proc() {
	command := os.args[1] if len(os.args) > 1 else ""
	switch command {
	case "fingerprint":
		fingerprint()
	case "bench":
		bench()
	case:
		fmt.eprintln("usage: kagura_odin fingerprint|bench")
		os.exit(2)
	}
}

fingerprint :: proc() {
	for scene in scenes.FINGERPRINT_SCENES {
		w: physics2d.World
		scenes.build(&w, scene.kind, scene.count)
		defer physics2d.destroy_world(&w)
		for frame in i32(0) ..< scene.frames {
			scenes.drive(&w, scene.kind, frame)
			physics2d.step(&w, scenes.DT)
			if (frame + 1) % 30 == 0 {
				fmt.printfln(
					"%s frame=%d contacts=%d asleep=%d %016x",
					scene.name,
					frame + 1,
					physics2d.contact_count(&w),
					scenes.sleeping_count(&w),
					scenes.hash_world(&w),
				)
			}
		}
	}
	fmt.printfln("random %016x", hash_random())
	fmt.printfln("timestep %016x", hash_timestep())
}

@(private)
mix :: proc(h: ^u64, word: u64) {
	h^ = (h^ ~ word) * 0x100000001b3
	h^ ~= h^ >> 32
}

hash_random :: proc() -> u64 {
	h: u64 = 0xcbf29ce484222325
	for seed in i32(-20) ..< 20 {
		rng := random.make_rng(seed * 7919)
		items := [?]i32{0, 1, 2, 3, 4, 5, 6, 7, 8, 9}
		for _ in 0 ..< 50 {
			mix(&h, u64(random.below(&rng, 1000)))
			mix(&h, u64(random.range(&rng, 3, 90)))
			mix(&h, transmute(u64)random.unit(&rng))
			mix(&h, transmute(u64)random.between(&rng, -2.0, 7.5))
			mix(&h, u64(random.chance(&rng, 0.3)))
			mix(&h, u64(random.percent(&rng, 40)))
			mix(&h, u64(random.weighted(&rng, {1, 0, 5, 2})))
			mix(&h, u64(random.pick(&rng, items[:])))
			random.shuffle(&rng, items[:])
			for item in items {
				mix(&h, u64(item))
			}
		}
	}
	return h
}

// Frame times from smooth to stalled, some of them negative.
hash_timestep :: proc() -> u64 {
	h: u64 = 0xcbf29ce484222325
	rng := random.make_rng(42)
	state: timestep.State
	for i in 0 ..< 2000 {
		elapsed := random.between(&rng, -5.0, 40.0)
		if i % 97 == 0 {
			elapsed = 900.0
		}
		config := timestep.Config{60, 5} if i % 3 != 0 else timestep.Config{0, 0}
		updates, alpha := timestep.advance(&state, elapsed, config)
		mix(&h, u64(updates))
		mix(&h, transmute(u64)alpha)
		mix(&h, u64(state.tick))
	}
	return h
}

// Long enough for a JavaScript engine to finish compiling the MoonBit version, which
// starts out several times slower than it ends up. All versions wait equally long.
WARM_UP :: 200 * time.Millisecond
SAMPLES :: 7
SAMPLE_TIME :: 10 * time.Millisecond

// Microseconds for one reset and step, as the median of `SAMPLES`.
//
// The reset is there because a step changes the world: without it a pile settles and
// falls asleep, and the benchmark ends up timing the sleeping path. It costs one copy of
// the bodies.
bench :: proc() {
	for scene in scenes.BENCH_SCENES {
		w: physics2d.World
		scenes.build(&w, scene.kind, scene.count)
		defer physics2d.destroy_world(&w)
		for _ in 0 ..< scene.frames {
			physics2d.step(&w, scenes.DT)
		}
		start := slice.clone(w.bodies[:])
		defer delete(start)

		run :: proc(w: ^physics2d.World, start: []physics2d.Rigid_Body, iterations: int) -> time.Duration {
			began := time.tick_now()
			for _ in 0 ..< iterations {
				copy(w.bodies[:], start)
				physics2d.step(w, scenes.DT)
			}
			return time.tick_since(began)
		}

		for warm: time.Duration; warm < WARM_UP; {
			warm += run(&w, start, 1)
		}
		iterations := 1
		for {
			took := run(&w, start, iterations)
			if took >= SAMPLE_TIME {
				break
			}
			iterations = max(iterations * 2, int(f64(iterations) * f64(SAMPLE_TIME) / f64(max(took, 1))))
		}
		samples: [SAMPLES]f64
		for &sample in samples {
			sample = time.duration_microseconds(run(&w, start, iterations)) / f64(iterations)
		}
		slice.sort(samples[:])
		fmt.printfln("%s %.4f", scene.name, samples[SAMPLES / 2])
	}
}
