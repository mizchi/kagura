///|
fn assert_node_matrix(elements : Array[Double]) -> Unit raise {
  let json : Json = {
    "matrix": Json::array(elements.map(x => Json::number(x))),
  }
  let node = parse_node(json)
  let actual = @transform3d.Transform3D::from_components(
    node.translation,
    node.rotation,
    node.scale,
  ).to_mat4()
  for i in 0..<16 {
    assert_true((actual.elements[i] - elements[i]).abs() < 1.0e-6)
  }
}

///|
test "node matrix: +Y rotation of 90 degrees with translation and scale" {
  // +X -> -Z, +Z -> +X, scaled by (2, 3, 4), moved to (5, 6, 7).
  assert_node_matrix([
    0.0, 0.0, -2.0, 0.0, 0.0, 3.0, 0.0, 0.0, 4.0, 0.0, 0.0, 0.0, 5.0, 6.0, 7.0, 1.0,
  ])
}

///|
test "node matrix: rotation written by Tripo align_image" {
  let c = 0.8278490304946899
  let s = 0.5609509348869324
  assert_node_matrix([
    c,
    0.0,
    s,
    0.0,
    0.0,
    1.0,
    0.0,
    0.0,
    -s,
    0.0,
    c,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
  ])
}

///|
test "node matrix: mirrored axes keep their handedness" {
  // Mirrored in X.
  assert_node_matrix([
    -1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0,
  ])
  // Mirrored in Z, then turned 90 degrees about +Y and scaled by 2.
  assert_node_matrix([
    0.0, 0.0, -2.0, 0.0, 0.0, 2.0, 0.0, 0.0, -2.0, 0.0, 0.0, 0.0, 1.0, 2.0, 3.0,
    1.0,
  ])
}

///|
test "node matrix: an incomplete matrix falls back to TRS" {
  let json : Json = { "matrix": [2.0, 0.0], "translation": [1.0, 2.0, 3.0] }
  let node = parse_node(json)
  assert_true(node.translation.y == 2.0)
  assert_true(node.scale.x == 1.0)
}
