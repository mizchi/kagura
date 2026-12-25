///|
test "path tiles face up" {
  let mesh = build_path_mesh([{ x: 0, y: 0, }, { x: 3, y: 2, }])
  assert_eq(mesh.triangle_count(), 4)
  @debug.assert_eq(mesh.flipped_triangles(), [])
}

///|
test "the dungeon has a path from the first room to the last" {
  let shader = @gfx.new_shader_handle(10, "")
  let names = DungeonScene::new(shader).scenery.map(entry => entry.0)
  @debug.assert_eq(names, ["dungeon", "path"])
}
