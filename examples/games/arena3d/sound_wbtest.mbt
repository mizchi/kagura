///|
/// Mix 50 ms and return the energy of the left and right channels.
fn GameState::rendered_energy(self : GameState) -> (Double, Double) {
  let frames = 2205
  let output : FixedArray[Float] = FixedArray::make(frames * 2, 0.0)
  self.audio_ctx.render(frames, output)
  let mut left = 0.0
  let mut right = 0.0
  for i in 0..<frames {
    let l = output[i * 2].to_double()
    let r = output[i * 2 + 1].to_double()
    left += l * l
    right += r * r
  }
  (left, right)
}

///|
test "a sound pans to its side of the screen and fades with distance" {
  for first_person in [false, true] {
    let energy_at = (side : Double, ahead : Double) => {
      let state = GameState::new()
      state.first_person = first_person
      let direction = state.aim_direction()
      let right = direction.cross(@math3d.Vec3::unit_y()).normalize()
      let position = state
        .eye()
        .add(right.scale(side))
        .add(direction.scale(ahead))
      state.play_sound_at(state.sfx_impact, position)
      state.rendered_energy()
    }
    let (left, right) = energy_at(8.0, 8.0)
    assert_true(right > left * 1.5)
    let (left, right) = energy_at(-8.0, 8.0)
    assert_true(left > right * 1.5)
    let (near_left, near_right) = energy_at(0.0, 0.5)
    assert_true(near_left > 0.0)
    assert_true((near_left - near_right).abs() < near_left * 0.01)
    let (far_left, _) = energy_at(0.0, 30.0)
    assert_true(far_left > 0.0 && far_left < near_left * 0.25)
  }
}

///|
test "a shot is silent in flight and sounds where it lands" {
  let state = GameState::new()
  state.enemies.clear()
  state.physics = @physics3d.PhysicsWorld::new(@math3d.Vec3::zero(), 2.0)
  let right = state.aim_direction().cross(@math3d.Vec3::unit_y()).normalize()
  let position = state.eye().add(right.scale(5.0))
  state.enemies.push({
    active: true,
    position,
    waypoints: [position],
    waypoint_idx: 0,
  })
  state.fire_shot(state.eye(), right)
  state.update_shots()
  assert_true(state.shots[0].impact_frames == 0)
  assert_eq(state.rendered_energy(), (0.0, 0.0))
  for _ in 0..<30 {
    state.update_shots()
  }
  assert_false(state.enemies[0].active)
  let (left, right) = state.rendered_energy()
  assert_true(right > left * 1.5)
}
