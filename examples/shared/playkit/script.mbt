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
  self.obey(script[line], problem => {
    report_script_error("line \{line + 1}: \{problem}")
  })
  line + 1
}

///|
fn[G : Game] Runner::obey(
  self : Runner[G],
  line : String,
  report : (String) -> Unit,
) -> Unit {
  let words = line
    .split(" ")
    .map(word => word.to_owned())
    .filter(word => word != "")
    .to_array()
  match words {
    ["click", id] => if self.point_at(id, report) { self.tap() }
    ["at", x, y] => {
      self.move_to(number(x).to_double(), number(y).to_double())
      self.tap()
    }
    ["hover", id] => if self.point_at(id, report) { self.step() }
    ["drag", from, to] =>
      if self.point_at(from, report) {
        self.press()
        self.point_at(to, report) |> ignore
        self.step()
        self.release()
      }
    ["key", name] => self.hold(name, 1, report)
    ["hold", name, steps] => self.hold(name, number(steps), report)
    ["wait", steps] =>
      for _ in 0..<number(steps) {
        self.step()
      }
    _ => report("cannot read \{line}")
  }
}

///|
/// The digits of a word as a number.
fn number(word : String) -> Int32 {
  word
  .iter()
  .filter(ch => ch is ('0'..<='9'))
  .fold(init=0, (value, ch) => value * 10 + (ch.to_int() - '0'))
}

///|
fn[G] Runner::move_to(self : Runner[G], x : Double, y : Double) -> Unit {
  self.x = x
  self.y = y
}

///|
/// Move the pointer to the middle of a spot, and report one that would not
/// answer there. Returns whether there is such a spot.
fn[G : Game] Runner::point_at(
  self : Runner[G],
  id : String,
  report : (String) -> Unit,
) -> Bool {
  let canvas = self.current()
  guard canvas.spots().iter().find_first(spot => spot.id == id) is Some(spot) else {
    report("no spot \{id}")
    return false
  }
  let (x, y) = (spot.x + spot.w / 2.0, spot.y + spot.h / 2.0)
  if !spot.enabled {
    report("\{id} is disabled")
  } else if canvas.spot_at(x, y) is Some(top) && top.id != id {
    report("\{id} is covered by \{top.id}")
  }
  self.move_to(x, y)
  true
}

///|
fn[G : Game] Runner::press(self : Runner[G]) -> Unit {
  self.pressed = true
  self.down = true
  self.step()
}

///|
fn[G : Game] Runner::release(self : Runner[G]) -> Unit {
  self.released = true
  self.down = false
  self.step()
}

///|
fn[G : Game] Runner::tap(self : Runner[G]) -> Unit {
  self.press()
  self.release()
}

///|
fn[G : Game] Runner::hold(
  self : Runner[G],
  name : String,
  steps : Int32,
  report : (String) -> Unit,
) -> Unit {
  guard key_from_name(name) is Some(key) else {
    report("no key \{name}")
    return
  }
  self.held = [key]
  self.fresh = [key]
  for _ in 0..<steps {
    self.step()
  }
  self.held = []
  self.step()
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
