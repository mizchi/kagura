package collision3d

import common "../physics_common"

// Uniform-grid broadphase, rebuilt every frame.
Grid :: struct {
	inv_cell_size: f64,
	entries:       [dynamic]Grid_Entry,
	cells:         common.Table(3), // cell -> row in `cell_items`
	cell_items:    [dynamic][dynamic]i32, // entry indices; rows past `cells` are empty and kept for reuse
	pairs:         [dynamic][2]i32, // `grid_find_pairs`'s result, smaller id first
}

Grid_Entry :: struct {
	aabb:       Aabb,
	first_cell: [3]i32, // the lowest it covers on each axis
	id:         i32,
}

grid_init :: proc(g: ^Grid, cell_size: f64, allocator := context.allocator) {
	g.inv_cell_size = 1.0 / cell_size
	g.entries = make([dynamic]Grid_Entry, allocator)
	common.table_init(&g.cells, allocator)
	g.cell_items = make([dynamic][dynamic]i32, allocator)
	g.pairs = make([dynamic][2]i32, allocator)
}

grid_destroy :: proc(g: ^Grid) {
	for items in g.cell_items {
		delete(items)
	}
	delete(g.entries)
	common.table_destroy(&g.cells)
	delete(g.cell_items)
	delete(g.pairs)
}

grid_clear :: proc(g: ^Grid) {
	clear(&g.entries)
	for &items in g.cell_items[:len(g.cells.keys)] {
		clear(&items)
	}
	common.table_clear(&g.cells)
}

@(private)
cell_of :: proc "contextless" (g: ^Grid, p: Vec3) -> [3]i32 {
	at := p * g.inv_cell_size
	return {common.floor_to_i32(at.x), common.floor_to_i32(at.y), common.floor_to_i32(at.z)}
}

grid_insert :: proc(g: ^Grid, id: i32, box: Aabb) {
	index := i32(len(g.entries))
	first, last := cell_of(g, box.min), cell_of(g, box.max)
	append(&g.entries, Grid_Entry{box, first, id})
	for cx in first.x ..= last.x {
		for cy in first.y ..= last.y {
			for cz in first.z ..= last.z {
				// The contact cache has keys of the same length, and with two callers the compiler
				// no longer inlines this on its own. That made a step up to a third longer.
				row, _ := #force_inline common.table_put(&g.cells, [3]i32{cx, cy, cz})
				if int(row) == len(g.cell_items) {
					append(&g.cell_items, make([dynamic]i32, g.cell_items.allocator))
				}
				append(&g.cell_items[row], index)
			}
		}
	}
}

// Every pair of entries whose boxes overlap, once each. The slice is valid until the
// next call.
//
// Cells are walked in first-touch order. The order reaches the solver, so it is part of
// the result.
grid_find_pairs :: proc(g: ^Grid) -> [][2]i32 {
	clear(&g.pairs)
	for cell, row in g.cells.keys {
		items := g.cell_items[row][:]
		for index, i in items {
			a := &g.entries[index]
			for other in items[i + 1:] {
				b := &g.entries[other]
				// Two entries can share many cells. The pair belongs to the lowest of them.
				if shares_first(a.first_cell, b.first_cell, cell) && aabb_intersects(a.aabb, b.aabb) {
					append(&g.pairs, [2]i32{min(a.id, b.id), max(a.id, b.id)})
				}
			}
		}
	}
	return g.pairs[:]
}

// Whether `cell` is the lowest that two entries, which both cover it, have in common.
@(private)
shares_first :: #force_inline proc "contextless" (first_a, first_b, cell: [3]i32) -> bool {
	return(
		max(first_a.x, first_b.x) == cell.x &&
		max(first_a.y, first_b.y) == cell.y &&
		max(first_a.z, first_b.z) == cell.z \
	)
}
