///|
test "fresh hunters keep their weapon but have to earn combat skills" {
  for archetype in selectable_archetypes() {
    let w = GameWorld::new(seed=42, hunting_grounds=true)
    w.begin_starting_build(archetype)
    w.mode.restore(Playing)
    assert_eq(w.skills.learned_node_count(), 0)
    assert_eq(w.skills.skill_points, 0)
    assert_eq(w.hunter_slots, [74, 0, 0, 0])
    assert_false(w.assign_hunter_slot(1, 86))
    assert_false(w.request_dash_strike(0.0))
    assert_false(w.request_ground_strike(w.player.x, w.player.y))
    assert_false(w.apply_hunter_preset(StormPreset))
    assert_true(w.inventory.items.all(item => item is None))
    assert_true(w.enemies.is_empty())
  }
}

///|
test "each signature has to activate before a fresh hunter can pick and swap actions" {
  for build in selectable_archetypes() {
    let w = GameWorld::new(seed=38, hunting_grounds=true)
    w.begin_starting_build(build)
    w.mode.show(Playing)
    start_dash(w, 0.0, -1.0)
    assert_eq(w.player.dash_timer, 0)
    assert_false(w.advance_road())
    for _ in 0..<90 {
      w.tick(0.0, -1.0)
      if w.advance_road() {
        break
      }
    }
    assert_eq(w.journey, FirstHunt)
    assert_eq(w.enemies.length(), 1)
    w.deal_player_damage(999)
    assert_eq(w.player.hp, 1)
    for _ in 0..<300 {
      ignore(w.request_basic_attack(-@math.PI / 2.0))
      w.tick(0.0, 0.0)
      if w.advance_road() {
        break
      }
    }
    assert_eq(w.journey, LearnDodge)
    assert_eq(w.level_progress.xp, 0)
    assert_true(w.items.is_empty())
    assert_false(w.advance_road())
    start_dash(w, 0.0, -1.0)
    assert_false(w.advance_road())
    for _ in 0..<180 {
      w.tick(0.0, -1.0)
      ignore(w.advance_road())
      if w.journey == LearnArt {
        break
      }
    }
    assert_eq(w.journey, LearnArt)
    assert_eq(w.skills.learned_node_count(), 1)
    assert_eq(w.hunter_slots, [74, build.signature_key(), 0, 0])
    assert_false(w.assign_hunter_slot(2, 84))
    for _ in 0..<90 {
      match build {
        Melee => w.set_whirlwind(true)
        Mage => ignore(w.request_hunter_spell(LightningArt))
        Ranger => activate_skill(w, 6)
        Summoner => ignore(w.request_hunter_spell(FlamingSkullArt))
      }
      w.tick(0.0, 0.0)
      if w.advance_road() {
        break
      }
    }
    assert_true(w.journey == ClearCourt || w.journey == BindArt)
    if w.journey == ClearCourt {
      w.enemies.clear()
      assert_true(w.advance_road())
    }
    assert_eq(w.journey, BindArt)
    assert_false(w.assign_hunter_slot(0, 86))
    assert_false(w.assign_hunter_slot(2, 74))
    assert_false(w.assign_hunter_slot(2, 0))
    assert_false(w.assign_hunter_slot(2, 51))
    assert_false(w.can_use_action(86))
    assert_true(w.assign_hunter_slot(2, 86))
    assert_true(w.advance_road())
    assert_eq(w.journey, PackHunt)
    assert_eq(w.enemies.length(), 3)
    assert_true(w.assign_hunter_slot(3, 70))
    assert_true(w.assign_hunter_slot(1, 70))
    assert_eq(w.hunter_slots, [74, 70, 86, build.signature_key()])
    assert_true(w.assign_hunter_slot(3, 0))
    assert_false(w.can_use_action(build.signature_key()))
    assert_true(w.assign_hunter_slot(0, 84))
    assert_true(w.can_use_action(74))
    assert_true(w.can_use_action(84))
    assert_true(w.assign_hunter_slot(2, 0))
    assert_false(w.can_use_action(86))
    w.enemies.clear()
    assert_true(w.advance_road())
    assert_eq(w.journey, LeaveRoad)
    let (x, y) = w.journey.beacon()
    w.player.x = x
    w.player.y = y
    assert_true(w.advance_road())
    assert_eq(w.journey, Adventure)
    assert_false(w.advance_road())
    assert_true(w.atlas is Some(_))
    assert_eq(w.skills.skill_points, 1)
    assert_eq(w.hunter_slots, [84, 70, 0, 0])
    w.ui_mode = Skills
    assert_true(w.allocate_skill(SplittingFireball))
    assert_eq(w.skills.skill_points, 0)
    assert_false(w.can_use_action(51))
    assert_true(w.assign_hunter_slot(2, 51))
    assert_true(w.can_use_action(51))
  }
}
