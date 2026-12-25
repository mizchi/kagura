///|
test "sparks originate above the actual contact surface on slopes" {
  let s = aim_test_state()
  s.world.dungeon.terrain_surface = Some(
    @terrain3d.HeightField::new(
      20,
      20,
      Array::makei(21 * 21, i => (i % 21).to_double() * 0.2),
    ),
  )
  s.spawn_hit_sparks(9.5 * tile_size, 8.5 * tile_size)
  let spark = s.particle_manager.emitters[0].emitter.config.position
  assert_eq(spark.x, 9.5)
  assert_eq(spark.z, 8.5)
  assert_true((spark.y - 2.4).abs() < 0.00001)
}

///|
test "only contact lights up the floor and recoil has no follow drift" {
  let s = aim_test_state()
  s.world.player.facing_angle = 0.0
  s.update_combat_camera()
  let before = s.camera.target
  for hits in [0, 1] {
    let event = @game.MeleeImpact(
      @game.Cleaver,
      @game.Finisher,
      32.0,
      64.0,
      0.0,
      hits,
    )
    s.apply_melee_feedback(event)
    s.queue_combat_visual(event)
    s.update_combat_camera()
    if hits == 0 {
      assert_true(s.combat_visuals[0].ground_light() is None)
      assert_eq(s.camera.target.x, before.x)
    } else {
      let light = s.combat_visuals[1].ground_light().unwrap()
      assert_eq(light.x, 32.0 / tile_size)
      assert_true(light.strength > 0.0)
      assert_true(
        s.camera.target.x < before.x && s.camera.target.x > before.x - 0.11,
      )
    }
  }
  s.combat_feedback.hitstop.cancel()
  s.update_combat_camera()
  assert_eq(s.camera.target.x, before.x)
  for _ in 0..<12 {
    s.tick_combat_visuals()
  }
  assert_true(s.combat_visuals.is_empty())
}

///|
test "blue lightning lands on its target and orange fire decays over half a second" {
  let s = aim_test_state()
  s.queue_combat_visual(@game.ChainLightningArc(0.0, 0.0, 24.0, 96.0))
  let bolt = s.combat_visuals[0].ground_light().unwrap()
  assert_eq(bolt.z, 96.0 / tile_size)
  assert_true(bolt.strength < 0.0)
  s.queue_combat_visual(
    @game.CombatImpact(@game.FlameBlast, 32.0, 48.0, 48.0, 2),
  )
  let fire = s.combat_visuals[1]
  let start = fire.ground_light().unwrap().strength
  assert_true(start > 0.0)
  for _ in 0..<15 {
    s.tick_combat_visuals()
  }
  assert_eq(fire.ground_light().unwrap().strength, start / 4.0)
  for _ in 0..<15 {
    s.tick_combat_visuals()
  }
  assert_true(s.combat_visuals.is_empty())
}

///|
test "damage from split projectiles stays legible over a single target" {
  let s = GameState::new(seed=42)
  s.world.mode.restore(@game.Playing)
  for n in [6, 5, 5] {
    s.spawn_damage_popup(s.world.player.x, s.world.player.y, n, 0xFFF0BB)
  }
  let numbers = s.hunter_combat_view().damage
  assert_eq(numbers.length(), 3)
  for i in 0..<numbers.length() {
    for j in 0..<i {
      let a = numbers[i]
      let b = numbers[j]
      assert_true((a.y - b.y).abs() >= 4.9 || (a.x - b.x).abs() >= 5.0)
    }
  }
}
