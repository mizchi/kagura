# avatar3d

Plays a rigged model made by `just character`, or a prop such as a gate or a chest. The
game keeps its own physics and input; it passes the velocity in and gets a posed mesh back.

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

## Shared motions

A model does not need clips of its own. `MotionLibrary` holds the motions of one GLB
and fits them to the proportions of each model, matching bones by name.
`examples/demos-3d/character_starter/assets/characters/motions.glb` has 19 of them
(CC0). `idle`, `walk`, `run`, `jump` and `action` fill in for motions the character
list leaves out; every clip can be started by name.

```moonbit nocheck
let library = @avatar3d.MotionLibrary::from_glb(motions_bytes)
let avatar = @avatar3d.Avatar::from_glb(glb_bytes, spec, library~, image_id=700)

avatar.play("dance", playback=Loop) // whole body, until stop() or another play()
avatar.play("death", playback=Hold) // keeps the last pose
avatar.act(aim_direction, motion="sword") // upper body only

// Another character from the same model:
let rival = avatar.variant(height=2.0, color=red)
```

- A clip is fitted when it is first used, and only once per model.
- `play` returns `false` when no clip has that name. `playing()` tells what is showing.
- The hips move in proportion to the legs. The position is still the game's: a roll
  does not carry the character forward by itself.
- Bones the library does not have, such as those of a cape, keep their rest pose.
- A model without the bone `Hips` has no use for the library: its clips count as missing.

## Parts and stand-ins

A game can start before its models exist. `cast` in the character list says who plays
each part; the game asks for the part by name and never for a model.

```moonbit nocheck
for role in @avatar3d.parse_cast(index_json) {
  let body = role.block()      // a block of the part's size, until the model is there
  let body = role.dress(model) // the model of `role.character`, in the part's size
}
```

```json
"cast": {
  "rival": {"character": "mannequin", "height": 2.0, "color": "#ff7366"},
  "dragon": {"height": 3.0, "width": 4.0}
}
```

- A part without a `character` is a block with a mark for its face. It walks, turns and
  is drawn like a model. `"stand_in": true` marks a model that is only there for now.
- `is_stand_in` tells both from a finished model. `color` paints only stand-ins.
- `missing` lists the motions the game asked for in vain: what the finished model has to
  bring, or a name with a typing error. Every block lacks `idle`; a model without bones
  does not, as it needs no motion to stand still.
- Aim cameras at `head()` and keep their distance in proportion to `height()`. Then a
  scene still works when someone taller takes over.

The whole way of working is in
[docs/design/stand-ins.md](../../docs/design/stand-ins.md) (Japanese).

## Props

A GLB without a skin takes over a part in the same way. Each of its nodes is a bone, so
the clips in the file move them: a lid, the wings of a gate.

```moonbit nocheck
let gate = role.dress(@avatar3d.Avatar::from_glb(gate_bytes, spec, image_id=701))
gate.play("open", playback=Hold) // the clip `open` of the GLB, then stays open
```

- It gets the height of the part and keeps its proportions. Take the size for collisions
  from `role.width` and `role.depth`, which stay as they are when the model changes.
- Each material keeps its colour. One texture is read; a part with another one shows the
  colour of its material alone.
- `act` moves all of a model without the bone `Spine`.
- While the pose stays the same, as in a shut or an opened gate, no vertex is computed.

## The model

A character must face +Z and use the bone names of the rigging service; the pipeline
takes care of both. A prop must face +Z as well. `position` is where the feet stand, and
`height` in the character list sets the size.

The texture is decoded by the platform. Pass the result of `@gltf.base_color_image`
to `web_runtime_hooks.load_source_image` with the same `image_id`.

The mesh is posed on the CPU. In Arena 3D's three bundled characters (12,000
triangles) one update took about 0.6 ms on the JS target, measured with `moon bench
--release` in a Linux container. Many characters at once need a different approach.
