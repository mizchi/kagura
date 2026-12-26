///|
/// A playtest script: one command per line.
priv suberror ScriptError {
  ScriptError(String)
}

///|
priv struct Word {
  text : String
  /// Written in double quotes, so `"true"` stays a string.
  quoted : Bool
}

///|
priv enum Target {
  At(Double, Double)
  /// ID, path or text of a node in the UI snapshot.
  Node(String)
}

///|
priv enum Op {
  Point(Target)
  Button(Bool)
  Keys(Array[Int32])
  Tick(Int32)
  /// Step until the condition holds, at most this many ticks.
  Until(Condition, Int32)
  Expect(Condition)
  Set(String, String, Double)
  /// Hand the picture at this moment to the host, under this file name.
  Shot(String)
  /// Play the scene to its end, with a picture of every shot and line.
  Storyboard(Board)
}

///|
/// Ten minutes of play. A longer wait is more likely a typo, and one line has to
/// finish before the caller hears back.
let max_ticks : Int32 = 36000

///|
/// Every line a script can have, for a person or a model to read.
pub let grammar : String =
  #|click <target>            press and release a UI node or a point
  #|hover <target>            move the pointer there
  #|press <target> / release  hold the pointer button across other lines
  #|drag <target> <target>    press the first, release over the second
  #|key <name>                tap a key: left up space enter escape a 1 f1, or shift+a
  #|hold <name> <ticks>       keep a key down
  #|wait <ticks>              60 ticks are one second
  #|until <condition> [within <ticks>]   step until it holds (default 600)
  #|expect <condition>        stop here unless it holds
  #|set <subject> <field> <number>       change a field the game lets tools edit
  #|shot <file.png>           take a picture here
  #|storyboard <folder> [beside <folder>]  play the scene that begins now or soon to its end, turning its pages,
  #|                          with a picture of every shot and line; beside shows an earlier storyboard next to it
  #|<target>: a UI node's id or text, or x,y in pixels. Quote text with spaces: click "New game"
  #|<condition>: ui <id> [field] | state <path> | scene <path> [field] | field <subject> <name> | screen | tick
  #|  followed by exists, missing, or == != < <= > >= contains and a value.
  #|  Examples: ui gameover exists; ui score text contains 10; state player.hp > 0; scene arena/player position.1 < 2
  #|  screen is all the text on it: until screen contains "You win" within 1200

///|
fn split_words(line : String) -> Array[Word] raise ScriptError {
  let words : Array[Word] = []
  let buffer = StringBuilder()
  let mut started = false
  let mut quoted = false
  let mut inside = false
  for ch in line {
    if ch == '"' {
      inside = !inside
      started = true
      quoted = true
    } else if (ch == ' ' || ch == '\t') && !inside {
      if started {
        words.push({ text: buffer.to_string(), quoted, })
        buffer.reset()
        started = false
        quoted = false
      }
    } else {
      buffer.write_char(ch)
      started = true
    }
  }
  if inside {
    raise ScriptError("a double quote is not closed")
  }
  if started {
    words.push({ text: buffer.to_string(), quoted, })
  }
  words
}

///|
/// The inverse of `split_words` for one word.
pub fn quote_word(text : String) -> String {
  if text == "" || text.contains(" ") || text.contains("\t") {
    "\"\{text}\""
  } else {
    text
  }
}

///|
fn number_word(text : String) -> Double? {
  let value = @string.parse_double(text) catch { _ => return None }
  if value.is_nan() || value.is_inf() {
    None
  } else {
    Some(value)
  }
}

///|
fn parse_point(text : String) -> Target? {
  match text.split(",").map(part => part.to_owned()).to_array() {
    [x, y] =>
      match (number_word(x), number_word(y)) {
        (Some(x), Some(y)) => Some(At(x, y))
        _ => None
      }
    _ => None
  }
}

///|
fn parse_target(word : Word) -> Target {
  if word.quoted {
    return Node(word.text)
  }
  parse_point(word.text).unwrap_or(Node(word.text))
}

///|
/// `click card 3` and `click "card 3"` are the same when nothing follows the
/// target.
fn parse_last_target(words : ArrayView[Word]) -> Target {
  match words {
    [word] => parse_target(word)
    _ => Node(words.map(word => word.text).join(" "))
  }
}

///|
fn parse_ticks(word : Word) -> Int32 raise ScriptError {
  let count = @string.parse_int(word.text) catch { _ => 0 }
  if count < 1 || count > max_ticks {
    raise ScriptError(
      "\{word.text} is not a number of ticks from 1 to \{max_ticks}",
    )
  }
  count
}

///|
/// DOM key codes, which is what a web build puts in `pressed_keys`.
fn key_code(name : String) -> Int32? {
  let lower = name.to_lower()
  match lower {
    "backspace" => Some(8)
    "tab" => Some(9)
    "enter" | "return" => Some(13)
    "shift" => Some(16)
    "ctrl" | "control" => Some(17)
    "alt" => Some(18)
    "escape" | "esc" => Some(27)
    "space" => Some(32)
    "pageup" => Some(33)
    "pagedown" => Some(34)
    "end" => Some(35)
    "home" => Some(36)
    "left" => Some(37)
    "up" => Some(38)
    "right" => Some(39)
    "down" => Some(40)
    "delete" => Some(46)
    "comma" => Some(188)
    "minus" => Some(189)
    "period" => Some(190)
    "slash" => Some(191)
    _ =>
      if lower.length() == 1 {
        let code = name.to_upper().code_unit_at(0).to_int()
        if (code >= 48 && code <= 57) || (code >= 65 && code <= 90) {
          Some(code)
        } else {
          None
        }
      } else if lower.has_prefix("f") {
        let number = @string.parse_int(lower[1:].to_owned()) catch { _ => 0 }
        if number >= 1 && number <= 12 {
          Some(111 + number)
        } else {
          None
        }
      } else {
        None
      }
  }
}

///|
fn parse_keys(word : Word) -> Array[Int32] raise ScriptError {
  let codes : Array[Int32] = []
  for part in word.text.split("+") {
    let name = part.to_owned()
    guard key_code(name) is Some(code) else {
      raise ScriptError(
        "no key named \"\{name}\". Use a letter, a digit, f1-f12, up, down, left, right, enter, escape, space, tab, backspace, shift, ctrl, alt",
      )
    }
    codes.push(code)
  }
  codes
}

///|
fn parse_line(line : String) -> Array[Op] raise ScriptError {
  let words = split_words(line)
  guard words is [verb, .. rest] else { raise ScriptError("the line is empty") }
  match (verb.text, rest) {
    ("click", [_, ..] as target) =>
      [
        Point(parse_last_target(target)),
        Button(true),
        Tick(1),
        Button(false),
        Tick(1),
      ]
    // Another spelling for a point.
    ("at", [x, y]) =>
      match (number_word(x.text), number_word(y.text)) {
        (Some(x), Some(y)) =>
          [Point(At(x, y)), Button(true), Tick(1), Button(false), Tick(1)]
        _ => raise ScriptError("at needs two numbers")
      }
    ("hover", [_, ..] as target) => [Point(parse_last_target(target)), Tick(1)]
    ("press", [_, ..] as target) =>
      [Point(parse_last_target(target)), Button(true), Tick(1)]
    ("release", []) => [Button(false), Tick(1)]
    ("drag", [from, to]) =>
      [
        Point(parse_target(from)),
        Button(true),
        Tick(1),
        Point(parse_target(to)),
        Tick(1),
        Button(false),
        Tick(1),
      ]
    ("key", [name]) => [Keys(parse_keys(name)), Tick(1), Keys([]), Tick(1)]
    ("hold", [name, ticks]) =>
      [Keys(parse_keys(name)), Tick(parse_ticks(ticks)), Keys([]), Tick(1)]
    ("wait", [ticks]) => [Tick(parse_ticks(ticks))]
    ("until", [.. condition, { text: "within", quoted: false, }, ticks]) =>
      [Until(parse_condition(condition), parse_ticks(ticks))]
    ("until", condition) => [Until(parse_condition(condition), 600)]
    ("expect", condition) => [Expect(parse_condition(condition))]
    ("set", [subject, field, value]) => {
      guard number_word(value.text) is Some(number) else {
        raise ScriptError("\{value.text} is not a number")
      }
      [Set(subject.text, field.text, number)]
    }
    ("shot", [file]) => {
      guard file.text.has_suffix(".png") else {
        raise ScriptError("\{file.text} does not end in .png")
      }
      [Shot(file.text)]
    }
    ("storyboard", [folder]) => [Storyboard(Board::new(folder.text, ""))]
    ("storyboard", [folder, { text: "beside", .. }, beside]) =>
      [Storyboard(Board::new(folder.text, beside.text))]
    (
      "click"
      | "at"
      | "hover"
      | "press"
      | "release"
      | "drag"
      | "key"
      | "hold"
      | "wait"
      | "set"
      | "shot"
      | "storyboard" as name,
      _,
    ) =>
      raise ScriptError(
        "wrong number of words after \{name}. Quote an id or text that has spaces. Usage:\n\{usage_of(name)}",
      )
    _ => raise ScriptError("no command \"\{verb.text}\". Commands:\n\{grammar}")
  }
}

///|
/// Whether a line opens with a command of this language. Tells a script line
/// from the name of a project.
pub fn is_script_line(line : String) -> Bool {
  let verb = line.trim().split(" ").next().unwrap_or("").to_owned()
  verb == "at" || usage_of(verb) != ""
}

///|
fn usage_of(verb : String) -> String {
  if verb == "at" {
    return "at <x> <y>"
  }
  if verb == "" || verb.has_prefix("<") {
    return ""
  }
  let word = if verb == "release" { "press" } else { verb }
  grammar
  .split("\n")
  .map(line => line.to_owned())
  .find_first(line => line.has_prefix(word + " "))
  .unwrap_or("")
}

///|
/// The files and folders that a script writes, so that a host which gets its
/// pictures from elsewhere can tell whether the script asked for them.
pub fn outputs(lines : Array[String]) -> Json {
  let shots : Array[Json] = []
  let boards : Array[Json] = []
  for line in lines {
    let ops = parse_line(line) catch { _ => [] }
    for op in ops {
      match op {
        Shot(file) => shots.push(Json(file))
        Storyboard({ folder, beside, .. }) =>
          boards.push({ "folder": folder, "beside": beside })
        _ => ()
      }
    }
  }
  { "shots": shots, "storyboards": boards }
}
