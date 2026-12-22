///|
test "contact is inclusive, active end and recovery end are exclusive" {
  let m = @action_timing.Timing::new(contact=4, active=3, end=14, cancel_from=9)
  assert_true(m.phase(3) == Startup)
  assert_true(m.phase(4) == Active && m.phase(6) == Active)
  assert_true(m.phase(7) == Recovery && m.phase(13) == Recovery)
  assert_true(m.phase(14) == Done)
  assert_false(m.can_cancel(8))
  assert_true(m.can_cancel(9) && m.can_cancel(13))
  assert_false(m.can_cancel(14))
}

///|
test "one-shot contacts and actions without an active phase" {
  let one = @action_timing.Timing::new(contact=1, end=10)
  assert_true(one.phase(1) == Active && one.phase(2) == Recovery)
  assert_false(one.can_cancel(9))
  let empty = @action_timing.Timing::new(contact=0, active=0, end=8)
  assert_true(empty.phase(0) == Recovery)
  let short = @action_timing.Timing::new(contact=1, active=5, end=2)
  assert_true(short.phase(1) == Active && short.phase(2) == Done)
}

///|
test "latest input wins and stays available for exactly the requested updates" {
  let b = @action_timing.Buffer::new()
  b.offer("a", ticks=8)
  b.offer("b", ticks=2)
  b.advance()
  assert_eq(b.pending, Some("b"))
  assert_eq(b.take(), Some("b"))
  assert_eq(b.take(), None)
  b.offer("c", ticks=2)
  b.advance()
  b.advance()
  assert_eq(b.take(), None)
  b.offer("d", ticks=0)
  assert_eq(b.pending, None)
}
