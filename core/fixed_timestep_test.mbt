///|
test "fixed step: one update with interpolation remainder" {
  let config = @kagura_core.default_fixed_step_config()
  let state = @kagura_core.initial_fixed_step_state()

  let result = @kagura_core.step_fixed_timestep(state, 20.0, config)

  assert_eq(result.updates, 1)
  assert_eq(result.next_state.tick, 1)
  let diff = (result.alpha - 0.2).abs()
  assert_true(diff <= 0.0001)
}

///|
test "fixed step: remainder carries to next frame" {
  let config = @kagura_core.default_fixed_step_config()
  let state = @kagura_core.initial_fixed_step_state()

  let first = @kagura_core.step_fixed_timestep(state, 10.0, config)
  assert_eq(first.updates, 0)

  let second = @kagura_core.step_fixed_timestep(first.next_state, 10.0, config)
  assert_eq(second.updates, 1)
  assert_eq(second.next_state.tick, 1)
}

///|
test "fixed step: caps updates and drops overloaded backlog" {
  let config = @kagura_core.new_fixed_step_config(60, 4)
  let state = @kagura_core.initial_fixed_step_state()

  let result = @kagura_core.step_fixed_timestep(state, 1000.0, config)

  assert_eq(result.updates, 4)
  assert_eq(result.next_state.tick, 4)
  assert_true(result.alpha < 1.0)
}

///|
/// How many updates each frame gets on a display of `hz`, whose clock is wrong by up
/// to `error` ms.
fn updates_of(hz : Double, error : Double, seconds : Int32) -> Array[Int32] {
  let config = @kagura_core.new_fixed_step_config(60, 6)
  let mut state = @kagura_core.initial_fixed_step_state()
  let mut last = 0.0
  Array::makei((hz * seconds.to_double()).round().to_int(), i => {
    // As good as random, and the same every time.
    let wrong = error * ((i * 7919 % 201).to_double() / 100.0 - 1.0)
    let now = (i + 1).to_double() * 1000.0 / hz + wrong
    let result = @kagura_core.pace_updates(state, now - last, config)
    last = now
    state = result.next_state
    result.updates
  })
}

///|
test "the game is as fast on every display" {
  for hz in [30.0, 50.0, 59.94, 60.0, 75.0, 90.0, 120.0, 144.0, 165.0, 240.0] {
    let updates = updates_of(hz, 1.0, 20).fold(init=0, (sum, n) => sum + n)
    assert_true((updates - 1200).abs() <= 1, msg="\{hz} Hz: \{updates}")
  }
}

///|
test "updates fall evenly on the frames of a display, though its clock is not exact" {
  assert_eq(updates_of(60.0, 2.5, 10), Array::make(600, 1))
  assert_eq(updates_of(30.0, 2.5, 10), Array::make(300, 2))
  assert_eq(updates_of(120.0, 1.5, 10), Array::makei(1200, i => i % 2))
  assert_eq(
    updates_of(240.0, 0.8, 10),
    Array::makei(2400, i => if i % 4 == 3 { 1 } else { 0 }),
  )
  // A display that is a little slower than the game leaves some of its time over. It
  // is made up for in a single frame.
  let uneven = updates_of(59.94, 1.0, 60).filter(n => n != 1)
  assert_true(uneven.length() <= 4 && uneven.iter().all(n => n == 2))
}

///|
test "a long wait is not caught up with" {
  let config = @kagura_core.new_fixed_step_config(60, 6)
  let state = @kagura_core.initial_fixed_step_state()
  let late = @kagura_core.pace_updates(state, 60000.0, config)
  assert_eq(late.updates, 6)
  assert_eq(late.next_state.tick, 6)
  let next = @kagura_core.pace_updates(late.next_state, 16.7, config)
  assert_eq(next.updates, 1)
  assert_eq(@kagura_core.pace_updates(state, -5.0, config).updates, 0)
}
