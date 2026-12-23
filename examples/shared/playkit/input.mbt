///|
/// A key named the same on the web and on the desktop.
#derive(Eq, Hash, Debug)
pub(all) enum Key {
  Up
  Down
  Left
  Right
  Enter
  Escape
  Space
  Tab
  Backspace
  /// An uppercase letter or a digit.
  Char(Char)
}

///|
fn key_from_code(code : Int32) -> Key? {
  match code {
    38 | 265 => Some(Up)
    40 | 264 => Some(Down)
    37 | 263 => Some(Left)
    39 | 262 => Some(Right)
    13 | 257 | 335 => Some(Enter)
    27 | 256 => Some(Escape)
    32 => Some(Space)
    9 | 258 => Some(Tab)
    8 | 259 => Some(Backspace)
    48..<=57 | 65..<=90 => Some(Char(code.unsafe_to_char()))
    _ => None
  }
}

///|
/// Standard-mapping gamepad buttons drive the same keys.
fn key_from_gamepad(button : Int32) -> Key? {
  match button {
    0 => Some(Enter)
    1 => Some(Escape)
    2 => Some(Space)
    3 => Some(Tab)
    12 => Some(Up)
    13 => Some(Down)
    14 => Some(Left)
    15 => Some(Right)
    _ => None
  }
}

///|
fn held_keys(input : @core.InputSnapshot) -> Array[Key] {
  let keys : Array[Key] = []
  fn add(key : Key?) {
    if key is Some(key) && !keys.contains(key) {
      keys.push(key)
    }
  }
  for code in input.pressed_keys {
    add(key_from_code(code))
  }
  for pad in input.gamepads {
    for button in pad.pressed_buttons {
      add(key_from_gamepad(button))
    }
  }
  keys
}

///|
/// Input for one 60 Hz step.
pub(all) struct Frame {
  tick : Int32
  /// Pointer in logical pixels; (-1, -1) before it first moves.
  x : Double
  y : Double
  down : Bool
  pressed : Bool
  released : Bool
  /// Spot under the pointer, disabled ones included. "" for none.
  hover : String
  /// Enabled spot pressed on this step, by pointer, hotkey or focused Enter.
  click : String
  /// Spot under the pointer when it was released: where a drag was dropped.
  drop : String
  /// Right click, or Escape.
  cancel : Bool
  keys : Array[Key]
  held : Array[Key]
  /// Pressed now, or auto-repeating while held.
  repeats : Array[Key]
}

///|
/// Went down on this step.
pub fn Frame::key(self : Frame, key : Key) -> Bool {
  self.keys.contains(key)
}

///|
pub fn Frame::is_held(self : Frame, key : Key) -> Bool {
  self.held.contains(key)
}

///|
pub fn Frame::repeat(self : Frame, key : Key) -> Bool {
  self.repeats.contains(key)
}

///|
/// Arrow keys or WASD as a unit step, for grid movement with auto-repeat.
pub fn Frame::step_direction(self : Frame) -> (Int32, Int32)? {
  if self.repeat(Left) || self.repeat(Char('A')) {
    Some((-1, 0))
  } else if self.repeat(Right) || self.repeat(Char('D')) {
    Some((1, 0))
  } else if self.repeat(Up) || self.repeat(Char('W')) {
    Some((0, -1))
  } else if self.repeat(Down) || self.repeat(Char('S')) {
    Some((0, 1))
  } else {
    None
  }
}

///|
/// A frame with no input, for tests.
pub fn Frame::idle(tick~ : Int32 = 0) -> Frame {
  {
    tick,
    x: -1.0,
    y: -1.0,
    down: false,
    pressed: false,
    released: false,
    hover: "",
    click: "",
    drop: "",
    cancel: false,
    keys: [],
    held: [],
    repeats: [],
  }
}

///|
/// A frame that presses one spot, for tests.
pub fn Frame::clicking(id : String) -> Frame {
  { ..Frame::idle(), click: id, hover: id, pressed: true, down: true, }
}

///|
/// A frame that presses one key, for tests.
pub fn Frame::typing(key : Key) -> Frame {
  { ..Frame::idle(), keys: [key], held: [key], repeats: [key], }
}
