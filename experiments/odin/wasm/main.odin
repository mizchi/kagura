// The scenes for a JavaScript host (`host.mjs`), which times them and gets `sin` and
// `cos` from its own `Math`, as the MoonBit JS target does.
package main

import "../scenes"
import "base:runtime"

FINGERPRINT := scenes.FINGERPRINT_SCENES
BENCH := scenes.BENCH_SCENES

scene: scenes.Scene
world: scenes.World
snapshot: scenes.Snapshot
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
	scenes.destroy(&world)
	world = scenes.build(scene.kind, scene.count)
	frame = 0
}

// One frame of a fingerprint run.
@(export)
advance :: proc "c" () {
	context = runtime.default_context()
	scenes.advance(&world, scene.kind, frame)
	frame += 1
}

@(export)
contact_count :: proc "c" () -> i32 {
	context = runtime.default_context()
	return i32(scenes.contact_count(&world))
}

@(export)
sleeping_count :: proc "c" () -> i32 {
	context = runtime.default_context()
	return i32(scenes.sleeping_count(&world))
}

@(export)
state_hash :: proc "c" () -> u64 {
	context = runtime.default_context()
	return scenes.state_hash(&world)
}

// Keep the current bodies as the state every benchmark iteration starts from.
@(export)
capture :: proc "c" () {
	context = runtime.default_context()
	scenes.capture(&snapshot, &world)
}

@(export)
reset_and_step :: proc "c" (iterations: i32) {
	context = runtime.default_context()
	for _ in 0 ..< iterations {
		scenes.reset_and_step(&world, &snapshot)
	}
}
