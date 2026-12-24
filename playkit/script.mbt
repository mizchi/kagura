///|
/// Drive the real input path from a list of commands, one or more steps each:
///
/// ```text
/// click <id>            press and release the spot with this id
/// at <x> <y>            press and release a point
/// move <x> <y>          move the pointer without pressing
/// hover <id>            move the pointer to a spot
/// drag <id> <id>        press one spot, release over another
/// drag <x> <y> <x> <y>  press a point, release at another
/// key <name>            tap a key: up down left right enter escape space tab
///                       backspace a-z 0-9
/// hold <names> <steps>  hold keys, joined by + when there are several
/// wait <steps>
/// until <steps> <text>  wait until the screen shows this text
/// shot <file>           take a picture of the screen
/// ```
///
/// A step is 1/60 second. A click goes through the same hit test as a player's,
/// so an unreachable or disabled button is reported instead of being pressed.
/// The script ends at the first line that fails: what follows would act on
/// another screen than its writer had in mind.
fn[G : Game] Runner::follow(
  self : Runner[G],
  script : FixedArray[String],
  line : Int32,
) -> Int32 {
  if line >= script.length() {
    self.step()
    return line
  }
  let mut failed = false
  self.obey(script[line], problem => {
    report_script_error("line \{line + 1} (\{script[line]}): \{problem}")
    failed = true
  })
  if failed {
    if wants_only_shots() {
      self.shoot("output/stopped.png")
    }
    return script.length()
  }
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
    ["click", _, ..] => {
      let id = words[1:].join(" ")
      if self.point_at(id, report) {
        self.tap()
      }
    }
    ["at", x, y] => {
      self.move_to(number(x).to_double(), number(y).to_double())
      self.tap()
    }
    ["hover", _, ..] => {
      let id = words[1:].join(" ")
      if self.point_at(id, report) {
        self.step()
      }
    }
    ["drag", x0, y0, x1, y1] if [x0, y0, x1, y1].iter().all(is_number) => {
      let (x0, y0) = (number(x0).to_double(), number(y0).to_double())
      let (x1, y1) = (number(x1).to_double(), number(y1).to_double())
      self.move_to(x0, y0)
      self.press()
      // A pull is read on the way, not only where it ends.
      for i in 1..<=8 {
        let t = i.to_double() / 8.0
        self.move_to(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)
        self.step()
      }
      self.release()
    }
    ["drag", _, _, ..] => {
      let (from, to) = self.two_ids(words)
      if self.point_at(from, report) {
        self.press()
        if self.point_at(to, report) {
          self.step()
        }
        self.release()
      }
    }
    ["press"] => self.press()
    ["release"] => self.release()
    ["move", x, y] => {
      self.move_to(number(x).to_double(), number(y).to_double())
      self.step()
    }
    ["key", name] => self.hold(name, 1, report)
    ["hold", name, steps] => self.hold(name, number(steps), report)
    ["wait", steps] =>
      for _ in 0..<number(steps) {
        self.step()
      }
    ["until", steps, .. text] =>
      self.wait_for(text.join(" "), number(steps), report)
    ["shot", file] => self.shoot(file)
    _ => report("unknown command")
  }
}

///|
/// Step until the screen shows `text`.
fn[G : Game] Runner::wait_for(
  self : Runner[G],
  text : String,
  steps : Int32,
  report : (String) -> Unit,
) -> Unit {
  let shown = () => {
    let canvas = self.current()
    canvas.texts().iter().any(line => line.contains(text)) ||
    canvas.passing.iter().any(line => line.contains(text))
  }
  for _ in 0..<steps {
    if shown() {
      return
    }
    self.step()
  }
  if !shown() {
    report("the screen did not show \{text} within \{steps} steps")
  }
}

///|
/// Render the present screen for the tool that runs the script.
fn[G : Game] Runner::shoot(self : Runner[G], file : String) -> Unit {
  let canvas = self.current()
  let frame = @engine.render_headless_frame(
    update=_ => (),
    draw=ctx => canvas.commands(ctx),
    width=self.width.to_int(),
    height=self.height.to_int(),
    frames=0,
    textures_at=headless_textures,
  )
  publish_shot(
    file,
    @engine.headless_frame_png(frame).unwrap_or([]),
    canvas.ui_snapshot(self.title).to_json(),
  )
}

///|
/// `drag piece 1 cell 4`: ids may have spaces, so the first is as many words as
/// name a spot.
fn[G : Game] Runner::two_ids(
  self : Runner[G],
  words : Array[String],
) -> (String, String) {
  let spots = self.current().spots()
  for i in 2..<words.length() {
    let from = words[1:i].join(" ")
    if spots.any(spot => spot.id == from) {
      return (from, words[i:].join(" "))
    }
  }
  (words[1], words[2:].join(" "))
}

///|
fn is_number(word : String) -> Bool {
  word != "" && word.iter().all(ch => ch is ('0'..<='9'))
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
    let ids = canvas.spots().map(spot => spot.id).join(", ")
    report("no spot \{id}; there are: \{ids}")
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
  names : String,
  steps : Int32,
  report : (String) -> Unit,
) -> Unit {
  let keys : Array[Key] = []
  for name in names.split("+") {
    guard key_from_name(name.to_owned()) is Some(key) else {
      report("no key \{name}")
      return
    }
    keys.push(key)
  }
  self.held = keys
  self.fresh = keys.copy()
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
