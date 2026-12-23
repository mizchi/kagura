///|
test "RiggedModel poses the mesh with its bones" {
  let mesh = @mesh3d.Mesh3D::new(
    [
      0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0,
      0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 1.0,
    ],
    [0, 1, 2],
  )
  let graph = @scene3d.SceneGraph::new()
  let _ = graph.add_node(@scene3d.scene_node(mesh=Some(mesh)))
  let skeleton = @skeleton3d.Skeleton::new(
    [
      {
        name: "root",
        parent: -1,
        local_transform: @transform3d.Transform3D::new(),
      },
    ],
    [@math3d.Mat4::identity()],
  )
  let clip : @animation3d.AnimationClip = {
    name: "rise",
    duration: 1.0,
    channels: [
      {
        node_index: 0,
        target: Translation,
        interpolation: Linear,
        times: [0.0, 1.0],
        values: [0.0, 0.0, 0.0, 0.0, 4.0, 0.0],
      },
    ],
  }
  let skin : @skeleton3d.SkinData = {
    joint_indices: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    weights: [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0],
    vertex_count: 3,
  }
  guard RiggedModel::load(graph, Some(skeleton), [clip], Some(skin))
    is Some(rig) else {
    fail("not rigged")
  }
  rig.seek(graph, 0.5)
  guard graph_bounds(graph) is Some((lo, _)) else { fail("no mesh") }
  assert_true((lo.y - 2.0).abs() < 1.0e-6)
}
