///|
fn keys(codes : Array[Int32]) -> @core.InputSnapshot {
  @core.new_input_snapshot(3.0, 4.0, 0.0, 1.0, codes)
}

///|
test "a key that was down behind the gate acts only after it was let go" {
  let gate = InputGate::new(carry=[87])
  let pass = (codes : Array[Int32], pass : Pass) => {
    gate.filter(keys(codes), pass).pressed_keys
  }
  assert_eq(pass([70, 87], Everything), [70, 87])
  assert_eq(pass([70, 87], Nothing), [])
  // 87 is carried on, as for walking.
  assert_eq(pass([70, 87], Everything), [87])
  assert_eq(pass([], Everything), [])
  assert_eq(pass([70], Everything), [70])
}

///|
test "some keys pass while others do not" {
  let gate = InputGate::new()
  let only = Pass::Only(keys=[81], pointer=false)
  assert_eq(gate.filter(keys([70, 81]), only).pressed_keys, [81])
  assert_eq(gate.filter(keys([70, 81]), Everything).pressed_keys, [81])
}

///|
test "the pointer, touches and gamepads wait to be let go as well" {
  let full = @core.new_input_snapshot_full(
    3.0,
    4.0,
    0.0,
    1.0,
    [],
    [0],
    [@core.new_touch_point(7, 1.0, 2.0)],
    [@core.new_gamepad_snapshot(0, [0.5], [1])],
  )
  let empty = @core.new_input_snapshot_full(3.0, 4.0, 0.0, 0.0, [], [], [], [
    @core.new_gamepad_snapshot(0, [0.0], []),
  ])
  let gate = InputGate::new()
  let read = (input : @core.InputSnapshot, pass : Pass) => {
    let seen = gate.filter(input, pass)
    assert_eq((seen.cursor_x, seen.cursor_y), (3.0, 4.0))
    let pad = seen.gamepads[0]
    (
      seen.pressed_mouse_buttons.length() + seen.touches.length(),
      seen.wheel_y,
      pad.axes[0],
      pad.pressed_buttons.length(),
    )
  }
  assert_eq(read(full, Nothing), (0, 0.0, 0.0, 0))
  // A stick, like the keys for walking, acts at once.
  assert_eq(read(full, Everything), (0, 1.0, 0.5, 0))
  assert_eq(read(empty, Everything), (0, 0.0, 0.0, 0))
  assert_eq(read(full, Everything), (2, 1.0, 0.5, 1))
  assert_eq(read(full, Only(keys=[], pointer=true)), (2, 1.0, 0.0, 0))
}
