package tests

import "core:mem"

// Counts what is allocated through it.
Counting_Allocator :: struct {
	backing: mem.Allocator,
	count:   int,
}

counting_allocator :: proc(counting: ^Counting_Allocator) -> mem.Allocator {
	return {
		data = counting,
		procedure = proc(
			data: rawptr,
			mode: mem.Allocator_Mode,
			size, alignment: int,
			old_memory: rawptr,
			old_size: int,
			loc := #caller_location,
		) -> (
			[]byte,
			mem.Allocator_Error,
		) {
			counting := (^Counting_Allocator)(data)
			if mode != .Free && mode != .Free_All {
				counting.count += 1
			}
			return counting.backing.procedure(
				counting.backing.data, mode, size, alignment, old_memory, old_size, loc,
			)
		},
	}
}
