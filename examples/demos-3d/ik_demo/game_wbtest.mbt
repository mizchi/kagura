///|
test "every face of the chains is on the side its normal points to" {
  let state = DemoState::new()
  @debug.assert_eq(state.arm.mesh.flipped_triangles(), [])
  @debug.assert_eq(state.tentacle.mesh.flipped_triangles(), [])
}

///|
/// Following one bone alone flattened the boxes until faces turned inside out.
test "sharp bends keep the faces of the chains outward" {
  let state = DemoState::new()
  let input = @core.empty_input_snapshot()
  for _ in 0..<1200 {
    state.update(input)
    for chain in [state.arm, state.tentacle] {
      let world = chain.skeleton.compute_world_transforms(chain.poses)
      let bent = @skeleton3d.apply_skin(
        chain.mesh,
        chain.skin,
        chain.skeleton.compute_skinning_matrices(world),
      )
      @debug.assert_eq(bent.flipped_triangles(), [])
    }
  }
}
