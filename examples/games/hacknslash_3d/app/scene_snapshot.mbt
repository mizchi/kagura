///|
fn enemy_kind_key(kind : @game.EnemyKind) -> String {
  match kind {
    @game.Zombie => "zombie"
    @game.Wolf => "wolf"
    @game.Basic => "basic"
    @game.Fast => "fast"
    @game.Tank => "tank"
    @game.Ranged => "ranged"
    @game.Boss => "boss"
    @game.Exploder => "exploder"
    @game.Summoner => "summoner"
    @game.Berserker => "berserker"
    @game.Teleporter => "teleporter"
    @game.Swarm => "swarm"
    @game.Caster => "caster"
  }
}

///|
/// The things a player can meet, as the last frame drew them. Built only when a
/// tool reads it, so it costs the frame nothing.
///
/// Terrain and scenery are left out: each is one merged mesh around the whole
/// view, whose box would be hit before anything standing in it. Animated bodies
/// use their bind pose.
fn GameState::drawn_scene(
  self : GameState,
  camera : @camera3d.Camera3D,
) -> @scene3d.DrawnScene {
  let drawn = @scene3d.DrawnScene::new(camera)
  let player = self.player_transform().to_mat4()
  drawn.add("player", player, subject="player")
  for part in self.character.parts {
    if !(self.world.arts.guarding && is_stowed_shield(part)) {
      drawn.add("player", player, part=part.name, mesh=part.mesh)
    }
  }
  for entry in self.enemy_models.drawn {
    let (index, kind, model) = entry
    drawn.add(
      "enemies/" + enemy_kind_key(kind),
      model,
      id=index,
      mesh=self.enemy_models.get_equipped_mesh_data(kind).geometry.bind_mesh,
    )
  }
  for chest in self.world.chests {
    guard self.is_chest_drawn(chest) else { continue }
    let (body, lid) = self.chest_transforms(chest)
    drawn.add("chests", body.to_mat4(), id=chest.id)
    for part in treasure_body.parts {
      let world = body.to_mat4()
      drawn.add("chests", world, id=chest.id, part="body", mesh=part.mesh)
    }
    for part in treasure_lid.parts {
      let world = lid.to_mat4()
      drawn.add("chests", world, id=chest.id, part="lid", mesh=part.mesh)
    }
  }
  let scratch = self.entity_instance_scratch
  for
    group in [
      ("items", self.meshes.item, scratch.item_instances),
      ("arrows", self.meshes.arrow, scratch.arrow_instances),
      ("fireballs", self.meshes.projectile, scratch.fireball_instances),
      ("missiles", self.meshes.projectile, scratch.homing_missile_instances),
      (
        "enemy-shots",
        self.meshes.projectile,
        scratch.enemy_projectile_instances,
      ),
    ] {
    let (name, mesh, instances) = group
    for i, instance in instances {
      drawn.add(name, instance.transform.to_mat4(), id=i, mesh~)
    }
  }
  drawn
}
