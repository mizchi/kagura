package tests

import "../timestep"
import "core:testing"

@(test)
one_update_with_a_remainder :: proc(t: ^testing.T) {
	state: timestep.State
	updates, alpha := timestep.advance(&state, 20.0)
	testing.expect_value(t, updates, 1)
	testing.expect_value(t, state.tick, 1)
	testing.expect(t, abs(alpha - 0.2) <= 0.0001)
}

@(test)
the_remainder_carries_to_the_next_frame :: proc(t: ^testing.T) {
	state: timestep.State
	updates, _ := timestep.advance(&state, 10.0)
	testing.expect_value(t, updates, 0)
	updates, _ = timestep.advance(&state, 10.0)
	testing.expect_value(t, updates, 1)
	testing.expect_value(t, state.tick, 1)
}

@(test)
a_stall_is_capped_and_its_backlog_dropped :: proc(t: ^testing.T) {
	state: timestep.State
	updates, alpha := timestep.advance(&state, 1000.0, {60, 4})
	testing.expect_value(t, updates, 4)
	testing.expect_value(t, state.tick, 4)
	testing.expect_value(t, alpha, 0.0)
}
