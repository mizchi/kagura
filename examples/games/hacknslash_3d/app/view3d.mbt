// 3D rendering: dungeon graph, entity graph, draw

// Colors (RGBA, 0-1 range) — natural field palette

///|
let color_floor : @math3d.Vec4 = @math3d.Vec4::new(0.085, 0.115, 0.135, 1.0) // dark stone

///|
let color_corridor : @math3d.Vec4 = @math3d.Vec4::new(0.07, 0.095, 0.11, 1.0) // darker passage

///|
let color_wall : @math3d.Vec4 = @math3d.Vec4::new(0.14, 0.18, 0.21, 1.0) // warm rock

///|
let color_door : @math3d.Vec4 = @math3d.Vec4::new(0.35, 0.29, 0.21, 1.0) // aged wood

///|
let color_pillar : @math3d.Vec4 = @math3d.Vec4::new(0.19, 0.23, 0.24, 1.0) // carved stone

///|
let color_exterior : @math3d.Vec4 = @math3d.Vec4::new(0.08, 0.07, 0.06, 1.0) // near-black ground

///|
let color_debris : @math3d.Vec4 = @math3d.Vec4::new(0.25, 0.22, 0.18, 1.0) // rubble

///|
let color_player : @math3d.Vec4 = @math3d.Vec4::new(0.0, 1.0, 0.8, 1.0)

///|
let color_player_dash : @math3d.Vec4 = @math3d.Vec4::new(0.4, 0.87, 1.0, 1.0)

///|
let color_player_hurt : @math3d.Vec4 = @math3d.Vec4::new(1.0, 1.0, 1.0, 1.0)

///|
let color_enemy_basic : @math3d.Vec4 = @math3d.Vec4::new(0.52, 0.24, 0.24, 1.0)

///|
let color_enemy_fast : @math3d.Vec4 = @math3d.Vec4::new(0.63, 0.43, 0.26, 1.0)

///|
let color_enemy_tank : @math3d.Vec4 = @math3d.Vec4::new(0.43, 0.35, 0.47, 1.0)

///|
let color_enemy_ranged : @math3d.Vec4 = @math3d.Vec4::new(0.35, 0.51, 0.56, 1.0)

///|
let color_enemy_boss : @math3d.Vec4 = @math3d.Vec4::new(0.70, 0.22, 0.26, 1.0)

///|
let color_item_health : @math3d.Vec4 = @math3d.Vec4::new(0.0, 1.0, 0.4, 1.0)

///|
let color_item_score : @math3d.Vec4 = @math3d.Vec4::new(0.0, 1.0, 1.0, 1.0)

///|
let color_projectile : @math3d.Vec4 = @math3d.Vec4::new(1.0, 0.15, 0.15, 1.0) // bright red core

///|
let color_projectile_outline : @math3d.Vec4 = @math3d.Vec4::new(
  1.0, 0.9, 0.9, 1.0,
) // white-ish outline

///|
// Player attacks: blue/cyan to contrast with red enemy attacks
let color_fireball : @math3d.Vec4 = @math3d.Vec4::new(0.3, 0.6, 1.0, 1.0) // blue fireball

///|
fn hex_to_vec4(hex : Int32) -> @math3d.Vec4 {
  let r = ((hex >> 16) & 0xFF).to_double() / 255.0
  let g = ((hex >> 8) & 0xFF).to_double() / 255.0
  let b = (hex & 0xFF).to_double() / 255.0
  @math3d.Vec4::new(r, g, b, 1.0)
}

///|
let color_arrow : @math3d.Vec4 = @math3d.Vec4::new(0.5, 1.0, 0.7, 1.0) // bright green-cyan arrow

///|
struct ShadowFrameState {
  config : @shadow3d.ShadowConfig
  light_vp : @math3d.Mat4
}

///|
fn compute_shadow_frame_state(
  enabled : Bool,
  base_config : @shadow3d.ShadowConfig,
  player_x : Double,
  player_y : Double,
  lighting : @light3d.LightingEnvironment,
) -> ShadowFrameState? {
  if !enabled {
    return None
  }
  let px3d = player_x / tile_size
  let pz3d = player_y / tile_size
  let config = @shadow3d.ShadowConfig::new(
    base_config.map_size,
    base_config.half_extent,
    base_config.near,
    base_config.far,
    base_config.distance,
    @math3d.Vec3::new(px3d, 0.0, pz3d),
    base_config.bias,
  )
  let light_vp = @shadow3d.light_space_matrix(
    lighting.directional.direction,
    config.center,
    config.distance,
    config.half_extent,
    config.near,
    config.far,
  )
  Some({ config, light_vp, })
}

// Pre-compute tinted lighting for a color (used for dungeon groups)

///|
fn tint_lighting(
  lighting : @light3d.LightingEnvironment,
  col : @math3d.Vec4,
) -> @light3d.LightingEnvironment {
  @light3d.LightingEnvironment::new(
    @light3d.DirectionalLight::new(
      lighting.directional.direction,
      @math3d.Vec3::new(
        lighting.directional.color.x * col.x,
        lighting.directional.color.y * col.y,
        lighting.directional.color.z * col.z,
      ),
      lighting.directional.intensity,
    ),
    @light3d.AmbientLight::new(
      @math3d.Vec3::new(
        lighting.ambient.color.x * col.x,
        lighting.ambient.color.y * col.y,
        lighting.ambient.color.z * col.z,
      ),
      lighting.ambient.intensity,
    ),
  )
}

///|
fn GameState::draw(
  self : GameState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  if hunter_web_enabled() {
    let (css_w, css_h) = canvas_css_size()
    let (width, height) = hunter_render_size(css_w, css_h)
    if self.pipeline.scene_target.width != width ||
      self.pipeline.scene_target.height != height {
      self.pipeline = @render_pipeline3d.RenderPipeline3D::new(
        300,
        width,
        height,
        self.pipeline.config,
      )
    }
  }
  let result = if hunter_web_enabled() {
    self.draw_playing(ctx)
  } else {
    match self.world.mode.current() {
      @game.Title => self.render_title_cmds(ctx.dst, ctx.shader)
      @game.CharacterSelect =>
        self.render_character_select_cmds(ctx.dst, ctx.shader)
      @game.GameOver => self.render_gameover_cmds(ctx.dst, ctx.shader)
      @game.Playing => self.draw_playing(ctx)
    }
  }
  // Profiler HUD (after all other rendering)
  if self.show_profiler {
    // Count stats from commands
    let mut vtx_count = 0
    for cmd in result {
      vtx_count = vtx_count + cmd.indices.length()
    }
    self.profile = {
      fps: self.profile.fps,
      frame_time_ms: self.profile.frame_time_ms,
      update_ms: self.profile.update_ms,
      draw_ms: self.profile.draw_ms,
      gpu_frame_ms: self.profile.gpu_frame_ms,
      draw_calls: result.length(),
      vertex_count: vtx_count,
      asset_inflight: 0,
    }
    @engine.build_profiler_hud(
      result,
      ctx.dst,
      ctx.shader,
      self.profile,
      ctx.screen_w.to_double(),
      ctx.screen_h.to_double(),
    )
  }
  self.flush_text_atlas()
  publish_ui_snapshot_frame(self)
  result
}

///|
/// The camera this frame is drawn with. World-anchored labels use it too, so
/// they stay on their targets while devtools observe from elsewhere.
fn GameState::drawn_camera(self : GameState) -> @camera3d.Camera3D {
  @devtools3d.view_camera(self.camera.to_camera3d())
}

///|
fn GameState::draw_playing(
  self : GameState,
  ctx : @engine.EngineContext,
) -> Array[@gfx.DrawTrianglesCommand] {
  let camera = self.drawn_camera()
  let view_projection = camera.view_projection_matrix()
  let shadow_state = compute_shadow_frame_state(
    self.shadows_enabled,
    self.shadow_config,
    self.world.player.x,
    self.world.player.y,
    self.lighting,
  )
  let lighting = self.lighting
  let cmds : Array[@gfx.DrawTrianglesCommand] = []
  // GPU capture allocated `ctx.dst` on the live wgpu device. The PostFX
  // ping-pong targets are bare handles (ids 300+) that were never registered,
  // so drawing there and reading back yields a black frame. Capture skips
  // PostFX and records the scene plus HUD onto dst.
  let gpu_capture = @engine.is_native_gpu_capture()
  let rt = if gpu_capture { ctx.dst } else { self.pipeline.scene_target }
  let identity = @math3d.Mat4::identity()
  let visible_dungeon_cache = self.get_visible_dungeon_mesh_cache_for_player()
  self.prepare_ground_light()
  self.push_sky_commands(camera, rt, cmds)
  // === Pass 1-2: Dungeon shadow/depth + shaded geometry ===
  self.push_dungeon_chunk_commands(
    visible_dungeon_cache.groups,
    visible_dungeon_cache.all_mesh,
    view_projection,
    shadow_state,
    rt,
    cmds,
  )
  self.append_generated_prop_draw_commands(
    camera,
    rt,
    ctx.screen_w,
    ctx.screen_h,
    cmds,
  )
  // Compute visible region for occlusion culling
  let vis_region = if self.world.hunting_grounds &&
    self.world.authored_scene is None {
    {
      min_col: 0,
      max_col: self.world.dungeon.grid.width - 1,
      min_row: 0,
      max_row: self.world.dungeon.grid.height - 1,
    }
  } else {
    compute_visible_region(
      self.world.dungeon.rooms,
      self.world.player.x,
      self.world.player.y,
      self.world.dungeon.grid.width,
      self.world.dungeon.grid.height,
    )
  }
  self.push_scenery_commands(view_projection, rt, cmds)
  self.push_neighbor_region_commands(view_projection, rt, cmds)
  self.push_world_waypoint(view_projection, rt, cmds)
  self.push_treasure_commands(view_projection, rt, cmds)
  self.push_hunter_lanterns(view_projection, rt, cmds)
  // === Pass 3: Entities (items/projectiles) → instanced draw commands ===
  push_entity_instanced_cmds(
    self,
    vis_region,
    camera,
    rt,
    ctx.screen_w,
    ctx.screen_h,
    cmds,
  )
  // === Pass 4-5: Enemies + player character ===
  self.push_character_commands(
    vis_region,
    camera,
    rt,
    ctx.screen_w,
    ctx.screen_h,
    cmds,
  )
  @scene3d.publish_scene3d_snapshot_lazy(() => {
    self.drawn_scene(camera).snapshot()
  })
  self.push_hunter_slash(view_projection, rt, cmds)
  self.push_hunter_guard(view_projection, rt, cmds)
  self.push_combat_visuals(view_projection, rt, cmds)
  // === Pass 6: Particles ===
  self.push_embers(camera, rt, cmds)
  self.particle_manager.append_draw_commands(
    cmds,
    rt,
    camera,
    ctx.screen_w,
    ctx.screen_h,
    self.world.frame_count,
  )
  if !gpu_capture {
    // === PostFX pipeline: camera depth → SSAO → bloom → tonemap → FXAA ===
    let depth_casters : Array[@shadow3d.ShadowCaster] = []
    if self.pipeline.config.ssao_config.enabled {
      for mesh in visible_dungeon_cache.depth_meshes {
        if mesh.indices.is_empty() {
          continue
        }
        @web_hooks.register_static_geometry(mesh.vertex_data, mesh.indices)
        depth_casters.push(@shadow3d.ShadowCaster::new(mesh, identity))
      }
    }
    let postfx_cmds = self.pipeline.compose_postfx(
      ctx.dst,
      depth_casters,
      view_projection,
      ctx.screen_w,
      ctx.screen_h,
      hit_flash=self.world.screen_flash,
      cache_resources=!hunter_web_enabled(),
    )
    for cmd in postfx_cmds {
      cmds.push(cmd)
    }
  }
  // 2D HUD overlay
  let hud_cmds = if hunter_web_enabled() {
    []
  } else {
    self.render_hud_cmds(ctx.dst, ctx.shader)
  }
  for cmd in hud_cmds {
    cmds.push(cmd)
  }
  if self.paused &&
    self.world.ui_mode == @game.UIMode::None &&
    !hunter_web_enabled() {
    self.draw_pause_menu(ctx, cmds)
  }
  if self.world.ui_mode != @game.UIMode::None && !hunter_web_enabled() {
    let ui_cmds = self.render_rpg_ui_cmds(ctx.dst, ctx.shader)
    for cmd in ui_cmds {
      cmds.push(cmd)
    }
  }
  cmds
}
