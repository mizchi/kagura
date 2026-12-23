///|
fn screen_scene(camera : @camera3d.Camera3D) -> Scene3DSnapshot raise {
  let root = SceneRoot::new()
  let cube = @mesh3d.Mesh3D::cube(1.0)
  root.render(
    group(key="world", children=[
      mesh(key="near", mesh=cube, position=@math3d.Vec3::new(2.0, 1.0, 0.0)),
      mesh(key="far", mesh=cube, position=@math3d.Vec3::new(2.0, 1.0, -5.0)),
      mesh(key="behind", mesh=cube, position=@math3d.Vec3::new(0.0, 0.0, 20.0)),
    ]),
  )
  root.snapshot(camera~)
}

///|
fn looking_at_origin() -> @camera3d.Camera3D {
  @camera3d.Camera3D::new_perspective(
    @math3d.Vec3::new(0.0, 0.0, 10.0),
    @math3d.Vec3::zero(),
    @math3d.Vec3::unit_y(),
    @math.PI / 3.0,
    1.5,
    0.1,
    100.0,
  )
}

///|
/// Image position of a world point through the matrix the renderer uses.
fn project(camera : @camera3d.Camera3D, p : @math3d.Vec3) -> (Double, Double) {
  let m = camera.view_projection_matrix().elements
  let row = (r : Int32) => {
    m[r] * p.x + m[4 + r] * p.y + m[8 + r] * p.z + m[12 + r]
  }
  ((row(0) / row(3) + 1.0) / 2.0, (1.0 - row(1) / row(3)) / 2.0)
}

///|
test "pick agrees with the matrix the renderer projects with" {
  let ortho = @camera3d.Camera3D::new_orthographic(
    @math3d.Vec3::new(0.0, 0.0, 10.0),
    @math3d.Vec3::zero(),
    @math3d.Vec3::unit_y(),
    -4.0,
    8.0,
    -3.0,
    5.0,
    0.1,
    100.0,
  )
  for camera in [looking_at_origin(), ortho] {
    let snap = screen_scene(camera)
    // Right of and above the centre in the world is right of and above it on screen.
    let (x, y) = project(camera, @math3d.Vec3::new(2.0, 1.0, 0.5))
    assert_eq(snap.pick(x, y)[0].0, "world/near")
    let (x, y) = project(camera, @math3d.Vec3::new(2.45, 1.45, 0.5))
    assert_eq(snap.pick(x, y)[0].0, "world/near")
    let (x, y) = project(camera, @math3d.Vec3::new(2.6, 1.0, 0.5))
    assert_false(snap.pick(x, y).iter().any(h => h.0 == "world/near"))
  }
  let (x, y) = project(looking_at_origin(), @math3d.Vec3::new(2.0, 1.0, 0.5))
  assert_true(x > 0.5 && y < 0.5)
}

///|
test "pick lists what is behind the first hit and skips what holds the eye" {
  let camera = looking_at_origin()
  let root = SceneRoot::new()
  let cube = @mesh3d.Mesh3D::cube(1.0)
  root.render(
    group(key="world", children=[
      mesh(key="b", mesh=cube, position=@math3d.Vec3::new(0.0, 0.0, -3.0)),
      mesh(key="a", mesh=cube),
      mesh(key="sky", mesh=@mesh3d.Mesh3D::cube(80.0)),
    ]),
  )
  assert_eq(root.snapshot(camera~).pick(0.5, 0.5).map(h => h.0), [
    "world/a", "world/b",
  ])
}

///|
test "outline surrounds the projected node and drops what is behind the eye" {
  let camera = looking_at_origin()
  let snap = screen_scene(camera)
  let edges = snap.outline("world/near")
  assert_eq(edges.length(), 12)
  let (cx, cy) = project(camera, @math3d.Vec3::new(2.0, 1.0, 0.0))
  let xs = edges.map(e => e.0)
  let ys = edges.map(e => e.1)
  assert_true(xs.iter().any(x => x < cx) && xs.iter().any(x => x > cx))
  assert_true(ys.iter().any(y => y < cy) && ys.iter().any(y => y > cy))
  assert_eq(snap.outline("world/behind").length(), 0)
  // A group is the union of its meshes; a prefix of a name is not its parent.
  assert_eq(snap.outline("world").length(), 24)
  assert_eq(snap.outline("wor").length(), 0)
}

///|
test "outline cuts edges that pass the eye" {
  let root = SceneRoot::new()
  root.render(
    mesh(
      key="floor",
      mesh=@mesh3d.Mesh3D::cube(1.0),
      position=@math3d.Vec3::new(0.0, -1.0, 0.0),
      scale=@math3d.Vec3::new(4.0, 0.1, 60.0),
    ),
  )
  let edges = root.snapshot(camera=looking_at_origin()).outline("floor")
  // The four edges of the end behind the eye are gone.
  assert_eq(edges.length(), 8)
  for e in edges {
    assert_false(e.0.is_nan() || e.0.is_inf() || e.3.is_nan() || e.3.is_inf())
  }
}

///|
test "screen queries need a camera" {
  let snap = { ..screen_scene(looking_at_origin()), camera: None, }
  let picked = Some(snap.pick(0.5, 0.5)) catch { _ => None }
  let outlined = Some(snap.outline("world")) catch { _ => None }
  assert_true(picked is None && outlined is None)
}
