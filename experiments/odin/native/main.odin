// `kagura_odin fingerprint` prints the state of every scene as it runs, one line per
// checkpoint. `kagura_odin bench` times one step of each benchmark scene.
//
// `../moonbit` prints the same lines; `../compare.mjs` runs both.
package main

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
		world := scenes.build(scene.kind, scene.count)
		defer scenes.destroy(&world)
		for frame in i32(0) ..< scene.frames {
			scenes.advance(&world, scene.kind, frame)
			if (frame + 1) % 30 == 0 {
				fmt.printfln(
					"%s frame=%d contacts=%d asleep=%d %016x",
					scene.name,
					frame + 1,
					scenes.contact_count(&world),
					scenes.sleeping_count(&world),
					scenes.state_hash(&world),
				)
			}
		}
	}
	fmt.printfln("random %016x", hash_random())
	fmt.printfln("timestep %016x", hash_timestep())
}

mix :: scenes.mix_word

hash_random :: proc() -> u64 {
	h := scenes.HASH_START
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
	h := scenes.HASH_START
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
bench :: proc() {
	snapshot: scenes.Snapshot
	for scene in scenes.BENCH_SCENES {
		world := scenes.build(scene.kind, scene.count)
		defer scenes.destroy(&world)
		for _ in 0 ..< scene.frames {
			scenes.step(&world)
		}
		scenes.capture(&snapshot, &world)

		run :: proc(world: ^scenes.World, snapshot: ^scenes.Snapshot, iterations: int) -> time.Duration {
			began := time.tick_now()
			for _ in 0 ..< iterations {
				scenes.reset_and_step(world, snapshot)
			}
			return time.tick_since(began)
		}

		for warm: time.Duration; warm < WARM_UP; {
			warm += run(&world, &snapshot, 1)
		}
		iterations := 1
		for {
			took := run(&world, &snapshot, iterations)
			if took >= SAMPLE_TIME {
				break
			}
			iterations = max(iterations * 2, int(f64(iterations) * f64(SAMPLE_TIME) / f64(max(took, 1))))
		}
		samples: [SAMPLES]f64
		for &sample in samples {
			sample = time.duration_microseconds(run(&world, &snapshot, iterations)) / f64(iterations)
		}
		slice.sort(samples[:])
		fmt.printfln("%s %.4f", scene.name, samples[SAMPLES / 2])
	}
}
