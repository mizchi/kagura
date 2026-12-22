///|
test "restore an intermediate checkpoint without completing another step" {
  let track = @tutorial.Track::new(
    [
      @tutorial.Step(10, "a"),
      @tutorial.Step(20, "b"),
      @tutorial.Substep(21, "b.1"),
      @tutorial.Step(30, "c"),
    ],
    complete=(40, "done"),
  ).unwrap()
  assert_eq(track.start(), 10)
  assert_eq(track.total, 3)
  assert_eq(track.next(10), Some(20))
  assert_eq(track.next(20), Some(21))
  assert_eq(track.checkpoint(21), Some("b.1"))
  let stage = track.restore("b.1").unwrap()
  assert_eq(track.step_number(stage), Some(2))
  assert_true(track.reached(stage, 20))
  assert_false(track.reached(stage, 30))
  assert_eq(track.next(stage), Some(30))
  let done = track.next(30).unwrap()
  assert_eq(track.restore("done"), Some(done))
  assert_true(track.reached(done, 30))
  assert_eq(track.step_number(done), None)
  assert_eq(track.next(done), None)
  assert_eq(track.restore("unknown"), None)
  assert_eq(track.next(999), None)
  assert_false(track.reached(999, 10))
  assert_false(track.reached(10, 999))
}

///|
test "checkpoint IDs survive reordering and the definition owns its data" {
  let stages = [@tutorial.Step("red", "r"), @tutorial.Step("blue", "b")]
  let track = @tutorial.Track::new(stages, complete=("end", "e")).unwrap()
  let saved = track.checkpoint("blue").unwrap()
  let first = stages[0]
  stages[0] = stages[1]
  stages[1] = first
  let reordered = @tutorial.Track::new(stages, complete=("end", "e")).unwrap()
  assert_eq(track.start(), "red")
  assert_eq(reordered.step_number(reordered.restore(saved).unwrap()), Some(1))
}

///|
test "reject ambiguous or unreachable checkpoints" {
  for
    stages in [
      [],
      [@tutorial.Substep(1, "one")],
      [@tutorial.Step(1, "")],
      [@tutorial.Step(1, "one"), @tutorial.Step(2, "one")],
      [@tutorial.Step(1, "one"), @tutorial.Substep(1, "other")],
      [@tutorial.Step(3, "one")],
      [@tutorial.Step(1, "end")],
    ] {
    assert_true(@tutorial.Track::new(stages, complete=(3, "end")) is None)
  }
}
