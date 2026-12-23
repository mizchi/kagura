///|
test "the character list names a clip for each motion" {
  let list = parse_character_list(
    (
      #|{"version":1,"characters":[{"id":"a","model":"./a.glb","height":1.7,"motions":{"idle":"x","run":"y"}},
      #| {"id":"b","model":"./b.glb","height":2,"motions":{}}]}
    ),
  )
  assert_eq(list.map(spec => spec.id), ["a", "b"])
  assert_eq(list[0].motions.get(Run), Some("y"))
  assert_eq(list[0].motions.get(Jump), None)
  assert_eq(list[1].height, 2.0)
}

///|
test "a broken character list is refused" {
  for
    source in [
      "x", "{}", "{\"version\":2,\"characters\":[]}", "{\"version\":1,\"characters\":[{\"id\":\"a\",\"model\":\"m\",\"height\":0}]}",
    ] {
    let refused = try {
      ignore(parse_character_list(source))
      false
    } catch {
      _ => true
    }
    assert_true(refused)
  }
}
