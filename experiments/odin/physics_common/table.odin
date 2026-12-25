// What `physics2d` and `physics3d` share. A game does not need it.
package physics_common

import "core:mem"

// Maps a tuple of `N` integers to a row number, counting rows from 0 in the order the
// tuples were first put in. Callers keep their own columns next to it, indexed by row.
//
// The MoonBit version writes one of these out by hand for each use (grid cells, seen
// pairs, contact cache, body ids), because a `Map` keyed on `Int64` is a `BigInt` per
// lookup on the JS target. That does not apply here, but the row order does matter: cells
// and pairs are walked in first-touch order, and pair order reaches the solver. Odin's
// own `map` does not keep one.
//
// `clear` keeps the memory, so a table rebuilt every frame stops allocating.
Table :: struct($N: int) {
	slots: [dynamic]i32, // row + 1, and 0 is empty; the length is a power of two
	keys:  [dynamic][N]i32,
}

@(private)
INITIAL_SLOTS :: 64

table_init :: proc(t: ^Table($N), allocator: mem.Allocator) {
	t.slots = make([dynamic]i32, INITIAL_SLOTS, allocator)
	t.keys = make([dynamic][N]i32, allocator)
}

table_destroy :: proc(t: ^Table($N)) {
	delete(t.slots)
	delete(t.keys)
}

table_clear :: proc(t: ^Table($N)) {
	mem.zero_slice(t.slots[:])
	clear(&t.keys)
}

// A spatial hash with one prime per integer, avalanched. Without the final mix,
// neighbouring keys land in neighbouring slots and a grid walk probes long runs.
@(private)
hash :: #force_inline proc "contextless" (key: [$N]i32) -> u32 {
	primes := [3]u32{73856093, 19349663, 83492791}
	h: u32
	#unroll for i in 0 ..< N {
		h ~= u32(key[i]) * primes[i]
	}
	h ~= h >> 16
	h *= 0x45d9f3b
	h ~= h >> 16
	return h
}

table_find :: proc(t: ^Table($N), key: [N]i32) -> (row: i32, found: bool) {
	mask := u32(len(t.slots) - 1)
	for slot := hash(key) & mask;; slot = (slot + 1) & mask {
		stored := t.slots[slot]
		if stored == 0 {
			return -1, false
		}
		if t.keys[stored - 1] == key {
			return stored - 1, true
		}
	}
}

// The row for `key`, adding it if it is not there yet.
table_put :: proc(t: ^Table($N), key: [N]i32) -> (row: i32, inserted: bool) {
	mask := u32(len(t.slots) - 1)
	slot := hash(key) & mask
	for ;; slot = (slot + 1) & mask {
		stored := t.slots[slot]
		if stored == 0 {
			break
		}
		if t.keys[stored - 1] == key {
			return stored - 1, false
		}
	}
	append(&t.keys, key)
	count := len(t.keys)
	t.slots[slot] = i32(count)
	if count * 4 > len(t.slots) * 3 {
		table_grow(t)
	}
	return i32(count - 1), true
}

@(private)
table_grow :: proc(t: ^Table($N)) {
	resize(&t.slots, len(t.slots) * 2)
	mem.zero_slice(t.slots[:])
	mask := u32(len(t.slots) - 1)
	for key, row in t.keys {
		slot := hash(key) & mask
		for t.slots[slot] != 0 {
			slot = (slot + 1) & mask
		}
		t.slots[slot] = i32(row + 1)
	}
}
