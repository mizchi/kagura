///|
#derive(ToJson)
struct HunterRegionView {
  id : Int32
  name : String
  subtitle : String
  x : Int32
  z : Int32
  tier : Int32
  unlocked : Bool
  visited : Bool
  ready : Bool
  progress : Int32
}

///|
pub extend HunterRegionView with ToJson::{to_json}

///|
#derive(ToJson)
struct HunterAtlasView {
  generation : Int32
  expedition : ExpeditionMapView?
  anchors : Array[ExpeditionAnchorView]
  at_region_waypoint : Bool
  current : Int32
  name : String
  subtitle : String
  near_waypoint : Bool
  regions : Array[HunterRegionView]
  travel_target : Int32?
  waypoint_x : Double
  waypoint_z : Double
  global_x : Double
  global_z : Double
  initial_map_ms : Double
  prepare_max_ms : Double
  chunk_max_ms : Double
  batch_max_ms : Double
  batches_built : Int32
  chunks_built : Int32
}

///|
pub extend HunterAtlasView with ToJson::{to_json}

///|
fn GameState::hunter_atlas_view(self : GameState) -> HunterAtlasView? {
  guard self.world.atlas is Some(atlas) else { return None }
  if self.motion_preview || self.world.authored_scene is Some(_) {
    return None
  }
  let current = @game.world_regions[atlas.current]
  let (wx, wz) = @game.world_waypoint_position(atlas.current)
  Some({
    generation: atlas.generator_version,
    expedition: if self.world.ui_mode == @game.Waypoints {
      self.expedition_map
    } else {
      None
    },
    anchors: if self.world.ui_mode == @game.Waypoints {
      self.expedition_anchors()
    } else {
      []
    },
    at_region_waypoint: self.world.near_waypoint(),
    waypoint_x: wx / tile_size,
    waypoint_z: wz / tile_size,
    current: atlas.current,
    name: current.name,
    subtitle: current.subtitle,
    near_waypoint: self.world.near_expedition_anchor(),
    travel_target: atlas.travel_target,
    global_x: self.world.player.x / tile_size +
    current.x.to_double() * (@game.map_cols - 2).to_double(),
    global_z: self.world.player.y / tile_size +
    current.z.to_double() * (@game.map_rows - 2).to_double(),
    chunks_built: self.region_chunks_built,
    initial_map_ms: self.initial_map_ms,
    prepare_max_ms: self.region_prepare_max_ms,
    chunk_max_ms: self.region_chunk_max_ms,
    batch_max_ms: self.region_batch_max_ms,
    batches_built: self.region_meshes.fold(init=0, (n, entry) => {
      n + entry.map(c => c.visible_builds).or(0)
    }),
    regions: @game.world_regions.map(region => {
      let progress = match self.region_meshes[region.id] {
        Some(cache) => cache.chunks.length() * 100 / cache.total.max(1)
        None => 0
      }
      {
        id: region.id,
        name: region.name,
        subtitle: region.subtitle,
        x: region.x,
        z: region.z,
        tier: region.tier,
        unlocked: atlas.unlocked[region.id],
        visited: atlas.visited[region.id],
        ready: progress == 100,
        progress,
      }
    }),
  })
}

///|
fn GameState::update_waypoints_ui(self : GameState) -> Unit {
  let count = if self.expedition_map is Some(_) { 8 } else { 4 }
  if is_up_just_pressed(self.input) {
    self.world.ui_cursor = (self.world.ui_cursor + count - 1) % count
  }
  if is_down_just_pressed(self.input) {
    self.world.ui_cursor = (self.world.ui_cursor + 1) % count
  }
  if @inputstate.is_key_just_pressed(self.input.key_state, 13) {
    let current = self.world.atlas.map(a => a.current).or(-1)
    if self.world.ui_cursor >= 4 || self.world.ui_cursor == current {
      if self.world.travel_to_expedition_site(
          if self.world.ui_cursor >= 4 {
            self.world.ui_cursor - 4
          } else {
            -1
          },
        ) {
        self.finish_expedition_travel()
      }
    } else {
      ignore(self.world.request_waypoint(self.world.ui_cursor))
    }
  }
}

///|
fn GameState::render_waypoints_ui(
  self : GameState,
  dst : @gfx.ImageHandle,
  shader : @gfx.ShaderHandle,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  let ctx = self.make_hud_ctx(dst, shader)
  ctx.draw_rect(
    cmds,
    0.0,
    0.0,
    screen_w.to_double(),
    screen_h.to_double(),
    @hud.hex_color(0x101E1B, alpha=0.95),
  )
  ctx.draw_text(cmds, "WAYPOINTS / G : CLOSE", 18.0, 35.0, 35.0, 0xDDC58A)
  guard self.world.atlas is Some(atlas) else { return }
  for region in @game.world_regions {
    let y = 95.0 + region.id.to_double() * 64.0
    let selected = self.world.ui_cursor == region.id
    ctx.draw_rect(
      cmds,
      35.0,
      y,
      if self.expedition_map is Some(_) {
        280.0
      } else {
        570.0
      },
      52.0,
      @hud.hex_color(if selected { 0x33483B } else { 0x192B25 }),
    )
    ctx.draw_text(
      cmds,
      region.name +
      (if atlas.unlocked[region.id] { " / ACTIVE" } else { " / LOCKED" }),
      14.0,
      48.0,
      y + 14.0,
      0xD6CDB2,
    )
  }
  if self.expedition_map is Some(_) {
    for anchor in self.expedition_anchors() {
      let y = 95.0 + anchor.id.to_double() * 64.0
      ctx.draw_rect(
        cmds,
        330.0,
        y,
        280.0,
        52.0,
        @hud.hex_color(
          if self.world.ui_cursor == anchor.id + 4 {
            0x33483B
          } else {
            0x192B25
          },
        ),
      )
      ctx.draw_text(cmds, anchor.name, 12.0, 342.0, y + 8.0, 0xD6CDB2)
      ctx.draw_text(
        cmds,
        if anchor.unlocked {
          "RETURN POINT / ACTIVE"
        } else {
          "OPEN CACHE TO UNLOCK"
        },
        9.0,
        342.0,
        y + 29.0,
        0xAFC1A8,
      )
    }
  }
  ctx.draw_text(
    cmds,
    if self.world.near_expedition_anchor() {
      "W/S: SELECT   ENTER: TRAVEL"
    } else {
      "APPROACH A WAYPOINT TO TRAVEL"
    },
    12.0,
    35.0,
    394.0,
    0xAFC1A8,
  )
}

///|
let world_waypoint_ring : @mesh3d.Mesh3D = {
  let g = @procedural3d.RigidGeometry::new()
  fn p(index : Int32, r : Double) -> @math3d.Vec3 {
    let angle = index.to_double() * @math.PI / 96.0
    @math3d.Vec3::new(@math.cos(angle) * r, 0.027, @math.sin(angle) * r)
  }
  for i in 0..<192 {
    for r in [1.33, 1.72, 1.81] {
      if i % 48 < 3 && r == 1.72 {
        continue
      }
      g.quad(p(i, r), p(i + 1, r), p(i + 1, r + 0.017), p(i, r + 0.017), 0)
    }
    if i % 4 == 0 {
      let long = i % 16 == 0
      let edge = if long { 1.12 } else { 1.47 }
      g.quad(p(i - 1, 1.54), p(i, edge), p(i + 1, 1.54), p(i, 1.68), 0)
      if long {
        g.triangle(p(i - 1, 1.84), p(i + 1, 1.84), p(i, 1.98), 0)
      }
    }
  }
  g.loft(
    0.0,
    0.0,
    [(1.95, 0.0, 0.0), (2.25, 0.145, 0.145), (2.55, 0.0, 0.0)],
    4,
    0,
  )
  g.build_mesh()
}

///|
fn GameState::push_world_waypoint(
  self : GameState,
  vp : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  if self.world.journey.on_road() {
    let (x, y) = self.world.journey.beacon()
    self.push_return_anchor(x, y, hex_to_vec4(0xF6AF4B), vp, dst, cmds)
    return
  }
  guard self.world.atlas is Some(atlas) else { return }
  if self.motion_preview || self.world.authored_scene is Some(_) {
    return
  }
  let (x, y) = @game.world_waypoint_position(atlas.current)
  self.push_return_anchor(
    x,
    y,
    if atlas.unlocked[atlas.current] {
      hex_to_vec4(0xF6AF4B)
    } else {
      hex_to_vec4(0xB38056)
    },
    vp,
    dst,
    cmds,
  )
  if atlas.generator_version >= 2 {
    for chest in self.world.chests {
      if chest.opened {
        self.push_return_anchor(
          chest.x,
          chest.y + tile_size,
          hex_to_vec4(0x58C8DA),
          vp,
          dst,
          cmds,
        )
      }
    }
  }
}

///|
fn GameState::push_return_anchor(
  self : GameState,
  x : Double,
  y : Double,
  color : @math3d.Vec4,
  vp : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  if (x - self.world.player.x).abs() > tile_size * 28.0 ||
    (y - self.world.player.y).abs() > tile_size * 28.0 {
    return
  }
  let model = @transform3d.Transform3D::from_position(
    @math3d.Vec3::new(
      x / tile_size,
      @game.get_tile_height(self.world.dungeon, x, y),
      y / tile_size,
    ),
  ).to_mat4()
  @web_hooks.register_static_geometry(
    world_waypoint_ring.vertex_data,
    world_waypoint_ring.indices,
  )
  cmds.push(
    @draw3d.new_lit_colored_mesh_draw_command(
      dst,
      self.shader3d_colored,
      @gfx.new_dst_region(
        0,
        0,
        dst.width,
        dst.height,
        world_waypoint_ring.indices.length(),
      ),
      0,
      0,
      0,
      @gfx.BlendMode::from_int(0),
      world_waypoint_ring,
      model,
      vp,
      self.lighting,
      color,
      [],
    ),
  )
}
