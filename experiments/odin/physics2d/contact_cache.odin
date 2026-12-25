package physics2d

import "core:mem"

// Last frame's impulses, for warm starting. Rebuilt every frame.
@(private)
Contact_Cache :: struct {
	rows:    Pair_Table, // body ids, smaller first
	entries: [dynamic]Cached_Contact,
}

@(private)
Cached_Contact :: struct {
	normal:          Vec2,
	normal_impulse:  f64,
	tangent_impulse: f64,
}

@(private)
contact_cache_init :: proc(c: ^Contact_Cache, allocator: mem.Allocator) {
	pair_table_init(&c.rows, allocator)
	c.entries = make([dynamic]Cached_Contact, allocator)
}

@(private)
contact_cache_destroy :: proc(c: ^Contact_Cache) {
	pair_table_destroy(&c.rows)
	delete(c.entries)
}

@(private)
contact_cache_clear :: proc(c: ^Contact_Cache) {
	pair_table_clear(&c.rows)
	clear(&c.entries)
}

@(private)
contact_cache_find :: proc(c: ^Contact_Cache, id_a, id_b: i32) -> (cached: Cached_Contact, found: bool) {
	row := pair_table_find(&c.rows, {min(id_a, id_b), max(id_a, id_b)}) or_return
	return c.entries[row], true
}

@(private)
contact_cache_store :: proc(c: ^Contact_Cache, id_a, id_b: i32, contact: Cached_Contact) {
	row, inserted := pair_table_put(&c.rows, {min(id_a, id_b), max(id_a, id_b)})
	if inserted {
		append(&c.entries, contact)
	} else {
		c.entries[row] = contact
	}
}
