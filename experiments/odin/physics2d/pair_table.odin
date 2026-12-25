package physics2d

import "core:mem"

// Maps a pair of integers to a row number, counting rows from 0 in the order the pairs
// were first put in. Callers keep their own columns next to it, indexed by row.
//
// The MoonBit version has four of these written out by hand (grid cells, seen pairs,
// contact cache, body ids), because a `Map` keyed on `Int64` is a `BigInt` per lookup on
// the JS target. That does not apply here, but the row order does matter: cells and
// pairs are walked in first-touch order, and pair order reaches the solver. Odin's own
// `map` does not keep one.
//
// `clear` keeps the memory, so a table rebuilt every frame stops allocating.
@(private)
Pair_Table :: struct {
	slots: [dynamic]i32, // row + 1, and 0 is empty; the length is a power of two
	keys:  [dynamic][2]i32,
}

@(private)
INITIAL_SLOTS :: 64

@(private)
pair_table_init :: proc(t: ^Pair_Table, allocator: mem.Allocator) {
	t.slots = make([dynamic]i32, INITIAL_SLOTS, allocator)
	t.keys = make([dynamic][2]i32, allocator)
}

@(private)
pair_table_destroy :: proc(t: ^Pair_Table) {
	delete(t.slots)
	delete(t.keys)
}

@(private)
pair_table_clear :: proc(t: ^Pair_Table) {
	mem.zero_slice(t.slots[:])
	clear(&t.keys)
}

// Two-prime spatial hash, avalanched. Without the final mix, neighbouring keys land in
// neighbouring slots and a grid walk probes long runs.
@(private)
pair_hash :: #force_inline proc "contextless" (key: [2]i32) -> u32 {
	h := (u32(key.x) * 73856093) ~ (u32(key.y) * 19349663)
	h ~= h >> 16
	h *= 0x45d9f3b
	h ~= h >> 16
	return h
}

@(private)
pair_table_find :: proc(t: ^Pair_Table, key: [2]i32) -> (row: i32, found: bool) {
	mask := u32(len(t.slots) - 1)
	for slot := pair_hash(key) & mask;; slot = (slot + 1) & mask {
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
@(private)
pair_table_put :: proc(t: ^Pair_Table, key: [2]i32) -> (row: i32, inserted: bool) {
	mask := u32(len(t.slots) - 1)
	slot := pair_hash(key) & mask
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
		pair_table_grow(t)
	}
	return i32(count - 1), true
}

@(private)
pair_table_grow :: proc(t: ^Pair_Table) {
	resize(&t.slots, len(t.slots) * 2)
	mem.zero_slice(t.slots[:])
	mask := u32(len(t.slots) - 1)
	for key, row in t.keys {
		slot := pair_hash(key) & mask
		for t.slots[slot] != 0 {
			slot = (slot + 1) & mask
		}
		t.slots[slot] = i32(row + 1)
	}
}
