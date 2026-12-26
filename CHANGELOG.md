# Changelog

All notable changes to this project will be documented in this file.

## [Unreleased]

### Migration

- The project that `kagura new --web` makes is a finished small game on playkit, no
  longer a bare `@engine.run` loop. `--factory` projects keep the bare loop.
- Projects made by `kagura new --web` use TypeScript: `web.ts` and `vite.config.ts`
  instead of `web.mjs` and `vite.config.mjs`. A factory kit that replaces the page script
  has to supply `web.ts`, or its own `index.html`. The runner of a factory project is
  `factory/run.ts`, and the steps of the guard kit are `.ts` too. The CLI's host is
  TypeScript as well: from a checkout run `node cmd/kagura/main.ts`. The tools in
  `scripts/` have the extension `.ts` instead of `.mjs`; Node.js 24 runs them directly.
- `kagura_game/avatar3d.AvatarSpec` has a new field, `stand_in`. Code that writes such a
  struct out has to set it; `parse_character_list` does.
- Remove `-lwgpu_native` and the `KAGURA_NATIVE_WGPU_*` variables from the
  `cc-link-flags` of native executables. Those variables are gone, and wgpu-native
  v27 cannot be linked next to v29. An executable that imports
  `mizchi/native_runtime_hooks` needs neither a `link` section nor the prebuild
  script. GLFW still has to be installed.
- On Windows, build with `MBT_WGPU_LINK_MODE=dynamic` and point
  `MBT_WGPU_NATIVE_LIB` at `wgpu_native.dll`, also when running the game.
  `scripts/setup-wgpu-native.sh` downloads the DLL and prints both values.
- `mizchi/native_runtime_hooks/gfx_wgpu_native` no longer has `TriangleContext`, the
  raw WebGPU bindings, and the `planned_*`, `runtime_payload_*`, `runtime_last_*`
  and offscreen functions. Draw with `render_frame_from_commands`, register images
  with `register_source_image_rgba8`, and read `runtime_source_image_size`,
  `runtime_source_image_pixel` and `runtime_source_image_generation`.

- The native renderer and the browser now clip commands to their `dst_regions`, like
  the CPU rasterizer. A command for the whole screen has to
  pass `dst.width` and `dst.height`. With a fixed size, a larger window is cut off.

- `particle3d.ParticleManager` draws billboards as instances, up to 1,024 per command,
  instead of one mesh. `vertex_scratch` and `index_scratch` are replaced by
  `instance_scratch`. Submit its commands before the next call to
  `append_draw_commands`, which writes over their uniforms.

### Added

- `updates_per_second` for `@engine.run`, `run_game`, `start` and `start_game`, and for
  `@scene.run` and `run_game`: the game is updated that often on every display. Without it
  `update` still runs once for every frame shown, so that a game that moves by the same
  amount each time is twice as fast at 120 Hz. Projects made by `kagura new --3d` and the
  examples that move that way ask for 60. The updates fall evenly on the frames although
  no clock is exact; `kagura_core.pace_updates` is the rule. See
  `docs/architecture/runtime-sessions.md`.
- `kagura_game/avatar3d`: a model without bones can take over a part, so that a gate or a
  chest starts as a block and is replaced like a character. Its nodes move by the clips in
  the GLB (`avatar.play("open", playback=Hold)`), and every material keeps its colour.
  `just character <name> "--glb <model> --kind prop --role <part>"` shrinks a model and
  registers it. See `docs/design/stand-ins.md`.
- `kagura_engine/gltf.jointed_model_from_gltf`: a GLB as a skeleton, clips and one mesh
  for each material, with or without a skin.
- `kagura play ... "storyboard <folder>"`: plays the next scene to its end and puts a
  picture of every line, and of every shot without one, on a page with the times and the
  words. `beside <older folder>` shows an earlier storyboard next to it, to compare a scene
  before and after a stand-in got its model. A playkit game needs nothing for it; another
  game publishes `Director::report` as `cutscene` in its state. See
  `docs/design/stand-ins.md`.
- Lines, voices and sounds can have stand-ins too. `Cutscene::line` takes `draft=true` for
  words that are not final and `voice` for the name of a recording. `kagura_playkit.Sounds`
  plays a sound by name: a synthesized one until `assets/sounds/index.json` lists a WAV, Ogg
  or MP3 file for it. A line with `ticks` stays for as long as its recording takes, also
  where nothing can be heard, and turning the page or skipping stops the voice.
  `Director::stand_ins` and `Sounds::stand_ins` list what is left, and the storyboard marks
  it. `kagura_core/soundfile.seconds` tells the length of such a file. See
  `docs/design/stand-ins.md`.
- `kagura_core/cutscene.Director::report` also has `shot`, `by`, `waits`, and `still`, which
  is true when a line or shot has come to rest and can be pictured. `may_end` says before
  that that the shot may be over at any moment, as its end depends on the game.
- `kagura_engine/raster` draws the meshes of the three plain lit shaders of
  `kagura_engine/draw3d` (`shader3d_lit_untextured_wgsl`, `shader3d_lit_wgsl` and
  `shader3d_lit_colored_wgsl`), so the pictures of `kagura play` and `just render` show
  them. Other 3D commands are still counted in `skipped_commands`.
- `mizchi/kagura_playkit`: a base for making a game as one `step` and one `draw`, with
  input, Japanese text, sounds, effects, title and result screens, and screen tests.
  It was private to the examples. New in it: `stage` (3D shapes with light and shadows
  in a few calls), `icons` (170 pictures by name), `Frame::direction`, `Canvas::picture`,
  `Canvas::problems`, and `tone`.
- `kagura new --web --template 2d|3d`: a finished small game with rules, screens, tests
  and an `AGENTS.md` for coding agents. `--link <checkout>` builds it against the source
  of a checkout.
- `kagura_playkit`: `save` and `load` work on the desktop. Each key is a file in the
  player's data directory, or in `KAGURA_SAVE_DIR`. Other games can use the same files
  through `load_save` and `store_save` of `kagura_platform/services`.
- `kagura_playkit`: `update` changes a save in one go, for what several windows add to.
  On the desktop the windows take turns (`update_save` of `kagura_platform/services`).
- `Mesh3D::cylinder`: cylinders and cones.
- `kagura_playkit`: `Reel` shows the moves of a turn one after another, `Rehearsal`
  plays a game in a test with `kagura play` lines and gives the command that repeats
  it, `Canvas::arrow`, and `Frame::toward` for walking to the pointer. `Canvas::polygon`
  fills outlines with dents.
- `kagura_playkit`: `Frame::refused` names the disabled button that was pressed,
  `Canvas::area` takes a `hotkey`, and `lerp`. A bot that plays through `Rehearsal`
  fails after ten minutes of game time instead of running for ever.
- `kagura_playkit`: `Canvas::pixels` draws a picture of several colors from rows of
  letters, and `paints` holds the colors.
- `kagura_playkit`: `Sheet` and `Canvas::image` draw parts of a picture file, a PNG or
  a JPEG. Without a page `kagura play` draws them too, and it now prints what a game
  says while starting, such as a picture that is not there.
- The browser console says when the GPU device was lost. The game used to go on
  behind a picture that stood still.
- `kagura_playkit/stage`: `light` darkens a scene for a night, `line` can widen towards
  its `end`, `facing` turns a model along a direction, and `group` moves several
  solids as one.
- `geom/vector`: `polygon_area`, `polygon_contains`, `segment_intersection` and
  `triangulate`. `Vec2`, `Vec3` and `Quaternion` implement `Eq`.
- `physics2d` and `physics3d`: `wake` and `with_velocity` of a rigid body.
- `kagura play [project] "click start" "until state score >= 10" ...`: plays a game
  without a browser or a GPU and reports what changed on the screen, in its state and
  in its 3D scene. Time, randomness and saved data are the same in every run. `--save`
  writes the script as a test, `--file` runs it, and `--exact` also compares the final
  frame and state. The line `shot <file.png>` writes a picture, and `--initial-state`
  begins at a moment that the game knows by name. Games on `kagura_playkit` also get
  their sounds and layout problems reported and their `stage` drawn, and `--browser`
  plays the same lines in Chromium. The project has to use the engine of this release.
- `kagura_core/playtest`: the script language of `kagura play`, for a game that plays
  a script itself.
- `kagura_engine.take_initial_state`: the initial state that was asked for, for a game
  that chooses its own way to begin there.
- `kagura mcp`: the same as Model Context Protocol tools for AI agents. The game waits
  between calls, and `play_reload` rebuilds and returns to the same moment.
  `kagura new --web` registers it in `.mcp.json` and explains it in `AGENTS.md`.
- `kagura_engine/inspection.publish_state`: lets Studio and `kagura play` read a
  game's state with one call.
- `kagura_ui/skin`: panel and button frames as triangles. Corners can be square,
  round, cut, notched or scooped, lines stack and can be bevels, stitches or bare
  corners, and rivets, stripes and shadows go on top. `contrast` and `legible` keep
  text readable on any fill. `HudContext::draw_box` in `kagura_engine/hud` draws one.
- `kagura_playkit`: a `Theme` holds the colors, frames, window titles and hint bar of a
  game, which returns it from `Game::theme`. There are nine to choose from or change,
  nine games in `examples/games` each use another one, and `kagura new` starts with one.
- `just character <name> "--image <picture>"`: turns a picture into a rigged,
  playable character. It generates the model, turns it to the front, rigs it and
  registers it in a game, and continues after an interruption without paying for a
  finished job again.
- `just motion <name> "--url <video> --character <id> --as walk"`: takes the motion of
  a person from a YouTube or local video and gives it to such a character. vlmkit cuts
  the video into timed frames, and the pose is read on the local machine.
- `kagura new my-game --3d`: a game to start from, with a mannequin that walks, runs,
  jumps, punches and rolls, an opponent and a bystander. The mannequin and its 19
  motions are CC0, so a prototype needs no paid generation. The new project needs
  Kagura packages newer than 0.8.0, or `--link <checkout>`. The same game is `just dev character_starter`.
- `kagura_core/cutscene`: scenes that play inside a game, written as a list of steps.
  A `Director` shows lines, moves the camera away and back, limits what the player may
  do and can be skipped. `cue` is for what is only seen, `fact` for what stays true, and
  `uneven_skips` tests that skipping leaves the same game. The coach of the `--3d`
  starter plays one.
- `kagura_playkit.Cutscenes`: the same scenes in a playkit game, with bars, lines in
  Japanese in the look of the game's theme, and skipping by key or by pointer. In 3D they
  look through a `@stage.View`, in 2D through a `@kit.Camera`. `@testing.watch` plays a
  scene and skips it at every step. A skip also stops the sounds that the scene started;
  without playkit, `Director::new(skipped=…)` tells when to.
- `kagura_playkit`: `Canvas::cutscene`, `Canvas::present` and `Canvas::held_spot` give a
  game that draws with the engine itself the same speech box, Japanese letters and
  clicks. The coach of the `--3d` starter speaks Japanese with them.
- `kagura_game/avatar3d`: build a game before its models exist. `cast` in the character
  list says who plays each part; `Role::block` puts a block there, and `Role::dress` the
  model once there is one, in the same size. `head`, `facing`, `is_stand_in` and
  `missing` help to write scenes that outlast the change and to see what is still to
  do. `just character` takes `--role`. The `--3d` starter works this way.
- `kagura_game/avatar3d.AvatarError` prints its message, for example which part of the
  cast names a character that does not exist, and no longer only its own name.
- `kagura play`: `expect state <path> == []` holds for an empty list.
- `kagura_playkit.Camera` and `Canvas::through`: draw a map larger than the screen, or a
  part of it enlarged. Buttons and areas on it are pressed where they appear.
- Three games have a scene: the general in `tower_defense`, the flagship in `ship` and
  the light in `roguelike`. `kagura play <game> --initial-state general|harbor|light`
  begins shortly before it.
- `kagura_core/inputstate.InputGate`: lets only some input through. What was pressed
  meanwhile stays away from the game until it is let go.
- `Camera3D::blend` and `Camera3D::framing`.
- `kagura_game/avatar3d`: `MotionLibrary` gives one set of motions to every human
  model, `Avatar::play` shows any of them by name, and `Avatar::variant` makes another
  character from the same model with its own size and colour.
- `mizchi/anim3d/retarget3d`: fits a clip to a skeleton with other proportions.
- `kagura_game/avatar3d`: plays such a character. It picks standing, walking,
  running and jumping from the velocity, blends between them, and shows an action on
  the upper body. Dragons get built-in motions because the rigging service has none.
- Arena 3D: press C, or add `?character=human` to the URL, to play as a generated
  character. Hold Shift to walk.
- `kagura_engine/gltf.base_color_image` and `web_runtime_hooks.load_source_image`:
  read and decode the base color texture inside a GLB. Only the JS target decodes.
  Without a browser, as in `kagura play`, it decodes PNG and JPEG at once.
- `kagura_platform/fetch.fetch_bytes`: answers at once in `kagura play` and
  `just render`, so a game's models and pictures are there from the first frame. The
  `--3d` starter uses it, and publishes where its characters are and what they do.
- `kagura_engine/devtools`: every game started with `@engine.run` can be paused
  and stepped from the browser through `globalThis.kaguraDevtools`. Drawing
  continues while paused.
- `kagura_engine/devtools3d.view_camera`: pass the camera through it when drawing
  to let tools look around without changing the player's camera.
- Kagura Studio starts a game when its project is opened. Add `?play=0` to the URL
  to begin in the editing view.
- `Scene3DSnapshot::pick` and `outline`: the nodes under a point of the image, and
  a node's box as drawn. Games that publish the snapshot answer both through
  `globalThis.kaguraDevtoolsScene`.
- The native renderer draws 3D: commands with their own WGSL shader, depth,
  instances, textures, and passes over other images such as shadow maps and post
  effects. GPU captures include them.
- `set_render_target_format`, `set_render_target_msaa` and `set_shader_raster_state`
  of `web_runtime_hooks`: HDR images, smooth edges, and culling and depth per shader,
  in the browser and on native.
- The native renderer and the browser keep the last frame when a pass has
  `clear_enabled=false`, as with `screen_cleared_every_frame=false`.
- `register_static_geometry` of `web_runtime_hooks` also works on native: the
  renderer keeps registered meshes on the GPU instead of sending them every frame.
- `DrawnScene`: games that build their own draw commands can record what they drew
  and publish the same snapshot. The 3D examples that run in Kagura Studio use it,
  except `particle_demo`, which draws only particles.
- Kagura Studio builds the render node tree from the published snapshot when a
  game declares no hierarchy.
- `Mesh3D::flipped_triangles` lists the triangles whose front points away from their
  normals. Renderers do not draw them.
- `Skeleton::from_rest_pose` makes a skeleton from its bones alone. The inverse bind
  matrices follow from the bones' local transforms.
- `cursor_in_viewport` and `canvas_css_size` of `web_runtime_hooks`: the pointer in
  the game's own units, whatever size the page shows the canvas at.
- `kagura_game/scene_flow.SceneState` holds a game's scene as its own enum and changes
  it only along the declared edges. Staying in a scene needs no edge, and `restore`
  puts the game in a scene directly, for saves and previews.
- `ik_demo`, `pbr_demo` and `terrain_demo` also run in the browser.
- Kagura Studio: click a 3D object in the game view to select it. The selected node
  is outlined, and `runtime_pick` offers the same query to agents.
- Kagura Studio: Pause and Step for games without debug code, a free camera,
  world transforms of the selected render node, and the `runtime_control`,
  `runtime_camera` and `runtime_node` tools.

### Changed

- The browser renderer skins every mesh in the vertex shader. The compute pass it
  used for single meshes uploaded their vertices again whenever the order of the
  draws changed. With 256 enemies in `hacknslash_3d`, a frame takes 20.6-24.5 ms
  instead of 27.8-30.1 ms on an Apple M5.
- The native renderer packs vertices into storage it uses again: 200,000 vertices of
  unregistered meshes cost 1.9 ms of CPU time per frame instead of 4.9 ms.
- `just native-bench` reports CPU time without waiting for the display, and finds
  GLFW from Homebrew by itself, as does `just native-vrt`.
- Native 2D colors now match the browser and the CPU rasterizer. The surface uses a
  non-sRGB format when it can, so clear colors and translucent draws look different
  from `0.8.0`.
- The native renderer leaves out commands with inconsistent geometry or a shader
  that does not compile, and says so once. GPU captures count them as
  `skipped_commands`.
- Native draws go to the image their command names, as in the browser. Only the
  target of the last command is the frame.
- The native 2D renderer is written in MoonBit on top of `Milky2018/wgpu_mbt`, with
  wgpu-native v29 instead of v27. The first native build downloads the library.
  See Migration for what this asks of existing projects.
- `initialize_context` and `initialize_headless_context` return `false` and say why
  when there is no display or no usable GPU driver. They used to crash.
- Changing vsync takes effect in native windows. It was ignored before.
- Native executables that import `mizchi/native_runtime_hooks` get the wgpu-native,
  GLFW and audio link flags from it.

### Fixed

- A key, a mouse button or a touch that is let go before the next update still reaches
  the game, in the browser and in a native window. A press shorter than an update was
  often lost. The rule is `kagura_core/inputstate.PressLatch`. What is pressed while a
  game is loading does not reach it, as before. Buttons of a gamepad are read as they are
  at that moment.
- `kagura_engine/gltf` plays clips with `CUBICSPLINE` keys. It took their tangents for
  values, which threw the bones about. The keys are joined by straight lines.
- `physics2d` and `physics3d`: round bodies roll at the right speed. Warm starting
  pushed a body without turning it, so a ball on a slope gained 80% of the speed it
  should, a disc 44%, and a floor made of tiles slowed a ball further. Rolling scenes
  now move faster; games that made up for this with stronger gravity should undo it.
- `physics2d` and `physics3d`: sleeping bodies wake when the gravity of the world
  changes.
- `physics3d`: fast bodies slide on static boxes. From a speed of 30 for a ball with a
  radius of 0.5, they stopped in place on a floor, and at the seams of a floor made of
  tiles. A static box now takes away only the motion into it.
- `physics3d`: a `BoxShape` stands on its face. Two boxes touched at one point below the
  center, so with any friction a sliding box rose onto an edge, a tilted one came to rest
  tilted, one on a slope rolled down, and a stack that was not exactly straight fell. They
  now touch at up to four points. Boxes slide, stop, tip and pile up as they should, and
  friction stops one that spins on its face. A pile of 180 boxes takes up to a quarter
  longer per step in the browser. `generate_contact` still returns one contact, and
  `ContactCache3D` holds one entry for each point. `AABBShape` boxes and balls behave as
  before.
- `physics2d` and `physics3d`: bodies with `is_bullet` hit things. They stopped just in
  front of whatever was in their way, at full speed, and never touched or pushed it
  (static boxes in `physics3d` worked), and they flew through `OBBShape2D` and moving
  `BoxShape` bodies. They now bounce as far as their restitution says. `ccd_sweep_body`
  and `ccd_sweep_body3d`, which `step` used for this, are gone. Only circles and spheres
  are swept, as before.
- The CPU rasterizer (`kagura_engine/raster`) covers the same pixels as the GPU when
  an edge runs exactly through pixel centers: those on the top and left edges. It
  covered those on the bottom and right edges, so such shapes were drawn one pixel
  off in headless frames.
- `physics2d` and `physics3d`: a distance joint that names a missing body no longer
  gives the distance joints after it another joint's `rest_length`.
  `DistanceJointConstraint2D` and `DistanceJointConstraint3D` now hold the length, and
  `solve_distance_joint` and `solve_distance_joint3d` no longer take the joint.
- Colored instanced draws keep every instance. Beyond 256 they dropped the rest; the
  `push_instanced_*_with_color_optimization_and_view_projection` functions now split
  the crowd into several draws. `draw3d.instanced_max_instances()` returns the limit.
- `physics3d`: joints turn their anchors with the bodies. Anchors away from the center
  pointed the wrong way, even on bodies that were not rotated.
- `physics2d` and `physics3d`: revolute and ball joints hold light bodies on long arms.
  Such bodies drifted off their joint, and flew apart with `relax_iterations: 1` or in
  a chain. Scenes with these joints move slightly differently. `RevoluteJointConstraint2D`
  and `BallJointConstraint3D` now hold the anchors and one `effective_mass`, a matrix, in
  place of a number per axis.
- `terrain3d.grid_to_mesh3d`: floors and the top, bottom, left and right of walls face
  outward. They faced inward, so they were not drawn. Code that reversed the indices
  to work around this has to stop doing so.
- `Mesh3D::sphere`: triangles face outward. They faced inward, so spheres showed
  their unlit inside. Code that reversed the indices to work around this has to
  stop doing so.
- `physics3d`: `angular_velocity` turns bodies around the axes of the world, as the
  contact and joint solvers assume. `step` used the axes of the body, so a body that
  turned around more than one axis moved wrongly.
- `kagura_engine/gltf.skinned_scene_from_gltf`: rigged GLBs from auto-rigging services
  load without distortion. Nodes above the root joint become extra bones after the
  skin's joints, joints may be listed before their parents, vertices with more than
  four influences keep the heaviest four, and every primitive of the mesh is skinned.
  Bones are named after their nodes.
- `kagura_engine/gltf`: a node transform stored as `matrix` is applied. It used to
  be ignored, so the node and its children lost their position, rotation and scale.
- `physics2d` and `physics3d`: a joint with `hertz: 0` is rigid. It used to have no
  effect at all.
- `just run-native` opens a window for the games that also run in the browser. They
  used to exit with "Native runtime hooks are not installed".
  `--backend gpu` captures work for them too.
- Images given to `web_runtime_hooks` reach the native renderer. They were drawn white.
- Native rendering no longer drops triangles after the first 4,096 in a frame.
- Native sprites keep their texture colors, and `blend` is applied.
- `physics2d` and `physics3d`: `contact_hertz: 0` makes contacts rigid. They stop bodies
  but do not push overlap out. Bodies used to fall through each other or turn into NaN.
- Two or more texture patches between frames all reach the GPU.
- `mizchi/audio` is `0.1.4`. Sounds keep their pitch however long they play: at another
  rate than the mixer they went flat, and a minute in, sharp. After 6 minutes a sound
  at the rate of the mixer got stuck. Short loops keep their length, and effects apply
  to both channels of stereo sounds. `Voice.position` of its mixer is now a `Double`.
- Native frames no longer wait for the GPU to copy pixels back unless something
  reads them, and a new color no longer compiles a new pipeline.
- `physics2d` and `physics3d`: `step(0)` leaves the bodies and contacts as they are.
  It used to turn every body in contact into NaN on the following step. Forces applied
  before it are still dropped.
- `MixerAudioContext.current_position` returns seconds, as documented. It returned
  frames of the clip. Code that divided the result by the sample rate has to stop
  doing so.
- `MixerAudioContext.stop` rewinds, as documented. `play` went on from where the sound
  had been stopped. Use `pause` to keep the position.

## [0.8.0] - 2026-12-23

### Migration

- Upgrade the Kagura modules together to `0.8.0`. This release is built and tested
  with MoonBit `v1.0.0-rc3`.
- `mizchi/kagura_asset_loader` is no longer developed or published. Versions up
  to `0.7.2` stay on mooncakes. To load an image, call
  `@atlas.fetch_image`. There is no replacement for its priority
  queue, concurrency limit or LRU eviction.
- `fetch_bytes` now reports HTTP errors such as 404 as failures (`None`) in the
  browser. It used to return the error page as the file contents.
- The `BytesFetcher` trait, `FetchProgress`, `FetchHandle`, `JsFetcher` and
  `NativeFetcher` are gone. Use `fetch_bytes`; it has no progress or cancellation.

### Added

- `kagura_game/loadout` and `kagura_game/tutorial`: slot assignment and ordered
  lessons with saveable checkpoints.
- `kagura_game/action_timing` and `kagura_game/hitstop`: attack timing, input
  buffering and impact holds.
- `anim3d/spring`: fixed-step springs. `kagura_engine/fx3d`: batched glows,
  ribbons and sparks.
- `kagura_engine/fx2d`: shared timed effect recipes.
- `kagura_engine/particle3d.fill_billboard_vertices` reuses mesh buffers.
- `kagura profile` reports measured frame budgets.
- Add the VESPER example, a searchable package catalog and one gallery page
  listing every demo.

### Changed

- Align all 19 public modules, examples, editors and CLI templates at `0.8.0`.
- `FrameProfile` moved from `kagura_engine` to `renderer2d`. The engine package
  re-exports the type.
- Pack WebGPU draw geometry directly into typed arrays.
- Support MoonBit `v1.0.0-rc3`. Exported JavaScript and Wasm functions are declared
  with `#export_name`.

### Fixed

- Keep the release tick of a queued browser command when input is cleared, so the
  same menu key works again after a panel change.

### Removed

- Remove `mizchi/kagura_asset_loader`. Nothing in this repository used it.
- Remove `BytesFetcher` and its browser and native implementations, including the
  `native_runtime_hooks/fetch` package. Only the asset loader needed them.

## [0.7.1] - 2026-11-09

### Fixed

- Exclude the local `skills-lock.json` configuration from the root package.
- Migrate legacy dependency manifests in Moon's isolated publication checks
  while retaining archive validation and compiler failure propagation.
- Align all public modules, examples, editors and CLI templates at `0.7.1`.

## [0.7.0] - 2026-11-09

### Release highlights

- Align all 20 public modules, their internal dependencies and CLI scaffolding
  at `0.7.0`.
- Support MoonBit `v0.10.20` across the workspace, examples, standalone editors,
  Wasm guest and vendored GLFW, with warnings treated as errors.
- Update JavaScript bindings and convert MoonBit growable arrays explicitly at
  JavaScript boundaries. Rebuild the browser runtime and installable CLI.
- Integrate UI interaction availability, modal layers and pointer input cleanup
  with scene snapshots and focus handling.
- Prepare legacy registry dependency manifests automatically, check every
  source-owned module and repair the Wasm guest build and browser host.

### Migration

Upgrade the Kagura modules together to `0.7.0` and use MoonBit `v0.10.20`
(`moon 0.1.20261104`) or newer. Run `just moon-deps` after upgrading the
toolchain and updating the registry; `just check` and `just test` also prepare
downloaded dependencies automatically.

### Added

- Add `engine.start` / `start_game` and owned `RunSession` handles with typed
  startup failures, readiness, cancellation and idempotent shutdown.
- Share versioned Wasm wire definitions and host session adapters across the
  preview and test harness, with MoonBit / Rust / Zig byte conformance fixtures.

- Add `kagura capture` and `kagura profile` for any running Kagura game URL,
  including external projects. Resolve optional Playwright from the caller.
- Move frame statistics and Chrome performance analysis into MoonBit under
  `cmd/diagnostics`. Keep the previous scripts and `just` tasks as compatibility
  entry points; bundle the tools in the installable CLI.

### Changed

- `FrameHost` hooks and the services `request_frame` / `on_exit` functions now
  return cancellation / unsubscribe functions. Custom hosts must return disposers.
- Renderer vertex strides are limited to the supported 4 / 8 / 16 component
  layouts; unsupported layouts fail before drawing. Semantic guests export
  `kagura_guest_abi_version`; engine frame guests export `kagura_session_status`.
- Execute module checks from a shared plan and stage current `moon.mod` manifests
  for publication.
- Update crater example dependencies to `0.19.2` and differentiable_ecs to `0.2.2`.
  Remove all downloaded dependency source repair patches and their lock file;
  retain only legacy manifest format migration.

- Integrate the CLI into the root `mizchi/kagura` module as `cmd/kagura`, sharing
  its manifest and release version. This release installs with
  `moon install mizchi/kagura/cmd/kagura`; the existing 0.5.0 CLI remains available
  as `mizchi/kagura_cli/kagura@0.5.0`.

### Fixed

- Stop game callbacks, pending GPU submissions and acquired audio output when
  sessions stop or fail, and reject concurrent starts on a shared graphics host.

## [0.5.0] - 2026-09-15

### Release highlights

- Align all 21 public libraries, runtime adapters and the installable CLI at
  `0.5.0`, including their internal dependencies and Web scaffolding.
- Add `moon install mizchi/kagura_cli/kagura@0.5.0`, `kagura new --web`,
  `kagura dev`, `kagura build` and `kagura studio`.
- Separate pure calculations (`core`), rendering (`engine`), gameplay (`game`)
  and platform implementations. Browser runtime logic is generated from MoonBit.
- Reuse HUD updates, skinning resources and static terrain batches to reduce
  per-frame CPU work. Extend HacknSlash and its browser/playground integration.
- Add `just version X.Y.Z` with preview and consistency checks. Publish from
  isolated staging directories, verify archive contents and include native
  prebuild support files in each package.

### Migration

This release changes public import paths. See
[Module Boundaries](docs/architecture/module_boundaries.md) for the migration
table. Physics now lives in `mizchi/kagura_core`; scene/rendering APIs move to
`mizchi/kagura_engine`; browser support uses `mizchi/kagura_platform_web` and
`mizchi/web_runtime_hooks`. Upgrade the Kagura modules together to `0.5.0`.

### Added

- Kagura Studio's scene editor is a slot shell (`hierarchy`, `resources`, `viewport`, `timeline`, `inspector`, `tools`). The Luna 3D UI is the default view; 2D and runtime overlays `adopt()` a slot instead of occupying CSS classes.
- Kagura Studio Agent/Terminal hide the generic New pane / Close pane chrome. Each agent turn is prefixed with live revision, selection, scene, subjects and node IDs. sprite_anim's project manifest lists the same js+native targets as its `moon.pkg`.
- Kagura Studio's Ghostty pane speaks the gespenst.v1 binary PTY protocol (`hello` / `resize` as JSON, shell bytes as binary). Sending node-pty strings as text frames left a blank cursor.
- Kagura Studio hierarchy is a state-based scene graph (project scenes, logical subjects, observed view). Inspector and Debugger are named parts; Agent chat and a Ghostty terminal (gespenst) sit on the command pane. The in-editor agent talks to `pi-coding-agent` over a Vite sidecar and uses the same snapshot/dispatch/runtime tools as WebMCP.
- `@scene.run` publishes a UI snapshot from scene labels (same `dot_text_size` arithmetic as `append_dot_text`). Keyed groups become path prefixes; unlabeled world rects are omitted. `just render flappy_bird` / `survivor` / `card_game` / `action_rpg` / `hacknslash` now write `.snapshot.json`.
- `@scene.run` honors `capture_viewport` and an optional `snapshot_state` callback so a matrix cell's PNG size and `expectedState` match the request.
- `just ui-matrix --all` runs ui_demo plus flappy_bird, survivor, action_rpg, hacknslash, and card_game across the four default viewports. Scene games apply `capture_viewport` to HUD layout via `apply_viewport`. `--all --backend native` skips js-only examples. `just ui-matrix-gates` runs each example's `editor/theme.json` and i18n stress on standard cells (i18n gates ui_demo; scene games are advisory because label rects equal glyph boxes).
- Flappy Bird's native `load_editor_scene` no longer re-applies the baked layout. That path called `reset()` and wiped the `gameover` capture fixture, so native matrix cells came back as title.
- Scene UI snapshots publish keyed `rect` / `rect_outline` nodes with the drawn box as the hit rect. Unlabeled world rects stay omitted. card_game HUD chrome (HP bar, End Turn, card frames, enemy bodies) now has keys.
- `just ui-matrix hacknslash_3d --backend gpu` captures title and playing HUD through native wgpu. Playing 3D geometry is still black (PostFX targets are not on the capture device); HUD is composited onto `ctx.dst` in a second pass. JS CI does not run this. Game code lives in `examples/games/hacknslash_3d/app/` so the native GPU entry does not import the main package.
- hacknslash_3d publishes a named HUD snapshot (title, playing HP/floor/gold, game over, inventory) through `@hud.HudContext` measure, not the scene walker.
- `just ui-check --image` scores WCAG AA contrast from the frame PNG. vlmkit's image-only integrity skips `low-contrast-text` (no computed colors); the gate crops each text node, splits ink from backdrop, and uses 4.5:1 (3:1 at 24px+).
- `just ui-i18n-stress` is the canvas counterpart of `vlmkit stress i18n`: inflate snapshot strings, re-measure with `dot_text_size`, re-run integrity, and report glyphs the 3x5 HUD atlas cannot draw.
- `just ui-theme-check` diffs a frame palette against a declared token table (`editor/theme.json`). Colors farther than `maxDistance` from every token are hard-coded literals. `just ui-assets` runs `vlmkit check asset` over `editor/assets.json`.
- `just vlm-ui-review --matrix` walks every state x viewport in `editor/verification.json`. `just vlm-ui-daemon-start` keeps the example bundle warm and accepts `POST /review` (dry-run by default, `--execute` to call the VLM).
- Native capture can drive the real wgpu pipeline (`backend=gpu`). CPU remains the portable 2D path; GPU is what 3D uses, because the CPU rasterizer skips those commands. `just capture pbr_demo output/capture "--backend gpu"` writes PNG + context through `@engine.run`.
- Added high-level `@engine.run_game` and `@scene.run_game` helpers with `EngineGame` and `SceneGame` traits so simple examples can launch from state objects directly.
- Added `@ui.UISnapshot` and `@ui.publish_ui_snapshot`, publishing the laid-out UI tree (rects, clip rects, measured text extents, hit rects, focus order) to `globalThis.__kaguraUISnapshot`. A canvas UI has no DOM, so this is what lets external tooling name a UI node instead of seeing one opaque canvas.
- Added `@renderer2d.dot_text_size`, the dot-text measurement `append_dot_text` lays out with, so an overflow verdict measures with the same arithmetic that draws.
- Added `just ui-check`, a deterministic UI defect gate over a published snapshot (text overflow, clipping, off-screen HUD, safe-area intrusion, text collision, hit-box drift, collapsed and escaping nodes), plus `just ui-elements` to convert a snapshot into a vlmkit `--elements-json` payload and `just ui-asset-check` to vet a sprite before it enters a UI slot.
- Added `docs/tools/vlmkit-game-ui-verification.md` (what canvas game UI can and cannot verify with vlmkit) and `docs/tools/ui-verification-runbook.md` (how to run the gates).
- Added `mizchi/kagura_engine/capture`, the native frame-capture plumbing: config parsing, RGBA8-to-PNG encoding, silhouette binarisation, and (in its native sub-package) reading the staged config and writing the frame, context and summary. Native capture is the portable path — the web canvas capture is transparent headless and the Linux Dawn readback never completes. `just capture <example>` stages the config and runs the example on the native backend.

### Changed

- Kagura Studio now uses `mizchi/luna@0.25.0` (`mizchi/js` / `mizchi/js_browser` 0.12.2). `luna_components` stays at the latest published 0.23.2.
- Renamed progression APIs to make intent explicit around XP accrual, level thresholds, weighted selection, loot rarity sampling, and loot stat scaling.
- Renamed `gameplay2d` pickup APIs to separate effect resolution from applying the resulting actor state changes.
- Renamed `interactable2d` APIs to use consistent parsing, blocking, interaction-frame, and anchor-selection terminology.
- Renamed `scene_manager` transition getters to describe transition progress and overlay alpha explicitly.
- Updated `examples/hacknslash_3d` and simple example entrypoints to follow the renamed APIs and high-level launch helpers.
- Extracted the shared 3D authoring code into `mizchi/kagura_modeling3d`. The five authoring examples had byte-identical copies of eleven files, so a one-line fix meant editing five of them; each example now carries only its model data, its review profile and three-line entry points.
- **Behaviour change:** the round-trip importer now compares primitive colours at the hex precision the document stores, not with `approx_eq(1e-5)`. `chair`, `model` and `shelf` previously emitted a no-op `set_color` patch for float noise below 1/255, which the document cannot represent. `dragon` and `frog` already behaved this way.
- Replaced deprecated `to_repr` with `Repr` across every `Show` impl, restoring `moon check --deny-warn` (the gate `just check-release` and CI use) on the current MoonBit toolchain.
- Bumped `@playwright/test` to satisfy `@mizchi/vlmkit`'s `>=1.61` peer requirement, and added `@mizchi/vlmkit` plus a `.mcp.json` entry for it.
- `examples/smoke/native_vrt` now writes its baselines as PNG rather than BMP, so they are directly consumable by the image tooling instead of needing a conversion first.

### Removed

- Removed the 18 VRT baselines that were pure black. A black baseline fails a legitimate render, and keeping them implied visual coverage that did not exist. Portable frame capture is tracked in #9, re-gating VRT in #8.

### Fixed

- `just check-release` allows `mizchi/kagura_game` to depend on `mizchi/kagura_ui`. Scene UI snapshots import the engine UI module; the import boundary already allowed it, the release dep policy did not.
- `aabb_from_mesh` panicked on a mesh with no vertices: it guarded `count > 0` and then read `data[0]`. It now returns the degenerate box at the origin, so a placeholder or not-yet-loaded mesh passes through broadphase.
- UI snapshot and authoring JSON generation escaped only five characters by hand, so a control character produced a document the consumer could not parse. Both now use the stdlib encoder.
- `model-authoring-vlm-daemon-utils.test.mjs` asserted a literal absolute path, so `just modeling3d-test` only passed on the machine it was recorded on.
- `native-windows` CI failed compiling MoonBit's own C runtime: clang 16+ made an implicit function declaration an error and the runtime calls `putchar` without including `<stdio.h>`. The Windows compiler wrapper now demotes that to a warning for the toolchain's files only, so our own C stays strict. The wrapper also stopped duplicating its argument filter — `setup-windows-native.sh` generated a second inline copy that MOON_CC used while the unit-tested one served only the link step.
- A capture that could not read its config or encode its frame panicked without saying which; it now names the missing key or the unwritable path.

### Internal

- Ignore `.DS_Store` in git.
