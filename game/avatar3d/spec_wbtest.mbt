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
test "a recorded walk or run can bring its own pace" {
  let list = parse_character_list(
    (
      #|{"version":1,"characters":[{"id":"a","model":"./a.glb","height":1.7,"motions":{"walk":"x"},
      #| "paces":{"walk":0.6,"run":0,"jump":3},"sources":{"walk":{"title":"t"}}}]}
    ),
  )
  assert_eq(list[0].paces.get(Walk), Some(0.6))
  assert_eq(list[0].paces.get(Run), None)
  assert_eq(list[0].paces.get(Jump), None)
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
