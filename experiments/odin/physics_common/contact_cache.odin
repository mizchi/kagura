package physics_common

import "core:mem"

// Last frame's impulses, for warm starting. Rebuilt every frame.
Contact_Cache :: struct($Vector: typeid) {
	rows:    Table(3), // body ids, smaller first, and which of the contacts between them
	entries: [dynamic]Cached_Contact(Vector),
}

Cached_Contact :: struct($Vector: typeid) {
	normal:          Vector,
	normal_impulse:  f64,
	tangent_impulse: f64,
}

contact_cache_init :: proc(c: ^Contact_Cache($V), allocator: mem.Allocator) {
	table_init(&c.rows, allocator)
	c.entries = make([dynamic]Cached_Contact(V), allocator)
}

contact_cache_destroy :: proc(c: ^Contact_Cache($V)) {
	table_destroy(&c.rows)
	delete(c.entries)
}

contact_cache_clear :: proc(c: ^Contact_Cache($V)) {
	table_clear(&c.rows)
	clear(&c.entries)
}

contact_cache_find :: proc(
	c: ^Contact_Cache($V),
	id_a, id_b: i32,
	point: i32 = 0,
) -> (
	cached: Cached_Contact(V),
	found: bool,
) {
	row := table_find(&c.rows, [3]i32{min(id_a, id_b), max(id_a, id_b), point}) or_return
	return c.entries[row], true
}

contact_cache_store :: proc(c: ^Contact_Cache($V), id_a, id_b: i32, contact: Cached_Contact(V), point: i32 = 0) {
	row, inserted := table_put(&c.rows, [3]i32{min(id_a, id_b), max(id_a, id_b), point})
	if inserted {
		append(&c.entries, contact)
	} else {
		c.entries[row] = contact
	}
}
