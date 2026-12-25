///|
/// What of the player's input reaches the game.
pub(all) enum Pass {
  Everything
  /// These keys, and with `pointer` the mouse and touches. No gamepad.
  Only(keys~ : Array[Int32], pointer~ : Bool)
  Nothing
}

///|
/// Keeps input from the game, for example during a cutscene. What was pressed
/// while it could not pass stays away until it is let go. Without that, the
/// press that turned the last page would also make the player jump.
struct InputGate {
  carry : Array[Int32]
  mut keys : Array[Int32]
  mut mouse_buttons : Array[Int32]
  mut touches : Array[Int32]
  mut gamepad_buttons : Array[(Int32, Int32)]
}

///|
/// The keys in `carry` act again at once when they are still down, which is
/// what one expects of the keys for walking.
pub fn InputGate::new(carry~ : Array[Int32] = []) -> InputGate {
  { carry, keys: [], mouse_buttons: [], touches: [], gamepad_buttons: [], }
}

///|
/// Call it once in each update, also while everything passes. The cursor always
/// passes; it is a place and not an action.
pub fn InputGate::filter(
  self : InputGate,
  input : @core.InputSnapshot,
  pass : Pass,
) -> @core.InputSnapshot {
  let everything = pass is Everything
  let pointer = pass is (Everything | Only(pointer=true, ..))
  let key_passes = (key : Int32) => {
    match pass {
      Everything => true
      Only(keys~, ..) => keys.contains(key)
      Nothing => false
    }
  }
  self.keys = input.pressed_keys.filter(key => {
    self.keys.contains(key) || !(key_passes(key) || self.carry.contains(key))
  })
  self.mouse_buttons = input.pressed_mouse_buttons.filter(button => {
    !pointer || self.mouse_buttons.contains(button)
  })
  self.touches = input.touches
    .map(touch => touch.id)
    .filter(id => !pointer || self.touches.contains(id))
  let kept : Array[(Int32, Int32)] = []
  for pad in input.gamepads {
    for button in pad.pressed_buttons {
      if !everything || self.gamepad_buttons.contains((pad.id, button)) {
        kept.push((pad.id, button))
      }
    }
  }
  self.gamepad_buttons = kept
  @core.new_input_snapshot_full(
    input.cursor_x,
    input.cursor_y,
    if pointer {
      input.wheel_x
    } else {
      0.0
    },
    if pointer {
      input.wheel_y
    } else {
      0.0
    },
    input.pressed_keys.filter(key => key_passes(key) && !self.keys.contains(key)),
    input.pressed_mouse_buttons.filter(button => {
      !self.mouse_buttons.contains(button)
    }),
    input.touches.filter(touch => !self.touches.contains(touch.id)),
    input.gamepads.map(pad => {
      @core.new_gamepad_snapshot(
        pad.id,
        if everything {
          pad.axes
        } else {
          pad.axes.map(_ => 0.0)
        },
        pad.pressed_buttons.filter(button => !kept.contains((pad.id, button))),
      )
    }),
  )
}
