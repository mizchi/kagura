///|
fn sample_graph() -> @scene3d.SceneGraph {
  let graph = @scene3d.SceneGraph::new()
  let _ = graph.add_node(
    @scene3d.scene_node(
      mesh=Some(@mesh3d.Mesh3D::plane(2.0, 4.0)),
      position=@math3d.Vec3::new(10.0, -3.0, 5.0),
    ),
  )
  graph
}

///|
test "fit_to_ground scales the longest side and stands the model at the origin" {
  let graph = sample_graph()
  fit_to_ground(graph)
  guard graph_bounds(graph) is Some((lo, hi)) else { fail("no bounds") }
  fn near(a : Double, b : Double) -> Bool {
    (a - b).abs() < 1.0e-9
  }

  assert_true(near(hi.z - lo.z, display_size))
  assert_true(near(hi.x - lo.x, display_size / 2.0))
  assert_true(near(lo.y, 0.0))
  assert_true(near(lo.x + hi.x, 0.0) && near(lo.z + hi.z, 0.0))
}

///|
test "fit_to_ground leaves a graph without meshes alone" {
  let graph = @scene3d.SceneGraph::new()
  fit_to_ground(graph)
  assert_true(graph_bounds(graph) is None)
}

///|
test "apply_base_color_texture binds the image on mesh nodes" {
  let graph = sample_graph()
  apply_base_color_texture(graph, 7)
  guard graph.nodes.get(0) is Some(node) else { fail("missing node") }
  guard node.material is Some(material) else { fail("missing material") }
  assert_eq(material.src_image_id, 7)
}
