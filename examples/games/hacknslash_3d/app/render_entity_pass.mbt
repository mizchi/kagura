///|
struct EntityInstanceScratch {
  item_instances : Array[@scene3d.InstanceData]
  loot_beam_instances : Array[@scene3d.InstanceData]
  enemy_projectile_instances : Array[@scene3d.InstanceData]
  enemy_projectile_outline_instances : Array[@scene3d.InstanceData]
  arrow_instances : Array[@scene3d.InstanceData]
  fireball_instances : Array[@scene3d.InstanceData]
  homing_missile_instances : Array[@scene3d.InstanceData]
  telegraph_instances : Array[@scene3d.InstanceData]
}

///|
fn default_entity_instance_scratch() -> EntityInstanceScratch {
  {
    item_instances: [],
    loot_beam_instances: [],
    enemy_projectile_instances: [],
    enemy_projectile_outline_instances: [],
    arrow_instances: [],
    fireball_instances: [],
    homing_missile_instances: [],
    telegraph_instances: [],
  }
}

///|
fn is_tile_visible(region : VisibleRegion, col : Int32, row : Int32) -> Bool {
  col >= region.min_col &&
  col <= region.max_col &&
  row >= region.min_row &&
  row <= region.max_row
}

///|
fn height_at_tile(
  dungeon : @game.DungeonData,
  col : Int32,
  row : Int32,
) -> Double {
  if col < 0 ||
    col >= dungeon.grid.width ||
    row < 0 ||
    row >= dungeon.grid.height {
    return 0.0
  }
  @game.get_tile_height(
    dungeon,
    (col.to_double() + 0.5) * tile_size,
    (row.to_double() + 0.5) * tile_size,
  )
}

///|
fn GameState::rebuild_entity_instance_scratch(
  self : GameState,
  region : VisibleRegion,
) -> Unit {
  self.entity_instance_scratch.item_instances.clear()
  self.entity_instance_scratch.loot_beam_instances.clear()
  self.entity_instance_scratch.telegraph_instances.clear()
  self.entity_instance_scratch.enemy_projectile_instances.clear()
  self.entity_instance_scratch.enemy_projectile_outline_instances.clear()
  self.entity_instance_scratch.arrow_instances.clear()
  self.entity_instance_scratch.fireball_instances.clear()
  self.entity_instance_scratch.homing_missile_instances.clear()
  let item_bob_offset = 0.1 *
    @math.sin(self.world.frame_count.to_double() * 0.1)
  let grid_w = self.world.dungeon.grid.width
  let grid_h = self.world.dungeon.grid.height
  for item in self.world.items {
    let col = (item.x / tile_size).to_int()
    let row = (item.y / tile_size).to_int()
    if item.alive &&
      col >= 0 &&
      col < grid_w &&
      row >= 0 &&
      row < grid_h &&
      is_tile_visible(region, col, row) {
      let ix = item.x / tile_size
      let iz = item.y / tile_size
      let base_y = @game.get_tile_height(self.world.dungeon, item.x, item.y)
      let bob = base_y + 0.45 + item_bob_offset
      let color = match item.kind {
        @game.Health => color_item_health
        @game.Equipment(data) => hex_to_vec4(data.rarity.color())
        _ => color_item_score
      }
      self.entity_instance_scratch.item_instances.push(
        @scene3d.InstanceData::new(
          transform=@transform3d.Transform3D::from_position(
            @math3d.Vec3::new(ix, bob, iz),
          ).with_scale(@math3d.Vec3::new(1.4, 1.4, 1.4)),
          color~,
        ),
      )
      // Loot beam ("茶柱") for equipment drops - height and brightness by rarity
      match item.kind {
        @game.Equipment(data) => {
          let beam_color = match data.rarity {
            @game.Common => @math3d.Vec4::new(0.85, 0.9, 0.8, 1.0)
            @game.Uncommon => @math3d.Vec4::new(0.6, 1.0, 0.5, 1.0)
            @game.Rare => @math3d.Vec4::new(0.4, 0.75, 1.0, 1.0)
            @game.Epic => @math3d.Vec4::new(0.9, 0.5, 1.0, 1.0)
          }
          let beam_scale_y = match data.rarity {
            @game.Common => 0.5
            @game.Uncommon => 0.7
            @game.Rare => 1.0
            @game.Epic => 1.3
          }
          self.entity_instance_scratch.loot_beam_instances.push(
            @scene3d.InstanceData::new(
              transform=@transform3d.Transform3D::from_position(
                @math3d.Vec3::new(ix, base_y, iz),
              ).with_scale(@math3d.Vec3::new(2.2, beam_scale_y, 2.2)),
              color=beam_color,
            ),
          )
        }
        _ => ()
      }
    }
  }
  // Telegraph markers: 3D floor shapes that fill gradually with cast progress
  // Fade out in last 5 frames before execution so the actual spell effect is visible
  let telegraph_fadeout_frames = 5.0
  for marker in self.world.telegraph_markers {
    let progress = marker.progress()
    let eased = progress * progress
    let r = 0.7 + progress * 0.3
    let g = 0.25 * (1.0 - progress)
    let base_a = 0.06 + eased * 0.14
    // Fade out near expiry so spell VFX takes over
    let fadeout = if marker.frames_remaining.to_double() <
      telegraph_fadeout_frames {
      marker.frames_remaining.to_double() / telegraph_fadeout_frames
    } else {
      1.0
    }
    let a = base_a * fadeout
    if a < 0.005 {
      continue
    }
    match marker.shape {
      @game.Circle => {
        let mx = marker.x / tile_size
        let mz = marker.y / tile_size
        let my = height_at_tile(
            self.world.dungeon,
            (marker.x / tile_size).to_int(),
            (marker.y / tile_size).to_int(),
          ) +
          0.02
        let full_scale = marker.radius / tile_size
        // Faint outer ring
        self.entity_instance_scratch.telegraph_instances.push(
          @scene3d.InstanceData::new(
            transform=@transform3d.Transform3D::from_position(
              @math3d.Vec3::new(mx, my, mz),
            ).with_scale(@math3d.Vec3::new(full_scale, 1.0, full_scale)),
            color=@math3d.Vec4::new(0.8, 0.2, 0.05, 0.08 * fadeout),
          ),
        )
        // Growing fill
        let fill_scale = full_scale * eased
        if fill_scale > 0.01 {
          self.entity_instance_scratch.telegraph_instances.push(
            @scene3d.InstanceData::new(
              transform=@transform3d.Transform3D::from_position(
                @math3d.Vec3::new(mx, my + 0.01, mz),
              ).with_scale(@math3d.Vec3::new(fill_scale, 1.0, fill_scale)),
              color=@math3d.Vec4::new(r, g, 0.02, a),
            ),
          )
        }
      }
      @game.Line => {
        // Line telegraph: series of small discs along the beam path
        let x0 = marker.x / tile_size
        let z0 = marker.y / tile_size
        let x1 = marker.end_x / tile_size
        let z1 = marker.end_y / tile_size
        let dx = x1 - x0
        let dz = z1 - z0
        let len = (dx * dx + dz * dz).sqrt()
        let steps = (len * 3.0).to_int().max(3).min(20)
        let disc_scale = marker.radius / tile_size * 0.5
        // Show discs up to the current progress along the line
        let filled_steps = (steps.to_double() * eased).to_int().max(1)
        for s = 0; s < steps; s = s + 1 {
          let t = s.to_double() / steps.to_double()
          let px = x0 + dx * t
          let pz = z0 + dz * t
          let py = height_at_tile(
              self.world.dungeon,
              (marker.x + (marker.end_x - marker.x) * t).to_int(),
              (marker.y + (marker.end_y - marker.y) * t).to_int(),
            ) +
            0.02
          let is_filled = s < filled_steps
          let disc_a = (if is_filled { a } else { 0.04 }) * fadeout
          let disc_r = if is_filled { r } else { 0.5 }
          let disc_g = if is_filled { g } else { 0.15 }
          self.entity_instance_scratch.telegraph_instances.push(
            @scene3d.InstanceData::new(
              transform=@transform3d.Transform3D::from_position(
                @math3d.Vec3::new(px, py, pz),
              ).with_scale(@math3d.Vec3::new(disc_scale, 1.0, disc_scale)),
              color=@math3d.Vec4::new(disc_r, disc_g, 0.02, disc_a),
            ),
          )
        }
      }
    }
  }
  for proj in self.world.projectiles {
    let col = (proj.x / tile_size).to_int()
    let row = (proj.y / tile_size).to_int()
    if proj.alive &&
      col >= 0 &&
      col < grid_w &&
      row >= 0 &&
      row < grid_h &&
      is_tile_visible(region, col, row) {
      let prx = proj.x / tile_size
      let prz = proj.y / tile_size
      let base_y = @game.get_tile_height(self.world.dungeon, proj.x, proj.y)
      if proj.kind == @game.Arrow {
        let angle = @math.atan2(proj.vy, proj.vx)
        let rot = @math3d.Quaternion::from_axis_angle(
          @math3d.Vec3::unit_y(),
          -angle,
        )
        self.entity_instance_scratch.arrow_instances.push(
          @scene3d.InstanceData::new(
            transform=@transform3d.Transform3D::from_position_rotation(
              @math3d.Vec3::new(
                prx,
                base_y + (if proj.is_player { 0.3 } else { 0.72 }),
                prz,
              ),
              rot,
            ).with_scale(
              if proj.is_player {
                @math3d.Vec3::new(1.0, 1.0, 1.0)
              } else {
                @math3d.Vec3::new(1.35, 0.28, 0.28)
              },
            ),
            color=if proj.is_player {
              color_arrow
            } else {
              @math3d.Vec4::new(1.0, 0.65, 0.30, 1.0)
            },
          ),
        )
      } else if proj.is_player {
        match proj.kind {
          @game.Arrow => ()
          @game.Fireball(_) =>
            self.entity_instance_scratch.fireball_instances.push(
              @scene3d.InstanceData::new(
                transform=@transform3d.Transform3D::from_position(
                  @math3d.Vec3::new(prx, base_y + 0.34, prz),
                ).with_scale(@math3d.Vec3::new(1.05, 1.05, 1.05)),
                color=color_fireball,
              ),
            )
          @game.HomingMissile => {
            let arc_progress = @cmp.minimum(
              1.0,
              proj.age.to_double() / @game.homing_missile_arc_frames.to_double(),
            )
            let arc_height = @math.sin(arc_progress * @math.PI) * 0.82
            self.entity_instance_scratch.homing_missile_instances.push(
              @scene3d.InstanceData::new(
                transform=@transform3d.Transform3D::from_position_rotation(
                  @math3d.Vec3::new(prx, base_y + 0.24 + arc_height, prz),
                  @math3d.Quaternion::from_axis_angle(
                    @math3d.Vec3::unit_y(),
                    -@math.atan2(proj.vy, proj.vx),
                  ),
                ).with_scale(@math3d.Vec3::new(0.95, 0.95, 1.35)),
                color=@math3d.Vec4::new(0.2, 0.7, 1.0, 1.0), // cyan homing missile
              ),
            )
          }
          @game.EnemyBolt => ()
        }
      } else {
        // White outline (larger sphere behind)
        self.entity_instance_scratch.enemy_projectile_outline_instances.push(
          @scene3d.InstanceData::new(
            transform=@transform3d.Transform3D::from_position(
              @math3d.Vec3::new(prx, base_y + 0.3, prz),
            ).with_scale(@math3d.Vec3::new(1.6, 1.6, 1.6)),
            color=color_projectile_outline,
          ),
        )
        // Red core (normal size)
        self.entity_instance_scratch.enemy_projectile_instances.push(
          @scene3d.InstanceData::new(
            transform=@transform3d.Transform3D::from_position(
              @math3d.Vec3::new(prx, base_y + 0.3, prz),
            ).with_scale(@math3d.Vec3::new(1.3, 1.3, 1.3)),
            color=color_projectile,
          ),
        )
      }
    }
  }
}

///|
fn push_entity_instances_if_any(
  mesh : @mesh3d.Mesh3D,
  instances : Array[@scene3d.InstanceData],
  view_projection : @math3d.Mat4,
  lighting : @light3d.LightingEnvironment,
  dst : @gfx.ImageHandle,
  shader3d_colored : @gfx.ShaderHandle,
  shader3d_instanced : @gfx.ShaderHandle,
  shader3d_monochrome : @gfx.ShaderHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  @scene3d.push_instanced_instance_data_gpu_commands_with_color_optimization_and_view_projection(
    mesh,
    instances,
    view_projection,
    lighting,
    dst,
    shader3d_colored,
    shader3d_instanced,
    shader3d_monochrome,
    dst.width,
    dst.height,
    cmds,
  )
}

///|
fn push_item_instance_cmds(
  state : GameState,
  view_projection : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  let instances = state.entity_instance_scratch.item_instances
  if instances.length() == 0 {
    return
  }
  if instances.length() <= 2 {
    let dst_region = @gfx.new_dst_region(
      0,
      0,
      dst.width,
      dst.height,
      state.meshes.item.indices.length(),
    )
    for inst in instances {
      cmds.push(
        @draw3d.new_lit_colored_mesh_draw_command(
          dst,
          state.shader3d_colored,
          dst_region,
          0,
          0,
          0,
          @gfx.BlendMode::from_int(1),
          state.meshes.item,
          inst.transform.to_mat4(),
          view_projection,
          state.lighting,
          inst.color,
          [],
        ),
      )
    }
    return
  }
  push_entity_instances_if_any(
    state.meshes.item,
    instances,
    view_projection,
    state.lighting,
    dst,
    state.shader3d_colored,
    state.shader3d_instanced,
    state.shader3d_instanced_monochrome,
    dst.width,
    dst.height,
    cmds,
  )
}

///|
fn push_arrow_instance_cmds(
  state : GameState,
  view_projection : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  push_entity_instances_if_any(
    state.meshes.arrow,
    state.entity_instance_scratch.arrow_instances,
    view_projection,
    state.lighting,
    dst,
    state.shader3d_colored,
    state.shader3d_instanced,
    state.shader3d_instanced_monochrome,
    dst.width,
    dst.height,
    cmds,
  )
}

///|
fn push_fireball_instance_cmds(
  state : GameState,
  view_projection : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  let instances = state.entity_instance_scratch.fireball_instances
  if instances.length() == 0 {
    return
  }
  if instances.length() <= 2 {
    let dst_region = @gfx.new_dst_region(
      0,
      0,
      dst.width,
      dst.height,
      state.meshes.projectile.indices.length(),
    )
    for inst in instances {
      cmds.push(
        @draw3d.new_lit_colored_mesh_draw_command(
          dst,
          state.shader3d_colored,
          dst_region,
          0,
          0,
          0,
          @gfx.BlendMode::from_int(1),
          state.meshes.projectile,
          inst.transform.to_mat4(),
          view_projection,
          state.lighting,
          inst.color,
          [],
        ),
      )
    }
    return
  }
  cmds.push(
    @scene3d.render_instanced_gpu_with_view_projection(
      state.meshes.projectile,
      instances,
      view_projection,
      state.lighting,
      dst,
      state.shader3d_instanced,
      dst.width,
      dst.height,
    ),
  )
}

///|
fn push_enemy_projectile_instance_cmds(
  state : GameState,
  view_projection : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  push_entity_instances_if_any(
    state.meshes.projectile,
    state.entity_instance_scratch.enemy_projectile_instances,
    view_projection,
    state.lighting,
    dst,
    state.shader3d_colored,
    state.shader3d_instanced,
    state.shader3d_instanced_monochrome,
    dst.width,
    dst.height,
    cmds,
  )
}

///|
fn push_homing_missile_instance_cmds(
  state : GameState,
  view_projection : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  let instances = state.entity_instance_scratch.homing_missile_instances
  if instances.length() == 0 {
    return
  }
  if instances.length() <= 2 {
    let dst_region = @gfx.new_dst_region(
      0,
      0,
      dst.width,
      dst.height,
      state.meshes.projectile.indices.length(),
    )
    for inst in instances {
      cmds.push(
        @draw3d.new_lit_colored_mesh_draw_command(
          dst,
          state.shader3d_colored,
          dst_region,
          0,
          0,
          0,
          @gfx.BlendMode::from_int(1),
          state.meshes.projectile,
          inst.transform.to_mat4(),
          view_projection,
          state.lighting,
          inst.color,
          [],
        ),
      )
    }
    return
  }
  cmds.push(
    @scene3d.render_instanced_gpu_with_view_projection(
      state.meshes.projectile,
      instances,
      view_projection,
      state.lighting,
      dst,
      state.shader3d_instanced,
      dst.width,
      dst.height,
    ),
  )
}

///|

///|
fn push_loot_beam_instance_cmds(
  state : GameState,
  view_projection : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  let instances = state.entity_instance_scratch.loot_beam_instances
  if instances.length() == 0 {
    return
  }
  let dst_region = @gfx.new_dst_region(
    0,
    0,
    dst.width,
    dst.height,
    state.meshes.loot_beam.indices.length(),
  )
  for inst in instances {
    cmds.push(
      @draw3d.new_lit_colored_mesh_draw_command(
        dst,
        state.shader3d_colored,
        dst_region,
        0,
        0,
        0,
        @gfx.BlendMode::from_int(1), // additive blend
        state.meshes.loot_beam,
        inst.transform.to_mat4(),
        view_projection,
        state.lighting,
        inst.color,
        [],
      ),
    )
  }
}

///|
fn push_entity_instanced_cmds(
  state : GameState,
  region : VisibleRegion,
  camera : @camera3d.Camera3D,
  dst : @gfx.ImageHandle,
  screen_w : Int32,
  screen_h : Int32,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  state.rebuild_entity_instance_scratch(region)
  let view_projection = camera.view_projection_matrix()
  // Telegraph ground discs (rendered first, below everything)
  let telegraph_instances = state.entity_instance_scratch.telegraph_instances
  if telegraph_instances.length() > 0 {
    let dst_region = @gfx.new_dst_region(
      0,
      0,
      dst.width,
      dst.height,
      state.meshes.telegraph_disc.indices.length(),
    )
    for inst in telegraph_instances {
      cmds.push(
        @draw3d.new_lit_colored_mesh_draw_command(
          dst,
          state.shader3d_colored,
          dst_region,
          0,
          0,
          0,
          @gfx.BlendMode::from_int(1), // alpha blend
          state.meshes.telegraph_disc,
          inst.transform.to_mat4(),
          view_projection,
          state.lighting,
          inst.color,
          [],
        ),
      )
    }
  }
  push_loot_beam_instance_cmds(
    state,
    view_projection,
    dst,
    dst.width,
    dst.height,
    cmds,
  )
  push_item_instance_cmds(
    state,
    view_projection,
    dst,
    dst.width,
    dst.height,
    cmds,
  )
  push_arrow_instance_cmds(
    state,
    view_projection,
    dst,
    dst.width,
    dst.height,
    cmds,
  )
  push_fireball_instance_cmds(
    state,
    view_projection,
    dst,
    dst.width,
    dst.height,
    cmds,
  )
  push_homing_missile_instance_cmds(
    state,
    view_projection,
    dst,
    dst.width,
    dst.height,
    cmds,
  )
  // Enemy projectile outlines first (white, behind red core)
  push_entity_instances_if_any(
    state.meshes.projectile,
    state.entity_instance_scratch.enemy_projectile_outline_instances,
    view_projection,
    state.lighting,
    dst,
    state.shader3d_colored,
    state.shader3d_instanced,
    state.shader3d_instanced_monochrome,
    dst.width,
    dst.height,
    cmds,
  )
  push_enemy_projectile_instance_cmds(
    state,
    view_projection,
    dst,
    dst.width,
    dst.height,
    cmds,
  )
}
