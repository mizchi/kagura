///|
fn game_to_effect_world_position(
  x : Double,
  y : Double,
  height : Double,
) -> @math3d.Vec3 {
  @math3d.Vec3::new(x / tile_size, height, y / tile_size)
}

///|
fn same_placement(
  a : @effect.EffectPlacement,
  b : @effect.EffectPlacement,
) -> Bool {
  fn same(p : @math3d.Vec3, q : @math3d.Vec3) -> Bool {
    p.x == q.x && p.y == q.y && p.z == q.z
  }
  a.scale == b.scale &&
  same(a.origin, b.origin) &&
  (match (a.target, b.target) {
    (Some(p), Some(q)) => same(p, q)
    (None, None) => true
    _ => false
  })
}

///|
fn queue_active_effect(
  state : GameState,
  label : String,
  doc : @effect.EffectDocument,
  placement : @effect.EffectPlacement,
) -> Unit {
  fn lift(p : @math3d.Vec3) -> @math3d.Vec3 {
    @math3d.Vec3::new(
      p.x,
      p.y +
      @game.get_tile_height(
        state.world.dungeon,
        p.x * tile_size,
        p.z * tile_size,
      ),
      p.z,
    )
  }
  let placement = @effect.new_effect_placement(
    lift(placement.origin),
    placement.target.map(lift),
    placement.scale,
  )
  // Particles write depth and only nearer ones are drawn, so a second effect
  // that starts in the same place at the same time never shows.
  for effect in state.active_effects.rev_iter() {
    guard effect.elapsed == 0.0 else { break }
    if effect.label == label && same_placement(effect.placement, placement) {
      return
    }
  }
  state.active_effects.push({ label, doc, placement, elapsed: 0.0, })
}

///|
fn chain_lightning_effect_placement(
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(start_x, start_y, 0.45),
    Some(game_to_effect_world_position(end_x, end_y, 0.45)),
    1.0,
  )
}

///|
fn homing_missile_effect_placement(
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(start_x, start_y, 0.58),
    Some(game_to_effect_world_position(end_x, end_y, 0.62)),
    1.0,
  )
}

///|
fn fireball_burst_effect_placement(
  x : Double,
  y : Double,
  scale : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(x, y, 0.35),
    None,
    scale,
  )
}

///|
fn homing_missile_impact_effect_placement(
  x : Double,
  y : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(x, y, 0.34),
    None,
    1.1,
  )
}

///|
fn ice_nova_effect_placement(
  x : Double,
  y : Double,
  radius : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(x, y, 0.18),
    None,
    @cmp.maximum(1.0, radius / tile_size),
  )
}

///|
fn ground_ring_telegraph_effect_placement(
  x : Double,
  y : Double,
  radius : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(x, y, 0.03),
    None,
    @cmp.maximum(1.0, radius / tile_size),
  )
}

///|
fn ground_line_telegraph_effect_placement(
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> @effect.EffectPlacement {
  @effect.new_effect_placement(
    game_to_effect_world_position(start_x, start_y, 0.03),
    Some(game_to_effect_world_position(end_x, end_y, 0.03)),
    1.0,
  )
}

///|
fn GameState::queue_chain_lightning_effect(
  self : GameState,
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "chain_lightning",
    @effect.chain_lightning_effect_document(),
    chain_lightning_effect_placement(start_x, start_y, end_x, end_y),
  )
}

///|
fn GameState::queue_beam_lightning_effect(
  self : GameState,
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "beam_lightning",
    @effect.beam_lightning_effect_document(),
    chain_lightning_effect_placement(start_x, start_y, end_x, end_y),
  )
}

///|
fn GameState::queue_meteor_fall_effect(
  self : GameState,
  x : Double,
  y : Double,
  radius : Double,
) -> Unit {
  queue_active_effect(
    self,
    "meteor_fall",
    @effect.meteor_fall_effect_document(),
    fireball_burst_effect_placement(x, y, @cmp.maximum(1.0, radius / tile_size)),
  )
}

///|
fn GameState::queue_homing_missile_effect(
  self : GameState,
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "homing_missile",
    @effect.homing_missile_effect_document(),
    homing_missile_effect_placement(start_x, start_y, end_x, end_y),
  )
}

///|
fn GameState::queue_homing_missile_impact_effect(
  self : GameState,
  x : Double,
  y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "homing_missile_impact",
    @effect.homing_missile_impact_effect_document(),
    homing_missile_impact_effect_placement(x, y),
  )
}

///|
fn GameState::queue_fireball_burst_effect(
  self : GameState,
  x : Double,
  y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "splitting_fireball",
    @effect.splitting_fireball_effect_document(),
    fireball_burst_effect_placement(x, y, 1.2),
  )
}

///|
fn GameState::queue_fireball_cast_effect(
  self : GameState,
  x : Double,
  y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "splitting_fireball_cast",
    @effect.splitting_fireball_cast_effect_document(),
    fireball_burst_effect_placement(x, y, 0.9),
  )
}

///|
fn GameState::queue_ice_nova_effect(
  self : GameState,
  x : Double,
  y : Double,
  radius : Double,
) -> Unit {
  queue_active_effect(
    self,
    "ice_nova",
    @effect.ice_nova_effect_document(),
    ice_nova_effect_placement(x, y, radius),
  )
}

///|
fn GameState::queue_ground_ring_telegraph_effect(
  self : GameState,
  x : Double,
  y : Double,
  radius : Double,
) -> Unit {
  queue_active_effect(
    self,
    "ground_telegraph_ring",
    @effect.ground_telegraph_ring_effect_document(),
    ground_ring_telegraph_effect_placement(x, y, radius),
  )
}

///|
fn GameState::queue_enemy_telegraph_effect(
  self : GameState,
  x : Double,
  y : Double,
  radius : Double,
) -> Unit {
  queue_active_effect(
    self,
    "enemy_telegraph_ring",
    @effect.enemy_telegraph_ring_effect_document(),
    ground_ring_telegraph_effect_placement(x, y, radius),
  )
}

///|
fn GameState::queue_ground_line_telegraph_effect(
  self : GameState,
  start_x : Double,
  start_y : Double,
  end_x : Double,
  end_y : Double,
) -> Unit {
  queue_active_effect(
    self,
    "ground_telegraph_line",
    @effect.ground_telegraph_line_effect_document(),
    ground_line_telegraph_effect_placement(start_x, start_y, end_x, end_y),
  )
}

///|
fn GameState::update_active_effects(self : GameState, dt : Double) -> Unit {
  for active_effect in self.active_effects {
    let next_elapsed = active_effect.elapsed + dt
    let bursts = @effect.build_effect_runtime_window(
      active_effect.doc,
      active_effect.elapsed,
      next_elapsed,
      active_effect.placement,
    )
    for burst in bursts {
      self.particle_manager.spawn(burst.config)
    }
    active_effect.elapsed = next_elapsed
  }
  let still_active : Array[ActiveEffectInstance] = []
  for active_effect in self.active_effects {
    if active_effect.elapsed <= active_effect.doc.duration + 0.000001 {
      still_active.push(active_effect)
    }
  }
  self.active_effects = still_active
}
