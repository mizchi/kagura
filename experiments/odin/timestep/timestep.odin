// Port of `core/fixed_timestep.mbt`: how many fixed updates one rendered frame runs.
package timestep

Config :: struct {
	tps:                   i32,
	max_updates_per_frame: i32,
}

DEFAULT_CONFIG :: Config {
	tps                   = 60,
	max_updates_per_frame = 5,
}

// Carried from frame to frame. The zero value is the initial state.
State :: struct {
	accumulator_ms: f64,
	tick:           i32,
}

// Advance `state` by one rendered frame. `alpha` is how far the frame lies between the
// last update and the next one, for interpolation.
advance :: proc(state: ^State, elapsed_ms: f64, config := DEFAULT_CONFIG) -> (updates: i32, alpha: f64) {
	tps := config.tps if config.tps > 0 else 60
	max_updates := config.max_updates_per_frame if config.max_updates_per_frame > 0 else 1
	tick_ms := 1000.0 / f64(tps)

	accumulator := state.accumulator_ms + (0.0 if elapsed_ms < 0.0 else elapsed_ms)
	for accumulator >= tick_ms && updates < max_updates {
		accumulator -= tick_ms
		updates += 1
	}
	// Spiral-of-death protection: drop the remaining backlog once capped.
	if updates == max_updates && accumulator >= tick_ms {
		accumulator = 0.0
	}

	state.accumulator_ms = accumulator
	state.tick += updates
	return updates, accumulator / tick_ms
}
