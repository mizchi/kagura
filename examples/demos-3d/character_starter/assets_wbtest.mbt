///|
extern "js" fn js_read_asset(path : String) -> Bytes =
  #| path => new Uint8Array(process.getBuiltinModule("node:fs").readFileSync(path))

///|
fn character_list() -> String raise {
  @utf8.decode(js_read_asset("assets/characters/index.json"))
}

///|
fn mannequin(library : @avatar3d.MotionLibrary) -> @avatar3d.Avatar raise {
  let specs = @avatar3d.parse_character_list(character_list())
  @avatar3d.Avatar::from_glb(js_read_asset(specs[0].model), specs[0], library~)
}

///|
/// Lowest and highest point with the feet at 0. In the air the toes hang down.
fn extent(avatar : @avatar3d.Avatar) -> (Double, Double) raise {
  let root = @scene3d.SceneRoot::new()
  root.render(avatar.view(key="body", position=@math3d.Vec3::zero()))
  let mut low = 1.0e30
  let mut high = -1.0e30
  for _, node in root.graph().nodes {
    if node.mesh is Some(mesh) {
      let bounds = mesh.bounds()
      let matrix = node.transform.to_mat4()
      let y = at => matrix.mul_vec4(@math3d.Vec4::new(0.0, at, 0.0, 1.0)).y
      low = low.min(y(bounds.min_y))
      high = high.max(y(bounds.max_y))
    }
  }
  (low, high)
}

///|
test "the mannequin has every shared motion and stays on the ground" {
  let library = @avatar3d.MotionLibrary::from_glb(
    js_read_asset("assets/characters/motions.glb"),
  )
  let avatar = mannequin(library)
  let names = library.names()
  assert_eq(names.length(), 19)
  for name in names {
    assert_true(avatar.play(name, playback=Loop))
    for _ in 0..<45 {
      avatar.update(tick, velocity=@math3d.Vec3::zero(), grounded=true)
    }
    let (low, high) = extent(avatar)
    if low < -0.15 || low > 0.45 || high > 2.2 {
      fail("\{name} reaches from \{low} to \{high}")
    }
  }
}

///|
test "the game plays its characters with the shared motions" {
  let library = @avatar3d.MotionLibrary::from_glb(
    js_read_asset("assets/characters/motions.glb"),
  )
  let game = Game::new()
  let model = mannequin(library)
  for role in @avatar3d.parse_cast(character_list()) {
    game.enter(role, role.dress(model))
  }
  guard (game.player.avatar, game.rival.avatar) is (Some(player), Some(rival)) else {
    fail("no avatar")
  }
  // The mannequin holds everyone's place, and can do all that is asked of it.
  guard game.report() is { "stand_ins": stand_ins, .. } else { fail("no list") }
  json_inspect(stand_ins, content=[
    "player", "rival", "coach", "lesson: ほら、相手が来た。", "voice lesson_1",
    "lesson: 三回当てれば倒せる。やってみよう。", "voice lesson_2",
    "sound swing", "sound hit", "sound fall",
  ])
  game.run_for(30, ['W', key_shift])
  assert_eq(player.motion(), Walk)
  game.run_for(30, ['W'])
  assert_eq(player.motion(), Run)
  game.run_for(30, ['C'])
  assert_eq(player.playing(), Some("crouch"))
  game.run_for(2, [])
  assert_eq(player.playing(), None)
  // Three punches in reach put the rival down.
  game.player.position = game.rival.position.add(
    @math3d.Vec3::new(0.0, 0.0, 1.0),
  )
  for _ in 0..<3 {
    game.run_for(1, ['F'])
    assert_true(player.is_acting())
    game.run_for(70, [])
  }
  assert_eq(rival.playing(), Some("death"))
  // Its model may arrive just then.
  game.rival.wear(rival.variant())
  assert_eq(game.rival.playing(), Some("death"))
  game.run_for(1, ['D', 'R'])
  assert_eq(player.playing(), Some("roll"))
  assert_eq(game.coach.playing(), Some("talk"))
  for actor in game.actors() {
    guard actor.avatar is Some(avatar) else { fail("nobody plays it") }
    assert_eq(avatar.missing(), [])
  }
}
