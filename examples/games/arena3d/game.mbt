// ============================================================
// Arena 3D
// ============================================================

// Game modes

///|
let mode_title : Int32 = 0

///|
let mode_playing : Int32 = 1

///|
let mode_gameover : Int32 = 2

// Arena dimensions

///|
let arena_half : Double = 9.0

///|
let wall_height : Double = 3.0

///|
let wall_thickness : Double = 0.5

// Gameplay

///|
let enemy_speed : Double = 0.03

///|
let item_collect_dist : Double = 0.8

///|
let enemy_hit_dist : Double = 1.0

///|
let item_count : Int32 = 5

///|
let enemy_count : Int32 = 3

// Rendering

///|
let screen_w : Int32 = 640

///|
let screen_h : Int32 = 480

// ============================================================
// Entity types
// ============================================================

///|
struct PlayerState {
  mut position : @math3d.Vec3
}

///|
struct ItemState {
  mut position : @math3d.Vec3
  mut active : Bool
}

///|
struct EnemyState {
  mut active : Bool
  mut position : @math3d.Vec3
  waypoints : Array[@math3d.Vec3]
  mut waypoint_idx : Int32
}

///|
struct Meshes {
  player : @mesh3d.Mesh3D
  item : @mesh3d.Mesh3D
  enemy : @mesh3d.Mesh3D
  ground : @mesh3d.Mesh3D
  wall : @mesh3d.Mesh3D
}

// ============================================================
// Audio: Tone generation
// ============================================================

///|
fn generate_tone_clip(
  freq : Double,
  duration : Double,
  sample_rate : Int32,
) -> @audio.AudioClip {
  let fmt = @audio.default_audio_format()
  let num_frames = (duration * sample_rate.to_double()).to_int()
  let bytes_arr : Array[Byte] = []
  for i in 0..<num_frames {
    let t = i.to_double() / sample_rate.to_double()
    let envelope = 1.0 - t / duration
    let value = @math.sin(2.0 * @math.PI * freq * t) * envelope
    let i16_val = (value * 32767.0).to_int()
    let lo = (i16_val & 0xFF).to_byte()
    let hi = ((i16_val >> 8) & 0xFF).to_byte()
    // left channel
    bytes_arr.push(lo)
    bytes_arr.push(hi)
    // right channel (same)
    bytes_arr.push(lo)
    bytes_arr.push(hi)
  }
  @audio.new_audio_clip(fmt, Bytes::from_array(bytes_arr), false)
}

// ============================================================
// GameState
// ============================================================

///|
struct GameState {
  scene_root : @scene3d.SceneRoot
  mut authored : @scene_data.Session?
  mut mode : Int32
  mut score : Int32
  mut frame_count : Int32
  mut inspection_paused : Bool
  mut inspection_revision : Int32
  player : PlayerState
  items : Array[ItemState]
  enemies : Array[EnemyState]
  mut first_person : Bool
  mut on_ground : Bool
  motor : @character3d.MotorConfig
  mut player_body_index : Int32
  mut player_spawn : @math3d.Vec3
  mut looking : Bool
  characters : Array[@avatar3d.AvatarSpec]
  mut character : Int32
  mut avatar : @avatar3d.Avatar?
  mut avatar_id : String
  mut prev_cursor_x : Double
  mut prev_cursor_y : Double
  mut physics : @physics3d.PhysicsWorld
  props : Array[PhysicsProp]
  stage_nodes : Array[@scene3d.View]
  emitters : Array[@math3d.Vec3]
  rain_slots : Array[Int32]
  mut rain_ticks : Int32
  mut rain_count : Int32
  shots : Array[Shot]
  mut shot_frames : Int32
  mut camera : @camera3d.OrbitCamera
  lighting : @light3d.LightingEnvironment
  mut input : @inpututil.InputHelper
  meshes : Meshes
  shader3d : @gfx.ShaderHandle
  shader3d_textured : @gfx.ShaderHandle
  audio_ctx : @audio.MixerAudioContext
  sfx_collect : @audio.PlayerId
  sfx_hit : @audio.PlayerId
  sfx_impact : @audio.PlayerId
}

///|
fn GameState::new() -> GameState {
  let items : Array[ItemState] = []
  for i in 0..<item_count {
    items.push(make_item(i))
  }
  let enemies : Array[EnemyState] = []
  let wp0 : Array[@math3d.Vec3] = [
    @math3d.Vec3::new(-6.0, 0.5, -6.0),
    @math3d.Vec3::new(6.0, 0.5, -6.0),
    @math3d.Vec3::new(6.0, 0.5, 6.0),
    @math3d.Vec3::new(-6.0, 0.5, 6.0),
  ]
  let wp1 : Array[@math3d.Vec3] = [
    @math3d.Vec3::new(0.0, 0.5, -7.0),
    @math3d.Vec3::new(7.0, 0.5, 0.0),
    @math3d.Vec3::new(0.0, 0.5, 7.0),
    @math3d.Vec3::new(-7.0, 0.5, 0.0),
  ]
  let wp2 : Array[@math3d.Vec3] = [
    @math3d.Vec3::new(-4.0, 0.5, 0.0),
    @math3d.Vec3::new(4.0, 0.5, 0.0),
  ]
  enemies.push({
    active: true,
    position: wp0[0],
    waypoints: wp0,
    waypoint_idx: 0,
  })
  enemies.push({
    active: true,
    position: wp1[0],
    waypoints: wp1,
    waypoint_idx: 0,
  })
  enemies.push({
    active: true,
    position: wp2[0],
    waypoints: wp2,
    waypoint_idx: 0,
  })
  let camera = @camera3d.OrbitCamera::new(
    @math3d.Vec3::new(0.0, 0.0, 0.0),
    12.0,
    0.0,
    0.28,
    @math.PI / 4.0,
    screen_w.to_double() / screen_h.to_double(),
    0.1,
    100.0,
  )
  let lighting = @light3d.LightingEnvironment::new(
    @light3d.DirectionalLight::new(
      @math3d.Vec3::new(-0.3, -1.0, -0.5),
      @math3d.Vec3::one(),
      0.8,
    ),
    @light3d.AmbientLight::new(@math3d.Vec3::one(), 0.3),
  )
  let audio_ctx = @audio.MixerAudioContext::new(44100)
  let clip_collect = generate_tone_clip(880.0, 0.15, 44100)
  let clip_hit = generate_tone_clip(220.0, 0.2, 44100)
  let clip_impact = generate_tone_clip(440.0, 0.12, 44100)
  let sfx_collect = audio_ctx.create_player(clip_collect) catch { _ => panic() }
  let sfx_hit = audio_ctx.create_player(clip_hit) catch { _ => panic() }
  let sfx_impact = audio_ctx.create_player(clip_impact) catch { _ => panic() }
  let state = {
    first_person: false,
    on_ground: true,
    motor: @character3d.MotorConfig::default(),
    player_body_index: -1,
    player_spawn: @math3d.Vec3::new(0.0, 0.5, 0.0),
    looking: false,
    characters: [],
    character: -1,
    avatar: None,
    avatar_id: "",
    prev_cursor_x: 0.0,
    prev_cursor_y: 0.0,
    physics: new_physics_world(),
    props: [],
    stage_nodes: [],
    emitters: [],
    rain_slots: [],
    rain_ticks: 0,
    rain_count: 0,
    shots: [],
    shot_frames: 0,
    scene_root: @scene3d.SceneRoot::new(),
    authored: None,
    mode: mode_playing,
    score: 0,
    frame_count: 0,
    inspection_paused: false,
    inspection_revision: 0,
    player: { position: @math3d.Vec3::new(0.0, 0.5, 0.0), },
    items,
    enemies,
    camera,
    lighting,
    input: @inpututil.new_input_helper(),
    meshes: {
      player: @mesh3d.Mesh3D::sphere(0.5, 6, 4),
      item: @mesh3d.Mesh3D::sphere(0.3, 4, 3),
      enemy: @mesh3d.Mesh3D::cube(0.8),
      ground: @mesh3d.Mesh3D::plane(20.0, 20.0),
      wall: @mesh3d.Mesh3D::cube(1.0),
    },
    shader3d: @gfx.new_shader_handle(
      100,
      @draw3d.shader3d_lit_untextured_wgsl(),
    ),
    shader3d_textured: @gfx.new_shader_handle(101, @draw3d.shader3d_lit_wgsl()),
    audio_ctx,
    sfx_collect,
    sfx_hit,
    sfx_impact,
  }
  state.reset_physics()
  state
}

///|
fn make_item(index : Int32) -> ItemState {
  let positions : Array[@math3d.Vec3] = [
    @math3d.Vec3::new(5.0, 0.3, 5.0),
    @math3d.Vec3::new(-5.0, 0.3, 3.0),
    @math3d.Vec3::new(3.0, 0.3, -6.0),
    @math3d.Vec3::new(-7.0, 0.3, -4.0),
    @math3d.Vec3::new(0.0, 0.3, 7.0),
  ]
  let pos = positions[index % positions.length()]
  { position: pos, active: true, }
}

///|
fn respawn_item(item : ItemState, frame : Int32) -> Unit {
  let angle = (frame % 360).to_double() * @math.PI / 180.0
  let r = 3.0 + (frame % 5).to_double()
  item.position = @math3d.Vec3::new(
    r * @math.cos(angle),
    0.3,
    r * @math.sin(angle),
  )
  item.position = @math3d.Vec3::new(
    clamp_arena(item.position.x),
    0.3,
    clamp_arena(item.position.z),
  )
  item.active = true
}

///|
fn clamp_arena(v : Double) -> Double {
  let limit = arena_half - 1.0
  if v < -limit {
    -limit
  } else if v > limit {
    limit
  } else {
    v
  }
}

///|
fn distance_xz(a : @math3d.Vec3, b : @math3d.Vec3) -> Double {
  let dx = a.x - b.x
  let dz = a.z - b.z
  (dx * dx + dz * dz).sqrt()
}

// ============================================================
// Update
// ============================================================

///|
fn GameState::update(self : GameState, input : @core.InputSnapshot) -> Unit {
  if self.inspection_paused {
    return
  }
  self.inspection_revision += 1
  self.frame_count = self.frame_count + 1
  @inpututil.update_input_helper(self.input, input)
  self.update_controls(input)
  match self.mode {
    m if m == mode_title => self.update_title()
    m if m == mode_playing => self.update_playing()
    m if m == mode_gameover => self.update_gameover()
    _ => ()
  }
}

///|
fn GameState::update_title(self : GameState) -> Unit {
  if @inpututil.is_confirm_just_pressed(self.input) {
    self.reset()
    self.mode = mode_playing
  }
}

///|
fn GameState::update_gameover(self : GameState) -> Unit {
  if @inpututil.is_confirm_just_pressed(self.input) {
    self.reset()
    self.mode = mode_title
  }
}

///|
fn GameState::reset(self : GameState) -> Unit {
  self.score = 0
  self.frame_count = 0
  self.on_ground = true
  if self.authored is Some(_) {
    self.activate_scene()
    return
  }
  self.player.position = @math3d.Vec3::new(0.0, 0.5, 0.0)
  self.reset_physics()
  for i in 0..<self.items.length() {
    let item = self.items[i]
    let fresh = make_item(i)
    item.position = fresh.position
    item.active = true
  }
  for i in 0..<self.enemies.length() {
    let e = self.enemies[i]
    e.active = true
    e.waypoint_idx = 0
    e.position = e.waypoints[0]
  }
}

///|
fn GameState::update_playing(self : GameState) -> Unit {
  self.update_physics()
  self.update_shots()
  self.update_avatar()
  if self.authored is Some(session) {
    if session.portal_at(self.player.position.x, self.player.position.z)
      is Some(target) {
      self.transition_scene(target) catch {
        _ => ()
      }
      return
    }
  }
  if self.shot_frames > 0 {
    self.shot_frames -= 1
  }
  for i in 0..<self.items.length() {
    let item = self.items[i]
    if item.active &&
      distance_xz(self.player.position, item.position) < item_collect_dist {
      item.active = false
      self.play_sound_at(self.sfx_collect, item.position)
      self.score = self.score + 10
      if self.authored is None {
        respawn_item(item, self.frame_count + i * 97)
      }
    }
  }
  for i in 0..<self.enemies.length() {
    let e = self.enemies[i]
    if !e.active {
      continue
    }
    let target = e.waypoints[e.waypoint_idx]
    let ex_dx = target.x - e.position.x
    let ex_dz = target.z - e.position.z
    let dist = (ex_dx * ex_dx + ex_dz * ex_dz).sqrt()
    if dist < 0.2 {
      e.waypoint_idx = (e.waypoint_idx + 1) % e.waypoints.length()
    } else {
      let inv = enemy_speed / dist
      e.position = @math3d.Vec3::new(
        e.position.x + ex_dx * inv,
        e.position.y,
        e.position.z + ex_dz * inv,
      )
    }
    if self.player.position.y < e.position.y + 0.8 &&
      distance_xz(self.player.position, e.position) < enemy_hit_dist {
      self.play_sound_at(self.sfx_hit, e.position)
      self.mode = mode_gameover
    }
  }
  self.camera = self.camera.with_target(self.player.position)
}

// ============================================================
// Draw commands (CPU-side 3D→2D projection)
// ============================================================

// Colors (RGBA, 0-1 range)

///|
let color_player : @math3d.Vec4 = @math3d.Vec4::new(0.2, 0.8, 0.3, 1.0)

///|
let color_item : @math3d.Vec4 = @math3d.Vec4::new(1.0, 0.9, 0.2, 1.0)

///|
let color_enemy : @math3d.Vec4 = @math3d.Vec4::new(0.9, 0.2, 0.2, 1.0)

///|
let color_ground : @math3d.Vec4 = @math3d.Vec4::new(0.4, 0.5, 0.4, 1.0)

///|
let color_wall : @math3d.Vec4 = @math3d.Vec4::new(0.3, 0.3, 0.35, 1.0)

///|
fn GameState::build_scene_graph(self : GameState) -> @scene3d.SceneGraph {
  self.scene_root.render(self.scene_view()) catch {
    error => abort(error.to_string())
  }
  self.scene_root.graph()
}

///|
fn GameState::draw(
  self : GameState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  self.camera = @camera3d.OrbitCamera::new(
    self.camera.target,
    self.camera.distance,
    self.camera.yaw,
    self.camera.pitch,
    self.camera.fov_y_rad,
    ctx.screen_w.to_double() / ctx.screen_h.to_double(),
    self.camera.near,
    self.camera.far,
  )
  let scene = self.scene()
  self.scene_root.render(scene.root) catch {
    error => abort(error.to_string())
  }
  let graph = self.scene_root.graph()
  // Built only when tooling reads it (`just render` writes it as
  // <example>.scene3d.json); `kagura scene3d check` reads that file.
  let scene_root = self.scene_root
  let camera = @devtools3d.view_camera(scene.camera)
  @scene3d.publish_scene3d_snapshot_lazy(fn() { scene_root.snapshot(camera~) })
  let commands = @renderer3d.render_scene3d_graph_to_dst(
    graph,
    camera,
    lighting=scene.lighting,
    ctx.dst,
    self.shader3d,
    ctx.screen_w,
    ctx.screen_h,
    shader3d_textured=Some(self.shader3d_textured),
  )
  self.append_hud(commands, ctx)
  commands
}
