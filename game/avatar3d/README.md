# avatar3d

Plays a rigged model made by `just character`. The game keeps its own physics and
input; it passes the velocity in and gets a posed mesh back.

```moonbit nocheck
let specs = @avatar3d.parse_character_list(index_json)
let avatar = @avatar3d.Avatar::from_glb(glb_bytes, specs[0], image_id=700)

// Every tick, after physics:
avatar.update(1.0 / 60.0, velocity=body.velocity, grounded=on_ground)

// On attack:
avatar.act(aim_direction)

// In the scene:
avatar.view(key="player", position=feet_position)
```

- `update` picks standing, walking, running or jumping, blends for 0.16 seconds and
  turns the character to where it moves. The thresholds are in body heights per
  second, so tall and short characters change pace at matching speeds.
- A walk or run from `just motion` was made at its own speed. The list keeps it in
  `paces`, in body heights per second, so that the feet do not slide.
- Being off the ground for up to 0.08 seconds counts as a bump, not a jump.
- `act` faces the given direction and plays the action over the current motion. Only
  the bones from `Spine` up (from `Neck` up for dragons) take part, so the legs keep
  walking.
- A recorded jump does not move the body up: the physics already does. It holds the
  highest pose until landing.
- Skeletons with `LeftWing` and `RightWing` get built-in motions, `winged_motions`.
  Clips named in the character list replace them.

The model must face +Z and use the bone names of the rigging service; the pipeline
takes care of both. `position` is where the feet stand, and `height` in the character
list sets the size.

The texture is decoded by the platform. Pass the result of `@gltf.base_color_image`
to `web_runtime_hooks.load_source_image` with the same `image_id`.

The mesh is posed on the CPU. In Arena 3D's three bundled characters (12,000
triangles) one update took about 0.6 ms on the JS target, measured with `moon bench
--release` in a Linux container. Many characters at once need a different approach.
