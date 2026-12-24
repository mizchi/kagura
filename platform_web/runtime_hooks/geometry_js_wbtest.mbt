///|
extern "js" fn check_queued_meshes() -> Bool =
  #| () => {
  #|   const [first, second, third, fixed, again] = globalThis.__kaguraWebRuntime.webgpu.commands.slice(-5);
  #|   return first.vertexData instanceof Float32Array && first.indices instanceof Uint32Array &&
  #|     first.vertexData[0] === 1 && second.vertexData[0] === 8 &&
  #|     first.indices === second.indices && second.indices !== third.indices &&
  #|     first.indices[0] === 0 && third.indices[0] === 2 &&
  #|     first.firstIndex === 1 && first.indexCount === 2 &&
  #|     fixed.sharedGeometry && fixed.vertexData === again.vertexData && fixed.indices === again.indices;
  #| }

///|
test "custom draws snapshot mutable meshes and share registered geometry by source identity" {
  test_setup_present_state(true, false, false)
  let vertices : Array[Double] = [1, 0, 0, 0, 0, 1, 0, 0, 1, 1, 0, 0]
  let indices : Array[Int32] = [0, 1, 2]
  fn draw() {
    js_gfx_custom_draw_submit(
      2,
      "@vertex",
      geometry_key(vertices),
      geometry_key(indices),
      () => copy_vertices(vertices),
      previous => snapshot_indices(indices, previous),
      [],
      [],
      1,
      32,
      32,
      0,
      1,
      4,
      1,
      2,
      no_clips,
    )
  }
  draw()
  vertices[0] = 8
  draw()
  indices[0] = 2
  draw()
  register_static_geometry(vertices, indices)
  draw()
  register_static_geometry(vertices, indices)
  draw()
  assert_true(check_queued_meshes())
  test_teardown_present_state()
}
