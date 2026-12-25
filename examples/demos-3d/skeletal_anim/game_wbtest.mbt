///|
test "every face of a tentacle is on the side its normal points to" {
  let (mesh, skin) = build_tentacle_mesh()
  @debug.assert_eq(mesh.flipped_triangles(), [])
  assert_eq(skin.vertex_count, mesh.vertex_count())
}
