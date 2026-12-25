///|
test "every sample is drawn with the PBR shader" {
  let state = DemoState::new()
  let mut samples = 0
  for _, node in state.scene.graph().nodes {
    guard node.material is Some(material) else { continue }
    samples += 1
    // The renderer reads this pair as "no PBR material".
    assert_false(material.metallic == 0.0 && material.roughness == 0.5)
  }
  assert_eq(samples, grid_size * grid_size)
}
