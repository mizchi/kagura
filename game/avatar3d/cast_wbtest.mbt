///|
let list : String =
  #|{"version":1,
  #| "characters":[
  #|  {"id":"dummy","model":"./dummy.glb","height":1.8,"motions":{},"stand_in":true},
  #|  {"id":"knight","model":"./knight.glb","height":1.7,"motions":{}}],
  #| "cast":{
  #|  "guard":{"character":"knight","height":2.0,"color":"#ff0000"},
  #|  "clerk":{"character":"dummy"},
  #|  "dragon":{"height":3.0,"width":4.0,"color":"#00FF80"}}}

///|
test "a part is played by a character of the list, or by nobody yet" {
  let cast = parse_cast(list)
  assert_eq(cast.map(role => role.name), ["guard", "clerk", "dragon"])
  guard cast is [guard_, clerk, dragon] else { fail("three parts") }
  assert_eq(guard_.character.map(spec => spec.id), Some("knight"))
  assert_eq(guard_.height, 2.0)
  // The size of its character, unless the part has its own.
  assert_eq(clerk.height, 1.8)
  assert_true(dragon.character is None)
  assert_eq((dragon.width, dragon.depth), (4.0, 4.0))
  let green = dragon.color
  assert_eq((green.x, green.y, green.z), (0.0, 1.0, 128.0 / 255.0))
}

///|
test "a list without a cast has no parts" {
  assert_eq(parse_cast("{\"version\":1,\"characters\":[]}").length(), 0)
}

///|
test "a broken cast is refused and says which part" {
  for
    pair in [
      ("{\"character\":\"nobody\"}", "no character nobody"),
      ("{}", "needs a height"),
      ("{\"height\":0}", "height must be"),
      ("{\"height\":2,\"width\":\"wide\"}", "width must be"),
      ("{\"height\":2,\"color\":\"red\"}", "a color is"),
      ("{\"height\":2,\"color\":\"#12345g\"}", "a color is"),
    ] {
    let (part, reason) = pair
    let said = try {
      ignore(
        parse_cast(
          "{\"version\":1,\"characters\":[],\"cast\":{\"guard\":\{part}}}",
        ),
      )
      "nothing"
    } catch {
      AvatarError(text) => text
    }
    assert_true(said.contains("guard") && said.contains(reason))
  }
}

///|
fn size_of(avatar : Avatar) -> (Double, Double, Double) {
  let bounds = avatar.parts[0].asset.skinned_mesh(avatar.revision, []).bounds()
  (
    (bounds.max_x - bounds.min_x) * avatar.scale,
    (bounds.max_y - bounds.min_y) * avatar.scale,
    (bounds.max_z - bounds.min_z) * avatar.scale,
  )
}

///|
test "a block has the size of its part, looks where it walks and tells what it lacks" {
  guard parse_cast(list) is [.., dragon] else { fail("three parts") }
  let block = dragon.block()
  assert_true(block.is_stand_in())
  assert_eq(size_of(block), (4.0, 3.0, 4.0))
  assert_true(block.head() > 2.0 && block.head() < 3.0)
  run_for(block, 60, @math3d.Vec3::new(3.0, 0.0, 0.0), true)
  assert_true(block.facing().x > 0.99)
  assert_false(block.play("roar"))
  assert_false(block.play("roar"))
  block.act(@math3d.Vec3::unit_z())
  assert_eq(block.missing(), ["idle", "walk", "roar", "action"])
  assert_eq(size_of(block), (4.0, 3.0, 4.0))
}

///|
test "a finished model takes the size of the part but keeps its colours" {
  guard parse_cast(list) is [guard_, clerk, ..] else { fail("three parts") }
  let wave = clip("wave", 1, [0.0, 0.5], [0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
  let model = box_avatar(Map([]), extra=[wave])
  let knight = guard_.dress(model)
  assert_false(knight.is_stand_in())
  assert_eq(knight.height(), 2.0)
  assert_eq(
    (knight.parts[0].material.color.x, knight.parts[0].material.color.y),
    (1.0, 1.0),
  )
  assert_true(knight.play("wave"))
  assert_false(knight.missing().contains("wave"))
  let dummy = clerk.dress(Avatar::block(height=1.0))
  assert_true(dummy.is_stand_in())
  assert_eq(dummy.height(), 1.8)
  assert_eq(dummy.parts[0].material.color.x, clerk.color.x)
}

///|
test "an error that was caught as any error still says what is wrong" {
  let source =
    #|{"version": 1, "characters": [], "cast": {"rival": {"character": "knigth"}}}
  let said = try parse_cast(source) catch {
    error => {
      let error : Error = error
      "\{error}"
    }
  } noraise {
    _ => "nothing"
  }
  assert_eq(said, "rival: the list has no character knigth")
}
