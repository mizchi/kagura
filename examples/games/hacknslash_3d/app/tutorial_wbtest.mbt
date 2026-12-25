///|
test "road saves resume the lesson and retain its signature, slots and rewards" {
  let s = GameState::new_with_params(
    seed=137,
    @game.BalanceParams::default(),
    hunting_grounds=true,
  )
  let w = s.world
  w.begin_starting_build(@game.Mage)
  w.mode.restore(@game.Playing)
  let first = s.serialize_save()
  assert_eq(save_region_name(split_string(first, '|')), "灯守の参道")
  assert_true(s.restore_save(first))
  w.ensure_hunter_loadout()
  assert_eq(w.journey, @game.FindBeacon)
  assert_eq(w.seed, 137)
  assert_eq(w.skills.learned_node_count(), 0)
  assert_eq(w.skills.skill_points, 0)
  w.journey = @game.ReachCourt
  let (x, y) = w.journey.beacon()
  w.player.x = x
  w.player.y = y
  assert_true(w.advance_road())
  let altar = s.serialize_save()
  assert_true(s.restore_save(altar))
  assert_eq(w.journey, @game.LearnArt)
  assert_eq(w.hunter_slots, [74, 53, 0, 0])
  assert_eq(w.enemies.length(), 2)
  assert_eq(w.skills.learned_node_count(), 1)
  w.journey = @game.BindArt
  assert_true(w.assign_hunter_slot(2, 84))
  assert_true(w.advance_road())
  assert_true(w.assign_hunter_slot(0, 53))
  assert_true(s.restore_save(s.serialize_save()))
  assert_eq(w.hunter_slots, [53, 74, 84, 0])
  assert_eq(w.enemies.length(), 3)
  w.enemies.clear()
  assert_true(w.advance_road())
  assert_true(s.restore_save(s.serialize_save()))
  assert_eq(w.journey, @game.LeaveRoad)
  assert_eq(w.skills.skill_points, 0)
  let (x, y) = w.journey.beacon()
  w.player.x = x
  w.player.y = y
  assert_true(w.advance_road())
  for _ in 0..<2 {
    assert_true(s.restore_save(s.serialize_save()))
    w.ensure_hunter_loadout()
    assert_eq(w.journey, @game.Adventure)
    assert_eq(w.skills.skill_points, 1)
    assert_eq(w.skills.learned_node_count(), 1)
    assert_eq(w.hunter_slots, [53, 74, 84, 0])
    assert_true(w.atlas is Some(_))
  }
}
