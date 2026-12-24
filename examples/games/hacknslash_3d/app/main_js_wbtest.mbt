///|
test "install_web_runtime_js installs web hooks" {
  @web_hooks.uninstall()
  assert_false(@web_hooks.is_ready())

  install_web_runtime_js()

  assert_true(@web_hooks.is_ready())
  @web_hooks.uninstall()
}

///|
test "apply_initial_mode_overrides starts in playing auto-play mode when autoplay is enabled" {
  let state = GameState::new(seed=42)

  apply_initial_mode_overrides(state, "", 0, true)

  let is_playing = match state.world.mode.current() {
    @game.Playing => true
    _ => false
  }
  assert_true(is_playing)
  assert_true(state.world.auto_play)
}

///|
test "apply_initial_mode_overrides enables auto_play after snapshot playing warmup" {
  let state = GameState::new(seed=42)

  apply_initial_mode_overrides(state, "playing", 2, true)

  let is_playing = match state.world.mode.current() {
    @game.Playing => true
    _ => false
  }
  assert_true(is_playing)
  assert_true(state.world.auto_play)
  assert_true(state.world.frame_count >= 2)
}

///|
test "apply_debug_skill_unlocks learns all spell nodes when enabled" {
  let state = GameState::new(seed=42)

  apply_debug_skill_unlocks(state, true)

  assert_eq(state.world.skills.get_level(@game.ChainLightning), 1)
  assert_eq(state.world.skills.get_level(@game.SplittingFireball), 1)
  assert_eq(state.world.skills.get_level(@game.IceNova), 1)
  assert_eq(state.world.skills.get_level(@game.HomingMissile), 1)
}

///|
test "apply_initial_audio_settings enables mute from startup settings" {
  let state = GameState::new(seed=42)

  apply_initial_audio_settings(state, true)

  assert_true(state.audio_bank.is_muted())
  assert_eq(state.audio_last_played_state, "muted")
}

///|
test "build_initial_balance_params selects build diverse preset by name" {
  let params = build_initial_balance_params("build_diverse_hackslash")

  assert_true((params.player_speed - 2.0).abs() < 0.0001)
  assert_true((params.map_room_size_scale - 1.2253745535048524).abs() < 0.0001)
}

///|
test "build_initial_balance_params falls back to default preset" {
  let params = build_initial_balance_params("unknown")
  let default_params = @game.BalanceParams::default()

  assert_true(
    (params.player_speed - default_params.player_speed).abs() < 0.0001,
  )
  assert_true(
    (params.enemy_bolt_damage - default_params.enemy_bolt_damage).abs() < 0.0001,
  )
}

///|
test "build_initial_archetype falls back to default archetype" {
  let archetype = build_initial_archetype("")
  assert_eq(@game.character_archetype_to_string(archetype), "melee")
}

///|
test "build_initial_build_policy falls back to default build policy" {
  let policy = build_initial_build_policy("")
  assert_eq(@game.archetype_build_policy_to_string(policy), "aligned")
}

///|
extern "js" fn js_shader_raster_state(shader_id : Int32) -> String =
  #| (id) => JSON.stringify(globalThis.__kaguraRenderSettings?.rasters.get(id) ?? null)

///|
test "ember glows leave depth to the scene so particles behind them show" {
  ignore(GameState::new(seed=42))
  assert_eq(
    js_shader_raster_state(ember_shader.id),
    "{\"depthWriteEnabled\":false}",
  )
}
