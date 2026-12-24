///|
test "the same seed gives the same numbers" {
  let (a, b) = (create_random(5), create_random(5))
  for _ in 0..<20 {
    let value = a()
    assert_eq(value, b())
    assert_true(value >= 0.0 && value < 1.0)
  }
}
