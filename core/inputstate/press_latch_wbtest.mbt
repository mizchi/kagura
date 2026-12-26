///|
test "a press that was over before anyone looked is down for one update" {
  let keys = PressLatch::new()
  assert_eq(keys.take([], [32]), [32])
  assert_eq(keys.take([], []), [])
  // Several short presses in one update are one.
  assert_eq(keys.take([], [32, 32]), [32])
  assert_eq(keys.take([], []), [])
}

///|
test "a key that is held stays down, and others keep their order" {
  let keys = PressLatch::new()
  assert_eq(keys.take([87, 68], [87, 68]), [87, 68])
  assert_eq(keys.take([87, 68], [32]), [87, 68, 32])
  assert_eq(keys.take([87], []), [87])
  assert_eq(keys.take([], []), [])
}

///|
test "a key let go and pressed again between two updates is pressed twice" {
  let keys = PressLatch::new()
  assert_eq(keys.take([32], [32]), [32])
  assert_eq(keys.take([32], [32]), [])
  assert_eq(keys.take([32], []), [32])
  assert_eq(keys.take([32], []), [32])
  // The same when the second press is over as well.
  assert_eq(keys.take([], [32]), [])
  assert_eq(keys.take([], []), [32])
  assert_eq(keys.take([], []), [])
}

///|
test "short presses one after another are all seen" {
  let keys = PressLatch::new()
  let seen : Array[Bool] = []
  for _ in 0..<3 {
    seen.push(keys.take([], [32]).contains(32))
    seen.push(keys.take([], []).contains(32))
  }
  assert_eq(seen, [true, false, true, false, true, false])
}
