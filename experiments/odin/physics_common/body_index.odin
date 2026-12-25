package physics_common

import "core:mem"

// Finds bodies by id in an array that only ever grows.
Body_Index :: struct {
	rows:         Table(1), // id -> row
	index_of_row: [dynamic]i32,
	indexed:      int, // how many of the bodies are in `rows`
}

body_index_init :: proc(index: ^Body_Index, allocator: mem.Allocator) {
	table_init(&index.rows, allocator)
	index.index_of_row = make([dynamic]i32, allocator)
}

body_index_destroy :: proc(index: ^Body_Index) {
	table_destroy(&index.rows)
	delete(index.index_of_row)
}

// Where in `bodies` the body with this id is. If several have it, the first.
body_index_find :: proc(index: ^Body_Index, bodies: []$Body, id: i32) -> (at: i32, found: bool) {
	// Catching up is a suffix. It waits until someone looks a body up, because many worlds
	// never do.
	for index.indexed < len(bodies) {
		if _, new := table_put(&index.rows, [1]i32{bodies[index.indexed].id}); new {
			append(&index.index_of_row, i32(index.indexed))
		}
		index.indexed += 1
	}
	row := table_find(&index.rows, [1]i32{id}) or_return
	return index.index_of_row[row], true
}
