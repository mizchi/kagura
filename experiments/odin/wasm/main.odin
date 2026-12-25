// The scenes for a JavaScript host (`host.mjs`), which times them and gets `sin` and
// `cos` from its own `Math`, as the MoonBit JS target does.
package main

import "../physics2d"
import "../scenes"
import "base:runtime"

FINGERPRINT := scenes.FINGERPRINT_SCENES
BENCH := scenes.BENCH_SCENES

scene: scenes.Scene
world: physics2d.World
start: [dynamic]physics2d.Rigid_Body
frame: i32

main :: proc() {}

@(export)
scene_count :: proc "c" (bench: bool) -> i32 {
	return i32(len(BENCH) if bench else len(FINGERPRINT))
}

@(export)
scene_name :: proc "c" () -> rawptr {
	return raw_data(scene.name)
}

@(export)
scene_name_length :: proc "c" () -> i32 {
	return i32(len(scene.name))
}

@(export)
scene_frames :: proc "c" () -> i32 {
	return scene.frames
}

@(export)
load_scene :: proc "c" (bench: bool, index: i32) {
	context = runtime.default_context()
	scene = BENCH[index] if bench else FINGERPRINT[index]
	physics2d.destroy_world(&world)
	scenes.build(&world, scene.kind, scene.count)
	frame = 0
}

// One frame of a fingerprint run.
@(export)
advance :: proc "c" () {
	context = runtime.default_context()
	scenes.drive(&world, scene.kind, frame)
	physics2d.step(&world, scenes.DT)
	frame += 1
}

@(export)
contact_count :: proc "c" () -> i32 {
	context = runtime.default_context()
	return i32(physics2d.contact_count(&world))
}

@(export)
sleeping_count :: proc "c" () -> i32 {
	context = runtime.default_context()
	return i32(scenes.sleeping_count(&world))
}

@(export)
state_hash :: proc "c" () -> u64 {
	context = runtime.default_context()
	return scenes.hash_world(&world)
}

// Keep the current bodies as the state every benchmark iteration starts from.
@(export)
capture :: proc "c" () {
	context = runtime.default_context()
	clear(&start)
	append(&start, ..world.bodies[:])
}

@(export)
reset_and_step :: proc "c" (iterations: i32) {
	context = runtime.default_context()
	for _ in 0 ..< iterations {
		copy(world.bodies[:], start[:])
		physics2d.step(&world, scenes.DT)
	}
}
