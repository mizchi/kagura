///|
test "overlapping requests extend to the longer hold and never stack" {
  let stop = @hitstop.Hitstop::new()
  stop.request(3)
  assert_true(stop.consume_tick())
  stop.request(4)
  stop.request(2)
  for _ in 0..<4 {
    assert_true(stop.consume_tick())
  }
  assert_false(stop.consume_tick())
  assert_eq(stop.remaining, 0)
}

///|
test "cancellation can resume gameplay on this tick" {
  let stop = @hitstop.Hitstop::new()
  stop.request(6)
  stop.cancel()
  stop.request(-1)
  assert_false(stop.consume_tick())
}

///|
test "a superseding reaction can shorten a hold" {
  let stop = @hitstop.Hitstop::new()
  stop.request(6)
  stop.request(1, replace=true)
  assert_true(stop.consume_tick())
  assert_false(stop.consume_tick())
  stop.request(-1, replace=true)
  assert_false(stop.consume_tick())
}
