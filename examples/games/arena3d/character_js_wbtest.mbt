///|
extern "js" fn js_read_asset(path : String) -> Bytes =
  #| path => new Uint8Array(process.getBuiltinModule("node:fs").readFileSync(path))

///|
test "every registered character can be played" {
  let list = @avatar3d.parse_character_list(
    @utf8.decode(js_read_asset("assets/characters/index.json")),
  )
  assert_true(list.length() > 0)
  for spec in list {
    let avatar = @avatar3d.Avatar::from_glb(js_read_asset(spec.model), spec)
    for _ in 0..<30 {
      avatar.update(
        1.0 / 60.0,
        velocity=@math3d.Vec3::new(0.0, 0.0, 4.8),
        grounded=true,
      )
    }
    assert_eq(avatar.motion(), Run)
    avatar.act(@math3d.Vec3::new(1.0, 0.0, 0.0))
    // Every kind of character has something to show when it shoots.
    assert_true(avatar.is_acting())
  }
}

///|
test "the snapshot names the visible character while the next one loads" {
  let list = @avatar3d.parse_character_list(
    @utf8.decode(js_read_asset("assets/characters/index.json")),
  )
  let game = GameState::new()
  game.characters.append(list)
  game.avatar = Some(
    @avatar3d.Avatar::from_glb(js_read_asset(list[0].model), list[0]),
  )
  game.avatar_id = list[0].id
  game.character = 1
  guard game.character_snapshot() is { "id": String(id), .. } else {
    fail("no character")
  }
  assert_eq(id, list[0].id)
}

///|
test "the longest hint fits a 320 pixel wide screen" {
  let scale = fitting_scale(51, 0.56, 312.0)
  assert_true(@renderer2d.dot_text_size(51, scale~).0 <= 312.0 + 1.0e-9)
  assert_eq(fitting_scale(51, 0.8, 1280.0), 0.8)
}
