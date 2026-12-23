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
