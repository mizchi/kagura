///|
extern "js" fn start_press_test() -> Unit =
  #| () => {
  #|   const root = globalThis;
  #|   const target = () => {
  #|     const listeners = [];
  #|     return {
  #|       style: {}, focus() {}, getBoundingClientRect: () => ({ left: 10, top: 20 }),
  #|       addEventListener: (type, fn) => listeners.push([type, fn]),
  #|       emit: (type, event) => { for (const [name, fn] of listeners) if (name === type) fn({ timeStamp: 0, target: null, ...event }); },
  #|     };
  #|   };
  #|   const canvas = target(), doc = target(), win = target();
  #|   doc.querySelector = () => canvas;
  #|   root.__kaguraPressTest = { doc, win, saved: [root.document, root.window, root.__kaguraWebRuntime] };
  #|   root.document = doc; root.window = win; delete root.__kaguraWebRuntime;
  #| }

///|
extern "js" fn end_press_test() -> Unit =
  #| () => {
  #|   const root = globalThis;
  #|   [root.document, root.window, root.__kaguraWebRuntime] = root.__kaguraPressTest.saved;
  #|   delete root.__kaguraPressTest;
  #| }

///|
extern "js" fn send_key(kind : String, code : String) -> Unit =
  #| (kind, code) => globalThis.__kaguraPressTest.win.emit(kind, { code })

///|
extern "js" fn send_mouse(kind : String, at : Double) -> Unit =
  #| (kind, at) => globalThis.__kaguraPressTest.doc.emit(kind, { button: 0, clientX: 15, clientY: 26, timeStamp: at })

///|
/// One finger. `down` is whether it is on the glass after the event.
extern "js" fn send_touch(
  kind : String,
  down : Bool,
  x : Double,
  at : Double,
) -> Unit =
  #| (kind, down, clientX, timeStamp) => {
  #|   const touch = { identifier: 3, clientX, clientY: 26 };
  #|   globalThis.__kaguraPressTest.doc.emit(kind, { touches: down ? [touch] : [], changedTouches: [touch], timeStamp });
  #| }

///|
extern "js" fn send_blur() -> Unit =
  #| () => globalThis.__kaguraPressTest.win.emit("blur", {})

///|
fn next_input() -> @core.InputSnapshot {
  bridge_web_capture_input(true, 0)
}

///|
test "a short press reaches one update" {
  start_press_test()
  let _ = next_input()
  send_key("keydown", "Space")
  send_key("keyup", "Space")
  send_mouse("mousedown", 5000.0)
  send_mouse("mouseup", 5000.0)
  let input = next_input()
  assert_eq(input.pressed_keys, [32])
  assert_eq(input.pressed_mouse_buttons, [0])
  let input = next_input()
  assert_eq(input.pressed_keys, [])
  assert_eq(input.pressed_mouse_buttons, [])
  end_press_test()
}

///|
test "a key that is held is down until it is let go" {
  start_press_test()
  let _ = next_input()
  send_key("keydown", "Space")
  assert_eq(next_input().pressed_keys, [32])
  // Repeats of the keyboard are not new presses.
  send_key("keydown", "Space")
  assert_eq(next_input().pressed_keys, [32])
  // Let go and pressed again before the next update.
  send_key("keyup", "Space")
  send_key("keydown", "Space")
  assert_eq(next_input().pressed_keys, [])
  assert_eq(next_input().pressed_keys, [32])
  send_key("keyup", "Space")
  assert_eq(next_input().pressed_keys, [])
  end_press_test()
}

///|
test "a tap reaches one update, and the click the browser adds does not" {
  start_press_test()
  let _ = next_input()
  let places = (input : @core.InputSnapshot) => {
    input.touches.map(touch => (touch.id, touch.x, touch.y))
  }
  send_touch("touchstart", true, 30.0, 100.0)
  send_touch("touchend", false, 30.0, 105.0)
  send_mouse("mousedown", 110.0)
  send_mouse("mouseup", 110.0)
  let input = next_input()
  assert_eq(places(input), [(3, 20.0, 6.0)])
  assert_eq(input.pressed_mouse_buttons, [])
  assert_eq(places(next_input()), [])
  // A finger that stays is where it is now. The next tap has a place of its own.
  send_touch("touchstart", true, 40.0, 200.0)
  send_touch("touchmove", true, 50.0, 205.0)
  assert_eq(places(next_input()), [(3, 40.0, 6.0)])
  send_touch("touchend", false, 50.0, 210.0)
  send_touch("touchstart", true, 70.0, 215.0)
  send_touch("touchend", false, 70.0, 216.0)
  assert_eq(places(next_input()), [])
  assert_eq(places(next_input()), [(3, 60.0, 6.0)])
  assert_eq(places(next_input()), [])
  // What the system took over, for example to scroll, was no tap.
  send_touch("touchstart", true, 30.0, 300.0)
  send_touch("touchcancel", false, 30.0, 305.0)
  assert_eq(places(next_input()), [])
  end_press_test()
}

///|
test "what was pressed when the page lost the focus is forgotten" {
  start_press_test()
  let _ = next_input()
  send_key("keydown", "Space")
  send_mouse("mousedown", 5000.0)
  send_touch("touchstart", true, 30.0, 5000.0)
  send_blur()
  let input = next_input()
  assert_eq(input.pressed_keys, [])
  assert_eq(input.pressed_mouse_buttons, [])
  assert_eq(input.touches.length(), 0)
  end_press_test()
}
