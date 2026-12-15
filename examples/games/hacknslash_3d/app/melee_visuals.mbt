// Live enemy state drives warnings, so interruption and death remove them immediately.

///|
fn GameState::push_melee_warnings(
  self : GameState,
  vp : @math3d.Mat4,
  dst : @gfx.ImageHandle,
  cmds : Array[@gfx.DrawTrianglesCommand],
) -> Unit {
  for enemy in self.world.enemies {
    if !enemy.alive || enemy.attack_frame > enemy.attack_windup + 4 {
      continue
    }
    guard enemy.attack_motion.melee_profile() is Some(profile) else { continue }
    let dx = enemy.attack_target_x - enemy.x
    let dy = enemy.attack_target_y - enemy.y
    let angle = @math.atan2(dy, dx)
    let c = @math.cos(angle)
    let s = @math.sin(angle)
    let reach = profile.reach / tile_size
    let width = profile.width * 2.0 / tile_size
    let (origin_x, origin_y) = if enemy.attack_motion == @game.Pounce {
      guard enemy.pounce is Some(leap) else { continue }
      (leap.landing_x, leap.landing_y)
    } else {
      (enemy.x, enemy.y)
    }
    let x = origin_x / tile_size
    let z = origin_y / tile_size
    let height = 0.05
    let progress = (enemy.attack_frame.to_double() /
    enemy.attack_windup.to_double()).min(1.0)
    let center_x = x + c * reach * 0.5
    let center_z = z + s * reach * 0.5
    let yaw = @math.PI / 2.0 - angle
    // The front moves from heel to tip. Only it heats to amber, leaving
    // the silhouette and the floor legible throughout the windup.
    let edge = @math3d.Vec4::new(1.40, 0.22, 0.068, 0.70)
    let front = @math3d.Vec4::new(1.9, 0.29 + progress * 0.67, 0.15, 0.94)
    self.push_surface_combat_mesh(
      combat_core,
      combat_transform(center_x, height, center_z, width, 0.015, reach, yaw~),
      @math3d.Vec4::new(0.85, 0.06, 0.015, 0.11 + progress * 0.14),
      vp,
      dst,
      cmds,
    )
    for side in [-1.0, 1.0] {
      self.push_surface_combat_mesh(
        combat_core,
        combat_transform(
          center_x - s * width * 0.5 * side,
          height + 0.016,
          center_z + c * width * 0.5 * side,
          0.03,
          0.018,
          reach,
          yaw~,
        ),
        edge,
        vp,
        dst,
        cmds,
      )
    }
    for t in [0.0, 1.0, progress] {
      let advancing = t == progress
      self.push_surface_combat_mesh(
        combat_core,
        combat_transform(
          x + c * reach * t,
          height + 0.017,
          z + s * reach * t,
          width,
          0.02,
          if advancing {
            0.064
          } else {
            0.03
          },
          yaw~,
        ),
        if advancing {
          front
        } else {
          edge
        },
        vp,
        dst,
        cmds,
      )
    }
    // The shrinking ring and forward-moving bar communicate the same remaining time.
    self.push_surface_combat_mesh(
      combat_ring,
      combat_transform(
        x,
        height + 0.02,
        z,
        0.34 + (1.0 - progress) * 0.45,
        1.0,
        0.34 + (1.0 - progress) * 0.45,
      ),
      edge,
      vp,
      dst,
      cmds,
    )
  }
  if self.world.ui_mode == @game.UIMode::None && !self.ground_targeting {
    if self.world.melee_lock_target(
        self.world.player.facing_angle,
        self.world.player_weapon,
      )
      is Some(enemy) {
      let r = (enemy.size * 0.5 + 3.0) / tile_size
      let height = 0.085
      self.push_surface_combat_mesh(
        combat_ring,
        combat_transform(
          enemy.x / tile_size,
          height,
          enemy.y / tile_size,
          r,
          1.0,
          r,
        ),
        @math3d.Vec4::new(1.4, 1.25, 0.6, 1.0),
        vp,
        dst,
        cmds,
      )
    }
  }
}
