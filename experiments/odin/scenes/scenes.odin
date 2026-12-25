// Scenes that `../moonbit` builds the same way, for comparing the two implementations, and
// the operations `../native` and `../wasm` need to run one.
package scenes

import "../physics2d"
import "../physics3d"

DT :: 1.0 / 60.0

Kind :: union {
	Kind_2D,
	Kind_3D,
}

Scene :: struct {
	name:   string,
	kind:   Kind,
	count:  i32,
	frames: i32, // simulated before the benchmark, or for the fingerprint
}

FINGERPRINT_SCENES :: [?]Scene {
	{"pile_256", Kind_2D.Pile, 256, 240},
	{"scatter_64", Kind_2D.Scatter, 64, 60},
	{"resting_64", Kind_2D.Resting, 64, 90},
	{"rope_64", Kind_2D.Rope, 64, 240},
	{"hinge_64", Kind_2D.Hinge, 64, 240},
	{"boxes_60", Kind_2D.Boxes, 60, 300},
	{"tumble_60", Kind_2D.Tumble, 60, 300},
	{"bullets_24", Kind_2D.Bullets, 24, 90},
	{"shots_90", Kind_2D.Shots, 90, 120},
	{"relax_60", Kind_2D.Relax, 60, 240},
	{"overlap_48", Kind_2D.Overlap, 48, 60},
	{"lean_64", Kind_2D.Lean, 64, 150},
	{"rigid_60", Kind_2D.Rigid, 60, 240},
	{"pile3d_216", Kind_3D.Pile, 216, 240},
	{"scatter3d_64", Kind_3D.Scatter, 64, 60},
	{"resting3d_64", Kind_3D.Resting, 64, 90},
	{"rope3d_64", Kind_3D.Rope, 64, 240},
	{"ball_chain3d_64", Kind_3D.Ball_Chain, 64, 240},
	{"boxes3d_60", Kind_3D.Boxes, 60, 300},
	{"tumble3d_60", Kind_3D.Tumble, 60, 300},
	{"bullets3d_60", Kind_3D.Bullets, 60, 90},
	{"walls3d_48", Kind_3D.Walls, 48, 120},
	{"slide3d_60", Kind_3D.Slide, 60, 120},
	{"relax3d_60", Kind_3D.Relax, 60, 240},
	{"overlap3d_144", Kind_3D.Overlap, 144, 60},
	{"lean3d_64", Kind_3D.Lean, 64, 150},
	{"rigid3d_60", Kind_3D.Rigid, 60, 240},
	{"hit3d_36", Kind_3D.Hit, 36, 120},
	{"stacks3d_80", Kind_3D.Stacks, 80, 180},
}

BENCH_SCENES :: [?]Scene {
	{"step_pile_64", Kind_2D.Pile, 64, 8},
	{"step_pile_256", Kind_2D.Pile, 256, 8},
	{"step_pile_1024", Kind_2D.Pile, 1024, 8},
	{"step_scatter_1024", Kind_2D.Scatter, 1024, 8},
	{"step_resting_256", Kind_2D.Resting, 256, 40},
	{"step_rope_256", Kind_2D.Rope, 256, 8},
	{"step_hinge_256", Kind_2D.Hinge, 256, 8},
	{"step_pile3d_64", Kind_3D.Pile, 64, 8},
	{"step_pile3d_256", Kind_3D.Pile, 256, 8},
	{"step_pile3d_1024", Kind_3D.Pile, 1024, 8},
	{"step_scatter3d_1024", Kind_3D.Scatter, 1024, 8},
	{"step_resting3d_256", Kind_3D.Resting, 256, 40},
	{"step_rope3d_256", Kind_3D.Rope, 256, 8},
	{"step_ball_chain3d_256", Kind_3D.Ball_Chain, 256, 8},
	{"step_stacks3d_240", Kind_3D.Stacks, 240, 8},
}

World :: union {
	physics2d.World,
	physics3d.World,
}

build :: proc(kind: Kind, count: i32) -> (world: World) {
	switch k in kind {
	case Kind_2D:
		w: physics2d.World
		build_2d(&w, k, count)
		world = w
	case Kind_3D:
		w: physics3d.World
		build_3d(&w, k, count)
		world = w
	}
	return
}

destroy :: proc(world: ^World) {
	switch &w in world {
	case physics2d.World:
		physics2d.destroy_world(&w)
	case physics3d.World:
		physics3d.destroy_world(&w)
	}
	world^ = nil
}

// One frame of a fingerprint: the scene's input, and then a step.
advance :: proc(world: ^World, kind: Kind, frame: i32) {
	switch &w in world {
	case physics2d.World:
		drive_2d(&w, kind.(Kind_2D), frame)
	case physics3d.World:
		drive_3d(&w, kind.(Kind_3D), frame)
	}
	step(world)
}

step :: proc(world: ^World) {
	switch &w in world {
	case physics2d.World:
		physics2d.step(&w, DT)
	case physics3d.World:
		physics3d.step(&w, DT)
	}
}

contact_count :: proc(world: ^World) -> int {
	switch &w in world {
	case physics2d.World:
		return physics2d.contact_count(&w)
	case physics3d.World:
		return physics3d.contact_count(&w)
	}
	return 0
}

sleeping_count :: proc(world: ^World) -> (count: int) {
	switch &w in world {
	case physics2d.World:
		for &body in w.bodies {
			count += int(body.is_sleeping)
		}
	case physics3d.World:
		for &body in w.bodies {
			count += int(body.is_sleeping)
		}
	}
	return
}

// Of every bit of the state a frame leaves behind.
state_hash :: proc(world: ^World) -> u64 {
	switch &w in world {
	case physics2d.World:
		return hash_2d(&w)
	case physics3d.World:
		return hash_3d(&w)
	}
	return 0
}

// The bodies that every benchmark iteration starts from.
//
// Resetting them is part of what is timed. Without it a pile would settle and fall
// asleep, and the benchmark would end up timing the sleeping path.
Snapshot :: struct {
	bodies_2d: [dynamic]physics2d.Rigid_Body,
	bodies_3d: [dynamic]physics3d.Rigid_Body,
}

capture :: proc(snapshot: ^Snapshot, world: ^World) {
	clear(&snapshot.bodies_2d)
	clear(&snapshot.bodies_3d)
	switch &w in world {
	case physics2d.World:
		append(&snapshot.bodies_2d, ..w.bodies[:])
	case physics3d.World:
		append(&snapshot.bodies_3d, ..w.bodies[:])
	}
}

reset_and_step :: proc(world: ^World, snapshot: ^Snapshot) {
	switch &w in world {
	case physics2d.World:
		copy(w.bodies[:], snapshot.bodies_2d[:])
		physics2d.step(&w, DT)
	case physics3d.World:
		copy(w.bodies[:], snapshot.bodies_3d[:])
		physics3d.step(&w, DT)
	}
}

HASH_START :: u64(0xcbf29ce484222325)

// FNV-1a over 64-bit words, with the high half folded back so that exponent bits count.
mix_word :: proc(h: ^u64, word: u64) {
	h^ = (h^ ~ word) * 0x100000001b3
	h^ ~= h^ >> 32
}

@(private)
mix :: proc(h: ^u64, values: ..f64) {
	for value in values {
		mix_word(h, transmute(u64)value)
	}
}

@(private)
RADIUS :: 0.5
@(private)
PILE_SPACING :: 0.98 // under one diameter, so neighbours start in contact
@(private)
PILE_JITTER :: 0.02
@(private)
SCATTER_SPACING :: 8.0 // no two bodies share a cell
@(private)
CHAIN_LINK :: 3.0 // links never touch
@(private)
RESTING_SPACING :: 2.0
@(private)
STATIC_ID :: 1_000_000

// The LCG of `bench_fixtures.mbt`.
@(private)
Jitter :: struct {
	state: u32,
}

// In [-1, 1).
@(private)
next_signed :: proc(j: ^Jitter) -> f64 {
	j.state = j.state * 1664525 + 1013904223
	return f64((j.state >> 8) & 0xFFFFFF) / 8388608.0 - 1.0
}

// The side of the smallest square with room for `count` bodies.
@(private)
grid_columns :: proc(count: i32) -> i32 {
	columns: i32 = 1
	for columns * columns < count {
		columns += 1
	}
	return columns
}
