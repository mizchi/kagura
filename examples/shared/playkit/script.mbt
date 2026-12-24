///|
/// Drive the real input path from a list of commands, one or more steps each:
///
/// ```text
/// click <id>     press and release the spot with this id
/// at <x> <y>     press and release a point
/// drag <id> <id> press one spot, release over another
/// hover <id>     move the pointer there
/// key <name>     tap a key: up down left right enter escape space tab a-z 0-9
/// hold <name> <steps>
/// wait <steps>
/// ```
///
/// A click goes through the same hit test as a player's, so an unreachable or
/// disabled button is reported instead of being pressed.
fn[G : Game] Runner::follow(
  self : Runner[G],
  script : FixedArray[String],
  line : Int32,
) -> Int32 {
  if line >= script.length() {
    self.step()
    return line
  }
  let words = script[line]
    .split(" ")
    .map(word => word.to_owned())
    .filter(word => word != "")
    .to_array()
  fn number(index : Int32, fallback : Int32) -> Int32 {
    if index >= words.length() {
      return fallback
    }
    let mut value = 0
    for ch in words[index] {
      if ch is ('0'..<='9') {
        value = value * 10 + (ch.to_int() - '0')
      }
    }
    value
  }

  fn point(id : String) -> (Double, Double)? {
    let canvas = self.current()
    for spot in canvas.spots() {
      if spot.id == id {
        let (x, y) = (spot.x + spot.w / 2.0, spot.y + spot.h / 2.0)
        if !spot.enabled {
          report_script_error("line \{line + 1}: \{id} is disabled")
        } else if canvas.spot_at(x, y) is Some(top) && top.id != id {
          report_script_error("line \{line + 1}: \{id} is covered by \{top.id}")
        }
        return Some((x, y))
      }
    }
    report_script_error("line \{line + 1}: no spot \{id}")
    None
  }

  fn tap(x : Double, y : Double) {
    self.x = x
    self.y = y
    self.pressed = true
    self.down = true
    self.step()
    self.released = true
    self.down = false
    self.step()
  }

  fn hold(key : Key, steps : Int32) {
    self.held = [key]
    self.fresh = [key]
    for _ in 0..<steps {
      self.step()
    }
    self.held = []
    self.step()
  }

  match words {
    ["click", id] => if point(id) is Some((x, y)) { tap(x, y) }
    ["at", _, _] => tap(number(1, 0).to_double(), number(2, 0).to_double())
    ["hover", id] =>
      if point(id) is Some((x, y)) {
        self.x = x
        self.y = y
        self.step()
      }
    ["drag", from, to] =>
      if point(from) is Some((x, y)) {
        self.x = x
        self.y = y
        self.pressed = true
        self.down = true
        self.step()
        if point(to) is Some((x, y)) {
          self.x = x
          self.y = y
        }
        self.step()
        self.released = true
        self.down = false
        self.step()
      }
    ["key", name] | ["hold", name, _] =>
      match key_from_name(name) {
        Some(key) => hold(key, number(2, 1))
        None => report_script_error("line \{line + 1}: no key \{name}")
      }
    ["wait", _] =>
      for _ in 0..<number(1, 1) {
        self.step()
      }
    _ => report_script_error("line \{line + 1}: cannot read \{script[line]}")
  }
  line + 1
}

///|
fn key_from_name(name : String) -> Key? {
  match name {
    "up" => Some(Up)
    "down" => Some(Down)
    "left" => Some(Left)
    "right" => Some(Right)
    "enter" => Some(Enter)
    "escape" => Some(Escape)
    "space" => Some(Space)
    "tab" => Some(Tab)
    "backspace" => Some(Backspace)
    _ =>
      if name.length() == 1 {
        key_from_code(name.to_upper().code_unit_at(0).to_int())
      } else {
        None
      }
  }
}
