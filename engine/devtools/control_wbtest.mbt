///|
test "paused control runs only the queued steps" {
  let control = RunControl::new()
  assert_true(control.begin_update())
  assert_false(control.step(1))
  control.pause(true)
  assert_false(control.begin_update())
  assert_false(control.step(0))
  assert_true(control.step(2))
  assert_true(control.begin_update())
  assert_true(control.begin_update())
  assert_false(control.begin_update())
  assert_eq(control.updates, 3)
}

///|
test "resume drops steps that were still queued" {
  let control = RunControl::new()
  control.pause(true)
  assert_true(control.step(5))
  control.pause(false)
  assert_true(control.begin_update())
  control.pause(true)
  assert_false(control.begin_update())
}
