package physics2d

// Uniform-grid broadphase, rebuilt every frame.
Grid :: struct {
	inv_cell_size: f64,
	entries:       [dynamic]Grid_Entry,
	cells:         Pair_Table, // (cx, cy) -> row in `cell_items`
	cell_items:    [dynamic][dynamic]i32, // entry indices; rows past `cells` are empty and kept for reuse
	seen:          Pair_Table,
	pairs:         [dynamic][2]i32, // `find_pairs`'s result, smaller id first
}

Grid_Entry :: struct {
	id:   i32,
	aabb: Aabb,
}

grid_init :: proc(g: ^Grid, cell_size: f64, allocator := context.allocator) {
	g.inv_cell_size = 1.0 / cell_size
	g.entries = make([dynamic]Grid_Entry, allocator)
	pair_table_init(&g.cells, allocator)
	g.cell_items = make([dynamic][dynamic]i32, allocator)
	pair_table_init(&g.seen, allocator)
	g.pairs = make([dynamic][2]i32, allocator)
}

grid_destroy :: proc(g: ^Grid) {
	for items in g.cell_items {
		delete(items)
	}
	delete(g.entries)
	pair_table_destroy(&g.cells)
	delete(g.cell_items)
	pair_table_destroy(&g.seen)
	delete(g.pairs)
}

grid_clear :: proc(g: ^Grid) {
	clear(&g.entries)
	for &items in g.cell_items[:len(g.cells.keys)] {
		clear(&items)
	}
	pair_table_clear(&g.cells)
}

// Rounds down, and saturates like MoonBit's `Double::to_int`: converting an
// out-of-range float is undefined in Odin.
floor_to_i32 :: #force_inline proc "contextless" (x: f64) -> i32 {
	switch {
	case x != x:
		return 0
	case x >= f64(max(i32)):
		return max(i32)
	case x <= f64(min(i32)):
		return min(i32)
	}
	i := i32(x)
	return i - 1 if x < f64(i) else i
}

@(private)
Cell_Range :: struct {
	min, max: [2]i32,
}

@(private)
cell_range :: proc "contextless" (g: ^Grid, box: Aabb) -> Cell_Range {
	lo, hi := box.min * g.inv_cell_size, box.max * g.inv_cell_size
	return {{floor_to_i32(lo.x), floor_to_i32(lo.y)}, {floor_to_i32(hi.x), floor_to_i32(hi.y)}}
}

grid_insert :: proc(g: ^Grid, id: i32, box: Aabb) {
	index := i32(len(g.entries))
	append(&g.entries, Grid_Entry{id, box})
	cells := cell_range(g, box)
	for cx in cells.min.x ..= cells.max.x {
		for cy in cells.min.y ..= cells.max.y {
			row, _ := pair_table_put(&g.cells, {cx, cy})
			if int(row) == len(g.cell_items) {
				append(&g.cell_items, make([dynamic]i32, g.cell_items.allocator))
			}
			append(&g.cell_items[row], index)
		}
	}
}

// Every pair of entries whose boxes overlap, once each. The slice is valid until the
// next call.
//
// Cells are walked in first-touch order, and a pair counts as seen before its boxes are
// tested, so one rejected in a cell is not tried again from the next. The order reaches
// the solver, so it is part of the result.
grid_find_pairs :: proc(g: ^Grid) -> [][2]i32 {
	pair_table_clear(&g.seen)
	clear(&g.pairs)
	for &items in g.cell_items[:len(g.cells.keys)] {
		for index, i in items {
			a := g.entries[index]
			for other in items[i + 1:] {
				b := &g.entries[other]
				pair := [2]i32{min(a.id, b.id), max(a.id, b.id)}
				if _, new := pair_table_put(&g.seen, pair); new && aabb_intersects(a.aabb, b.aabb) {
					append(&g.pairs, pair)
				}
			}
		}
	}
	return g.pairs[:]
}

// The ids whose boxes overlap `box`, once each. The caller owns the result.
grid_query :: proc(g: ^Grid, box: Aabb, allocator := context.allocator) -> []i32 {
	result := make([dynamic]i32, allocator)
	pair_table_clear(&g.seen)
	cells := cell_range(g, box)
	for cx in cells.min.x ..= cells.max.x {
		for cy in cells.min.y ..= cells.max.y {
			row := pair_table_find(&g.cells, {cx, cy}) or_continue
			for index in g.cell_items[row] {
				entry := &g.entries[index]
				if !aabb_intersects(entry.aabb, box) {
					continue
				}
				if _, new := pair_table_put(&g.seen, {entry.id, 0}); new {
					append(&result, entry.id)
				}
			}
		}
	}
	return result[:]
}
