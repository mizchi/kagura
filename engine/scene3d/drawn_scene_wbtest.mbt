///|
test "drawn scene groups parts under the object they belong to" {
  let cube = @mesh3d.Mesh3D::cube(1.0)
  let drawn = DrawnScene::new(looking_at_origin())
  let at = @math3d.Mat4::translation(2.0, 1.0, 0.0)
  drawn.add("ground", @math3d.Mat4::identity(), mesh=cube)
  drawn.add("enemies", at, id=7, subject="enemy-7")
  drawn.add("enemies", at, id=7, part="body", mesh=cube)
  let snap = drawn.snapshot()
  assert_eq(snap.nodes.map(n => n.path), [
    "ground", "enemies", "enemies/7", "enemies/7/body",
  ])
  assert_eq(snap.nodes.map(n => n.kind), ["mesh", "group", "group", "mesh"])
  assert_eq(snap.nodes[2].subject, Some("enemy-7"))
  // The object stands where it was drawn; the collection has no place of its own.
  assert_eq(snap.nodes[2].position.x, 2.0)
  assert_eq(snap.nodes[1].position.x, 0.0)
  assert_eq(snap.outline("enemies").length(), 12)
}

///|
test "a path used twice stays distinct, and parents precede children" {
  let cube = @mesh3d.Mesh3D::cube(1.0)
  let drawn = DrawnScene::new(looking_at_origin())
  let here = @math3d.Mat4::identity()
  drawn.add("a", here, part="x", mesh=cube)
  drawn.add("b", here, mesh=cube)
  drawn.add("a", here, part="y", mesh=cube)
  drawn.add("b", here, mesh=cube)
  drawn.add("b", here, mesh=cube)
  assert_eq(drawn.snapshot().nodes.map(n => n.path), [
    "a", "a/x", "a/y", "b", "b-2", "b-3",
  ])
}

///|
test "a drawn scene has the bounds the same scene has as a tree" {
  let mesh_data = @mesh3d.Mesh3D::sphere(0.7, 8, 8)
  let camera = looking_at_origin()
  let object = object3d(
    mesh=mesh_data,
    position=@math3d.Vec3::new(1.0, 2.0, -3.0),
    rotation=@math3d.Quaternion::from_axis_angle(@math3d.Vec3::unit_y(), 0.4),
    scale=@math3d.Vec3::new(1.0, 2.0, 1.5),
  )
  let root = SceneRoot::new()
  root.render(
    mesh(
      key="ball",
      mesh=mesh_data,
      position=object.transform.position,
      rotation=object.transform.rotation,
      scale=object.transform.scale,
    ),
  )
  let drawn = DrawnScene::new(camera)
  drawn.add_object("ball", object)
  let expected = root.snapshot(camera~).to_json().stringify()
  assert_eq(drawn.snapshot().to_json().stringify(), expected)
  // The second read takes the ball from the cache.
  assert_eq(drawn.snapshot().to_json().stringify(), expected)
}

///|
test "names from assets become valid keys" {
  let drawn = DrawnScene::new(looking_at_origin())
  drawn.add("stage/倉庫 A:1", @math3d.Mat4::identity(), id=0)
  let paths = drawn.snapshot().nodes.map(n => n.path)
  assert_eq(paths, ["stage", "stage/___A_1", "stage/___A_1/0"])
}

///|
test "every key stays valid, even an empty, long or repeated one" {
  let drawn = DrawnScene::new(looking_at_origin())
  let here = @math3d.Mat4::identity()
  let long = "k".repeat(128)
  drawn.add("stage//wall", here)
  drawn.add(long, here)
  drawn.add(long, here)
  drawn.add(long + "tail", here)
  let nodes = drawn.snapshot().nodes
  assert_eq(nodes[1].path, "stage/_")
  assert_eq(nodes.length(), 6)
  for node in nodes {
    assert_true(
      node.path.split("/").all(k => @hierarchy.valid_key(k.to_owned())),
    )
  }
}

///|
test "the ball holds every vertex of a skinned vertex layout" {
  let stride = @mesh3d.VertexFormat::skinned_3d().stride()
  let points = [(0.0, 0.0), (0.0, 1.0), (-10.0, 0.0), (10.0, 0.0)]
  let data = Array::make(stride * points.length(), 0.0)
  for i, p in points {
    data[i * stride] = p.0
    data[i * stride + 1] = p.1
  }
  let skinned = @mesh3d.Mesh3D::new_with_format(
    data,
    [0, 1, 2, 0, 1, 3],
    @mesh3d.VertexFormat::skinned_3d(),
  )
  assert_true(local_ball_radius(skinned) >= 10.0)
}
