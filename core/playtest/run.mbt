///|
/// One game being played. The host owns the clock of the outside world, this
/// owns what happens on every tick: it hands out one input at a time and the
/// host steps the game with it.
struct Playtest {
  width : Double
  height : Double
  mut x : Double
  mut y : Double
  mut down : Bool
  mut keys : Array[Int32]
  /// What to run again to get here from tick 0.
  history : Array[String]
  // The act in progress.
  mut lines : Array[String]
  mut next_line : Int32
  mut ops : Array[Op]
  mut line_ticks : Int32
  mut problem : Problem?
  mut notes : Array[String]
  mut boards : Array[Board]
  mut before : Map[String, String]
}

///|
/// Why a script stopped.
pub(all) struct Problem {
  /// Counted from 1.
  line : Int32
  text : String
  message : String
}

///|
/// What a player's hand does in one tick.
pub(all) struct Input {
  /// In the pixels the game reads its cursor in; (-1, -1) before it first moves.
  x : Double
  y : Double
  down : Bool
  /// DOM key codes.
  keys : Array[Int32]
}

///|
/// The input step that `__kaguraHeadlessSession.step` takes.
pub fn Input::to_json(self : Input) -> Json {
  let buttons : Array[Json] = if self.down { [0.0] } else { [] }
  {
    "cursor_x": self.x,
    "cursor_y": self.y,
    "keys": self.keys.map(code => Json::number(code.to_double())),
    "mouse_buttons": buttons,
    "gamepads": Json::array([]),
  }
}

///|
/// What a script may do besides playing. Both answer "" or why not.
pub(all) struct Hands {
  /// Change a field: subject, field, value.
  edit : (String, String, Double) -> String
  /// Keep a picture of this moment under a file name.
  shoot : (String) -> String
}

///|
pub fn Playtest::new(width : Double, height : Double) -> Playtest {
  {
    width,
    height,
    x: -1.0,
    y: -1.0,
    down: false,
    keys: [],
    history: [],
    lines: [],
    next_line: 0,
    ops: [],
    line_ticks: 0,
    problem: None,
    notes: [],
    boards: [],
    before: Map([]),
  }
}

///|
/// Take a script. Every line is read first, so a typo in the last one does not
/// leave the game halfway. `world` is what `report` compares the end with; a
/// host that never asks for changes leaves it out.
pub fn Playtest::begin(
  self : Playtest,
  lines : Array[String],
  world? : World,
) -> Unit {
  self.lines = lines
  self.next_line = 0
  self.ops = []
  self.line_ticks = 0
  self.problem = None
  self.notes = []
  self.boards = []
  self.before = match world {
    Some(world) => flatten(world)
    None => Map([])
  }
  for index, line in lines {
    (parse_line(line) |> ignore) catch {
      ScriptError(message) => {
        self.problem = Some({ line: index + 1, text: line, message, })
        self.lines = []
        return
      }
    }
  }
}

///|
/// Whether the current line is not itself for a replay: a picture does nothing to
/// the game, and what a storyboard did is in the history already.
fn Playtest::pictures(self : Playtest) -> Bool {
  let words = split_words(self.current_line()) catch { _ => [] }
  words is [{ text: "shot" | "storyboard", .. }, ..]
}

///|
/// The line being run is `next_line - 1` once it has started.
fn Playtest::current_line(self : Playtest) -> String {
  self.lines.get(self.next_line - 1).unwrap_or("")
}

///|
/// The input for the next tick, or None once the script is finished or stopped.
pub fn Playtest::advance(
  self : Playtest,
  world : World,
  hands : Hands,
) -> Input? {
  for ;; {
    guard self.ops.get(0) is Some(op) else {
      if self.next_line > 0 && self.problem is None && !self.pictures() {
        self.history.push(self.current_line())
      }
      if self.problem is Some(_) || self.next_line >= self.lines.length() {
        // Asked again after the end, there is nothing left to record.
        self.lines = []
        self.next_line = 0
        return None
      }
      self.next_line += 1
      self.line_ticks = 0
      self.ops = parse_line(self.current_line()) catch { _ => [] }
      if self.ops is [Storyboard(board)] {
        self.boards.push(board)
      }
      continue
    }
    match op {
      Tick(count) => {
        if count <= 1 {
          self.ops.remove(0) |> ignore
        } else {
          self.ops[0] = Tick(count - 1)
        }
        return Some(self.input())
      }
      Until(condition, count) =>
        if condition.holds(world) {
          self.ops.remove(0) |> ignore
        } else if count <= 0 {
          self.stop(
            "still not true after \{self.line_ticks} ticks: \{condition.explain(world)}",
          )
        } else {
          self.ops[0] = Until(condition, count - 1)
          return Some(self.input())
        }
      Expect(condition) =>
        if condition.holds(world) {
          self.ops.remove(0) |> ignore
        } else {
          self.stop(condition.explain(world))
        }
      Point(target) =>
        match self.locate(target, world) {
          Ok((x, y)) => {
            self.x = x
            self.y = y
            self.ops.remove(0) |> ignore
          }
          Err(message) => self.stop(message)
        }
      Button(down) => {
        self.down = down
        self.ops.remove(0) |> ignore
      }
      Keys(codes) => {
        self.keys = codes
        self.ops.remove(0) |> ignore
      }
      Set(subject, field, value) => {
        let error = (hands.edit)(subject, field, value)
        if error == "" {
          self.ops.remove(0) |> ignore
          // What was read before the edit is out of date.
          world.sources.clear()
        } else {
          self.stop(error)
        }
      }
      Storyboard(board) =>
        match board.take(world, hands.shoot) {
          Another => {
            self.keys = board.keys()
            return Some(self.input())
          }
          Over => {
            self.keys = []
            self.history.append(board.replay())
            self.ops.remove(0) |> ignore
          }
          Failed(message) => self.stop(message)
        }
      Shot(file) => {
        let error = (hands.shoot)(file)
        if error == "" {
          self.ops.remove(0) |> ignore
        } else {
          self.stop(error)
        }
      }
    }
  }
}

///|
/// Give up on this line and the ones after it. What it already did to the game
/// goes into the history in other words, so a replay still ends up here.
pub fn Playtest::stop(self : Playtest, message : String) -> Unit {
  let line = self.current_line()
  self.problem = Some({ line: self.next_line, text: line, message, })
  let op = self.ops.get(0)
  self.ops = []
  guard self.line_ticks > 0 else { return }
  if op is Some(Storyboard(board)) {
    self.history.append(board.replay())
    if board.held {
      self.ops = [Keys([]), Tick(1)]
    }
    return
  }
  let words = split_words(line) catch { _ => [] }
  match words {
    [{ text: "drag", .. }, from, ..] => {
      // The second target was not there: let go where the drag started.
      self.history.push("press \{quote_word(from.text)}")
      self.history.push("release")
      self.ops = [Button(false), Tick(1)]
    }
    _ => self.history.push("wait \{self.line_ticks}")
  }
}

///|
/// The game threw. The line is kept: it is how to reproduce the crash.
pub fn Playtest::crash(self : Playtest, message : String) -> Unit {
  if self.next_line > 0 {
    self.history.push(self.current_line())
  }
  self.problem = Some({
    line: self.next_line,
    text: self.current_line(),
    message,
  })
  self.ops = []
  self.lines = []
  self.next_line = 0
}

///|
fn Playtest::input(self : Playtest) -> Input {
  self.line_ticks += 1
  { x: self.x, y: self.y, down: self.down, keys: self.keys, }
}

///|
/// Why the last script stopped, or None when it was played to its end.
pub fn Playtest::problem(self : Playtest) -> Problem? {
  self.problem
}

///|
/// What looked wrong without stopping the last script, such as a press on a
/// disabled button.
pub fn Playtest::notes(self : Playtest) -> Array[String] {
  self.notes.copy()
}

///|
/// The lines that lead here from the start of the game.
pub fn Playtest::history(self : Playtest) -> Array[String] {
  self.history.copy()
}

///|
/// Where to press, in the pixels the game reads its cursor in.
fn Playtest::locate(
  self : Playtest,
  target : Target,
  world : World,
) -> Result[(Double, Double), String] {
  let name = match target {
    At(x, y) => {
      if x < 0.0 || y < 0.0 || x >= self.width || y >= self.height {
        self.note(
          "\{x},\{y} is outside the \{self.width}x\{self.height} screen",
        )
      }
      return Ok((x, y))
    }
    Node(name) => name
  }
  if world.source("ui") is None {
    return Err(unpublished("ui"))
  }
  let nodes = world.nodes("ui")
  let shown = nodes.filter(node => flag_field(node, "visible", true))
  let by_name = shown.filter(node => {
    text_field(node, "id") == name || text_field(node, "path") == name
  })
  let node = if by_name.get(0) is Some(node) {
    node
  } else {
    let by_text = shown.filter(node => text_field(node, "text") == name)
    match by_text {
      [node] => node
      [] => {
        let hidden = nodes.iter().any(node => text_field(node, "id") == name)
        // Buttons first, then board cells and the like, then plain text.
        let targets = shown.filter(is_control) +
          shown.filter(node => answers_pointer(node) && !is_control(node))
        let names = (if targets.is_empty() { shown } else { targets }).map(node => {
          text_field(node, "id")
        })
        return Err(
          if hidden {
            "\{name} is not visible now. Visible: \{listing(names)}"
          } else {
            "no UI node with the id or text \"\{name}\". There is: \{listing(names)}"
          },
        )
      }
      many =>
        return Err(
          "\{many.length()} nodes say \"\{name}\". Use an id: \{listing(many.map(node => text_field(node, "id")))}",
        )
    }
  }
  let area = visible_area(node)
  if area.w <= 0.0 || area.h <= 0.0 {
    return Err("\{name} has no visible area to press")
  }
  let (x, y) = (area.x + area.w / 2.0, area.y + area.h / 2.0)
  self.warn_about(node, name, x, y, shown)
  let screen = world.lookup_screen()
  Ok((x * self.width / screen.0, y * self.height / screen.1))
}

///|
/// Size the UI snapshot measures in. Usually the viewport itself.
fn World::lookup_screen(self : World) -> (Double, Double) {
  match self.source("ui") {
    Some({ "screen": screen, .. }) => {
      let (w, h) = (
        number_field(screen, "width"),
        number_field(screen, "height"),
      )
      if w > 0.0 && h > 0.0 {
        return (w, h)
      }
    }
    _ => ()
  }
  match self.source("viewport") {
    Some([Number(w, ..), Number(h, ..)]) => (w, h)
    _ => (1.0, 1.0)
  }
}

///|
/// Notes do not stop the script: only the game knows what a press does.
fn Playtest::warn_about(
  self : Playtest,
  node : Json,
  name : String,
  x : Double,
  y : Double,
  shown : Array[Json],
) -> Unit {
  if looks_disabled(node) {
    self.note("\{name} looks disabled")
  }
  let mut top = node
  for other in shown {
    if has_field(other, "hit") {
      let area = visible_area(other)
      if x >= area.x &&
        x < area.x + area.w &&
        y >= area.y &&
        y < area.y + area.h &&
        number_field(other, "z") > number_field(top, "z") {
        top = other
      }
    }
  }
  let inside = text_field(top, "path").has_prefix(text_field(node, "path"))
  if !inside {
    self.note("\{name} is covered by \{text_field(top, "id")}")
  }
}

///|
fn Playtest::note(self : Playtest, text : String) -> Unit {
  if !self.notes.contains(text) {
    self.notes.push(text)
  }
}

///|
priv struct Area {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
fn has_field(json : Json, name : String) -> Bool {
  json is Object(fields) && fields.contains(name)
}

///|
fn area_of(json : Json) -> Area {
  {
    x: number_field(json, "left"),
    y: number_field(json, "top"),
    w: number_field(json, "width"),
    h: number_field(json, "height"),
  }
}

///|
/// The part of a node that takes a press: its hit box, inside its clip.
fn visible_area(node : Json) -> Area {
  let area = match node {
    { "hit": hit, .. } => area_of(hit)
    _ => area_of(node)
  }
  match node {
    { "clip": Object(_) as clip, .. } => {
      let clip = area_of(clip)
      let x = area.x.max(clip.x)
      let y = area.y.max(clip.y)
      {
        x,
        y,
        w: (area.x + area.w).min(clip.x + clip.w) - x,
        h: (area.y + area.h).min(clip.y + clip.h) - y,
      }
    }
    _ => area
  }
}

///|
fn is_control(node : Json) -> Bool {
  flag_field(node, "focusable", false) || text_field(node, "role") == "button"
}

///|
/// A board cell answers the pointer without being a control.
fn answers_pointer(node : Json) -> Bool {
  node is { "hit": Object(_), .. }
}

///|
fn looks_disabled(node : Json) -> Bool {
  text_field(node, "role") == "button" && !flag_field(node, "focusable", true)
}
