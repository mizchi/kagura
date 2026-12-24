///|
fn approx(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-6
}

///|
test "Mesh3D cube vertex count" {
  let mesh = Mesh3D::cube(1.0)
  assert_eq(mesh.vertex_count(), 24) // 6 faces * 4 vertices
  assert_eq(mesh.triangle_count(), 12) // 6 faces * 2 triangles
}

///|
test "Mesh3D cube stride" {
  let mesh = Mesh3D::cube(2.0)
  assert_eq(mesh.vertex_data.length(), 24 * vertex3d_stride)
  assert_eq(mesh.indices.length(), 36) // 12 triangles * 3
}

///|
test "Mesh3D cube normals" {
  let mesh = Mesh3D::cube(1.0)
  // First face (+Z): normal should be (0, 0, 1)
  let nx = mesh.vertex_data[3]
  let ny = mesh.vertex_data[4]
  let nz = mesh.vertex_data[5]
  assert_true(approx(nx, 0.0))
  assert_true(approx(ny, 0.0))
  assert_true(approx(nz, 1.0))
}

///|
test "Mesh3D plane" {
  let mesh = Mesh3D::plane(10.0, 5.0)
  // Default subdivisions=4: (4+1)^2 = 25 vertices, 4*4*2 = 32 triangles
  assert_eq(mesh.vertex_count(), 25)
  assert_eq(mesh.triangle_count(), 32)
  // Normal should be (0, 1, 0) for all vertices
  for i in 0..<mesh.vertex_count() {
    let base = i * vertex3d_stride
    assert_true(approx(mesh.vertex_data[base + 3], 0.0))
    assert_true(approx(mesh.vertex_data[base + 4], 1.0))
    assert_true(approx(mesh.vertex_data[base + 5], 0.0))
  }
}

///|
test "Mesh3D sphere vertex count" {
  let mesh = Mesh3D::sphere(1.0, 8, 4)
  let expected_verts = (4 + 1) * (8 + 1)
  assert_eq(mesh.vertex_count(), expected_verts)
  let expected_tris = 4 * 8 * 2
  assert_eq(mesh.triangle_count(), expected_tris)
}

///|
test "Mesh3D sphere normals are unit length" {
  let mesh = Mesh3D::sphere(1.0, 4, 4)
  for i in 0..<mesh.vertex_count() {
    let base = i * vertex3d_stride
    let nx = mesh.vertex_data[base + 3]
    let ny = mesh.vertex_data[base + 4]
    let nz = mesh.vertex_data[base + 5]
    let len = (nx * nx + ny * ny + nz * nz).sqrt()
    assert_true(approx(len, 1.0))
  }
}

///|
test "Mesh3D sphere positions on surface" {
  let r = 2.0
  let mesh = Mesh3D::sphere(r, 6, 4)
  for i in 0..<mesh.vertex_count() {
    let base = i * vertex3d_stride
    let px = mesh.vertex_data[base]
    let py = mesh.vertex_data[base + 1]
    let pz = mesh.vertex_data[base + 2]
    let dist = (px * px + py * py + pz * pz).sqrt()
    assert_true(approx(dist, r))
  }
}

///|
/// Back faces are not drawn, so the front has to be where the normals point.
test "primitive triangles face the same way as their normals" {
  let primitives = [
    ("cube", Mesh3D::cube(1.0)),
    ("box", Mesh3D::box(1.0, 2.0, 3.0)),
    ("plane", Mesh3D::plane(2.0, 3.0, subdivisions=2)),
    ("sphere", Mesh3D::sphere(1.0, 8, 6)),
    ("coarse sphere", Mesh3D::sphere(0.15, 4, 3)),
  ]
  for primitive in primitives {
    let (name, mesh) = primitive
    let data = mesh.vertex_data
    let mut visible = 0
    for t = 0; t < mesh.indices.length(); t = t + 3 {
      let a = mesh.indices[t] * vertex3d_stride
      let b = mesh.indices[t + 1] * vertex3d_stride
      let c = mesh.indices[t + 2] * vertex3d_stride
      let ux = data[b] - data[a]
      let uy = data[b + 1] - data[a + 1]
      let uz = data[b + 2] - data[a + 2]
      let vx = data[c] - data[a]
      let vy = data[c + 1] - data[a + 1]
      let vz = data[c + 2] - data[a + 2]
      let nx = uy * vz - uz * vy
      let ny = uz * vx - ux * vz
      let nz = ux * vy - uy * vx
      // The poles of a sphere have triangles without area.
      if nx * nx + ny * ny + nz * nz < 1.0e-12 {
        continue
      }
      visible += 1
      for corner in [a, b, c] {
        let facing = nx * data[corner + 3] +
          ny * data[corner + 4] +
          nz * data[corner + 5]
        if facing <= 0.0 {
          fail("\{name}: triangle \{t / 3} faces away from its normals")
        }
      }
    }
    assert_true(visible > 0)
  }
}

///|
test "Mesh3D bounds are cached at construction" {
  let cube = Mesh3D::cube(2.0)
  let cube_bounds = cube.bounds()
  assert_true(approx(cube_bounds.min_x, -1.0))
  assert_true(approx(cube_bounds.min_y, -1.0))
  assert_true(approx(cube_bounds.min_z, -1.0))
  assert_true(approx(cube_bounds.max_x, 1.0))
  assert_true(approx(cube_bounds.max_y, 1.0))
  assert_true(approx(cube_bounds.max_z, 1.0))

  let plane = Mesh3D::plane(10.0, 6.0)
  let plane_bounds = plane.bounds()
  assert_true(approx(plane_bounds.min_x, -5.0))
  assert_true(approx(plane_bounds.max_x, 5.0))
  assert_true(approx(plane_bounds.min_y, 0.0))
  assert_true(approx(plane_bounds.max_y, 0.0))
  assert_true(approx(plane_bounds.min_z, -3.0))
  assert_true(approx(plane_bounds.max_z, 3.0))
}

///|
/// Each triangle must turn the same way as the normals of its corners, or
/// back-face culling removes it.
fn assert_faces_outward(mesh : Mesh3D) -> Unit raise {
  let at = (vertex : Int32, field : Int32) => {
    mesh.vertex_data[vertex * 8 + field]
  }
  for i in 0..<(mesh.indices.length() / 3) {
    let (a, b, c) = (
      mesh.indices[i * 3],
      mesh.indices[i * 3 + 1],
      mesh.indices[i * 3 + 2],
    )
    let edge = (to : Int32, field : Int32) => at(to, field) - at(a, field)
    let (ux, uy, uz) = (edge(b, 0), edge(b, 1), edge(b, 2))
    let (vx, vy, vz) = (edge(c, 0), edge(c, 1), edge(c, 2))
    let (nx, ny, nz) = (uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx)
    let facing = nx * at(a, 3) + ny * at(a, 4) + nz * at(a, 5)
    // A cone's tip leaves triangles without an area.
    if nx * nx + ny * ny + nz * nz > 1.0e-12 {
      assert_true(facing > 0.0)
    }
  }
}

///|
test "cylinder and cone are closed, centered and face outward" {
  let cylinder = Mesh3D::cylinder(0.5, 2.0, 12)
  assert_faces_outward(cylinder)
  assert_eq((cylinder.bounds.min_y, cylinder.bounds.max_y), (-1.0, 1.0))
  assert_eq(cylinder.triangle_count(), 48)
  let cone = Mesh3D::cylinder(0.5, 2.0, 12, top_radius=0.0)
  assert_faces_outward(cone)
  assert_eq(cone.triangle_count(), 36)
  assert_faces_outward(Mesh3D::sphere(1.0, 12, 8))
  assert_faces_outward(Mesh3D::cube(1.0))
}
