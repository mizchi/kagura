///|
test "a change of target carries the previous velocity through the reversal" {
  let s = @spring.Spring::new(0).step(1, stiffness=0.2, retention=0.6)
  let next = s.step(0, stiffness=0.2, retention=0.6)
  assert_true(next.value > s.value)
  let mut settling = next
  for _ in 0..<90 {
    settling = settling.step(0, stiffness=0.2, retention=0.6)
  }
  assert_true(settling.value.abs() < 0.0001 && settling.velocity.abs() < 0.0001)
}

///|
test "a limit clips displacement and does not store excess velocity" {
  let s = @spring.Spring::new(0.9).step(4, stiffness=0.5, retention=0.5, max=1)
  assert_eq(s.value, 1.0)
  assert_true(s.velocity < 0.101)
  assert_eq(s.step(-2, stiffness=0.5, retention=0.5, min=0).value, 0.0)
}
