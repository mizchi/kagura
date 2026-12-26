///|
let state_budget : Int32 = 6000

///|
fn clip_text(text : String, limit : Int32) -> String {
  if text.length() <= limit {
    return text
  }
  let kept = StringBuilder()
  let mut count = 0
  for ch in text {
    if count >= limit {
      break
    }
    kept.write_char(ch)
    count += 1
  }
  kept.to_string() + "…"
}

///|
fn brief(json : Json, limit : Int32) -> String {
  clip_text(json.stringify(), limit)
}

///|
/// Keep the scalars and say how large the rest is, for a value too long to show.
fn outline(json : Json, depth : Int32) -> Json {
  match json {
    Object(fields) =>
      if depth <= 0 {
        Json::string("{\{fields.length()} keys}")
      } else {
        let result : Map[String, Json] = Map([])
        for key, value in fields {
          result[key] = outline(value, depth - 1)
        }
        Json::object(result)
      }
    Array(items) => Json::string("[\{items.length()} items]")
    String(text) => Json::string(clip_text(text, 80))
    _ => json
  }
}

///|
/// The whole value when it is short, else the deepest outline that fits.
fn within_budget(json : Json) -> String {
  let whole = json.stringify()
  if whole.length() <= state_budget {
    return whole
  }
  let hint = "\n  (shortened from \{whole.length()} characters; ask for one path to see all of it)"
  for depth in [3, 2, 1] {
    let text = outline(json, depth).stringify()
    if text.length() <= state_budget {
      return text + hint
    }
  }
  brief(json, state_budget) + hint
}

///|
fn round_to(value : Double, scale : Double) -> Double {
  // Adding zero turns -0 into 0.
  (value * scale).round() / scale + 0.0
}

///|
fn ui_line(node : Json) -> String {
  let area = visible_area(node)
  let text = text_field(node, "text")
  let parts = [quote_word(text_field(node, "id")), text_field(node, "role")]
  if text != "" {
    parts.push(Json::string(clip_text(text, 120)).stringify())
  }
  parts.push(
    "at \{round_to(area.x + area.w / 2.0, 1.0)},\{round_to(area.y + area.h / 2.0, 1.0)}",
  )
  parts.push("size \{round_to(area.w, 1.0)}x\{round_to(area.h, 1.0)}")
  if flag_field(node, "focused", false) {
    parts.push("focused")
  }
  if looks_disabled(node) {
    parts.push("disabled")
  }
  if !flag_field(node, "visible", true) {
    parts.push("hidden")
  }
  parts.join(" ")
}

///|
fn numbers_field(json : Json, name : String) -> String {
  match json {
    Object(fields) =>
      match fields.get(name) {
        Some(Array(items)) =>
          items
          .map(item => {
            match item {
              Number(value, ..) => round_to(value, 1000.0).to_string()
              _ => item.stringify()
            }
          })
          .join(",")
        _ => ""
      }
    _ => ""
  }
}

///|
fn scene_line(node : Json) -> String {
  let subject = text_field(node, "subject")
  let parts = [
    quote_word(text_field(node, "path")),
    text_field(node, "kind"),
    "at \{numbers_field(node, "position")}",
  ]
  if subject != "" {
    parts.push("subject \{subject}")
  }
  parts.join(" ")
}

///|
fn field_lines(world : World) -> Array[String] {
  let lines = []
  for subject in world.subjects() {
    guard subject is Object({ "fields": Array(fields), .. }) else { continue }
    for field in fields {
      let value = match field {
        { "value": value, .. } => brief(value, 80)
        _ => "?"
      }
      let access = if text_field(field, "access") == "readonly" {
        " (read only)"
      } else {
        ""
      }
      let name = "\{quote_word(text_field(subject, "id"))} \{quote_word(text_field(field, "id"))}"
      lines.push("\{name} = \{value}\{access}")
    }
  }
  lines
}

///|
fn section(
  title : String,
  lines : Array[String],
  limit : Int32,
  hint : String,
) -> String {
  let shown = lines.iter().take(limit).map(line => "  " + line).to_array()
  if lines.length() > limit {
    shown.push("  … \{lines.length() - limit} more. \{hint}")
  }
  [title, ..shown].join("\n")
}

///|
/// `source` "" describes everything the game shows, briefly. A source with a
/// path answers about one thing in full.
pub fn describe(world : World, source : String, path : String) -> String {
  match source {
    "" if path != "" =>
      "say which source \{path} is in: ui, state, scene or fields"
    "" => {
      let parts = []
      let missing = []
      for name in ["ui", "state", "scene", "fields"] {
        if world.source(name) is Some(_) {
          parts.push(describe_source(world, name, brief=true))
        } else {
          missing.push(name)
        }
      }
      if !missing.is_empty() {
        parts.push("not published by this game: \{missing.join(", ")}")
      }
      if world.source("ui") is None && world.source("state") is None {
        parts.push(unpublished("state"))
      }
      let problems = world.strings("problems")
      if !problems.is_empty() {
        parts.push(section("problems on the screen:", problems, 40, ""))
      }
      parts.join("\n")
    }
    "ui" | "state" | "scene" | "fields" =>
      if world.source(source) is None {
        unpublished(source)
      } else if path == "" {
        describe_source(world, source, brief=false)
      } else {
        describe_path(world, source, path)
      }
    _ => "no source \"\{source}\". Use ui, state, scene or fields"
  }
}

///|
fn describe_source(world : World, source : String, brief~ : Bool) -> String {
  match source {
    "ui" => {
      let nodes = world.nodes("ui")
      let useful = if brief {
        nodes.filter(node => {
          flag_field(node, "visible", true) &&
          (is_control(node) || text_field(node, "text") != "")
        })
      } else {
        nodes
      }
      let text = section(
        "ui: \{useful.length()} of \{nodes.length()} nodes",
        useful.map(ui_line),
        if brief {
          40
        } else {
          300
        },
        if brief {
          "Observe source ui for all of them."
        } else {
          "Observe one with its id as path."
        },
      )
      let areas = nodes.filter(node => {
        flag_field(node, "visible", true) &&
        answers_pointer(node) &&
        !is_control(node) &&
        text_field(node, "text") == ""
      })
      if brief && !areas.is_empty() {
        text +
        "\n  also answering the pointer, \{areas.length()}: \{listing(areas.map(node => text_field(node, "id")))}"
      } else {
        text
      }
    }
    "scene" => {
      let nodes = world.nodes("scene")
      let useful = if brief {
        nodes.filter(node => text_field(node, "subject") != "")
      } else {
        nodes
      }
      section(
        if brief {
          "scene: \{nodes.length()} nodes, \{useful.length()} of them subjects"
        } else {
          "scene: \{nodes.length()} nodes"
        },
        useful.map(scene_line),
        if brief {
          20
        } else {
          300
        },
        "Observe source scene with a path to narrow it.",
      )
    }
    "fields" =>
      section(
        "fields:",
        field_lines(world),
        if brief {
          20
        } else {
          300
        },
        "Observe source fields for all of them.",
      )
    _ => "state:\n  " + within_budget(world.source("state").unwrap_or(null))
  }
}

///|
fn describe_path(world : World, source : String, path : String) -> String {
  match source {
    "state" =>
      match world.lookup("state", [path]) {
        Some(value) => "state \{path}: \{within_budget(value)}"
        None => { source: "state", path: [path], test_: Exists, }.explain(world)
      }
    "fields" => {
      let lines = field_lines(world).filter(line => line.contains(path))
      section("fields with \"\{path}\":", lines, 300, "")
    }
    _ =>
      match world.lookup(source, [path]) {
        Some(node) => "\{source} \{path}: \{node.stringify()}"
        None => {
          let (key, line) = if source == "ui" {
            ("id", ui_line)
          } else {
            ("path", scene_line)
          }
          let matches = world
            .nodes(source)
            .filter(node => {
              text_field(node, key).contains(path) ||
              text_field(node, "path").contains(path)
            })
          if matches.is_empty() {
            { source, path: [path], test_: Exists, }.explain(world)
          } else {
            section(
              "\{source} with \"\{path}\": \{matches.length()} nodes",
              matches.map(line),
              300,
              "Use a longer path.",
            )
          }
        }
      }
  }
}

///|
/// Everything worth comparing, keyed the way a condition names it. State comes
/// first: when a report has to be cut, it says the most.
pub fn flatten(world : World) -> Map[String, String] {
  let facts : Map[String, String] = Map([])
  if world.source("state") is Some(state) {
    flatten_json(facts, "state ", state)
  }
  for node in world.nodes("ui") {
    let id = text_field(node, "id")
    let text = text_field(node, "text")
    if id != "" &&
      flag_field(node, "visible", true) &&
      (text != "" || is_control(node)) {
      let name = "ui \{quote_word(id)}"
      facts[name] = Json::string(text).stringify()
      if flag_field(node, "focused", false) {
        facts["\{name} focused"] = "true"
      }
      if looks_disabled(node) {
        facts["\{name} focusable"] = "false"
      }
    }
  }
  for node in world.nodes("scene") {
    let path = text_field(node, "path")
    facts["scene \{quote_word(path)} position"] = numbers_field(
      node, "position",
    )
  }
  facts
}

///|
let max_facts : Int32 = 5000

///|
fn flatten_json(
  facts : Map[String, String],
  prefix : String,
  json : Json,
) -> Unit {
  if facts.length() >= max_facts {
    return
  }
  let separator = if prefix.has_suffix(" ") { "" } else { "." }
  match json {
    Object(fields) =>
      for key, value in fields {
        flatten_json(facts, prefix + separator + key, value)
      }
    Array(items) => {
      facts[prefix + separator + "length"] = items.length().to_string()
      for index, value in items {
        flatten_json(facts, prefix + separator + index.to_string(), value)
      }
    }
    _ => facts[prefix] = brief(json, 120)
  }
}

///|
/// What is different between two of `flatten`, one line each, in the order of
/// the later facts.
fn differences(
  before : Map[String, String],
  after : Map[String, String],
) -> Array[String] {
  let lines = []
  for name, value in after {
    match before.get(name) {
      Some(old) => if old != value { lines.push("\{name}: \{old} -> \{value}") }
      None => lines.push("\{name}: new, \{value}")
    }
  }
  for name, value in before {
    if !after.contains(name) {
      lines.push("\{name}: gone, was \{value}")
    }
  }
  lines
}

///|
let shown_changes : Int32 = 40

///|
/// What two games show differently, as text; "" when nothing does.
pub fn compare_facts(
  before : Map[String, String],
  after : Map[String, String],
) -> String {
  let lines = differences(before, after)
  if lines.is_empty() {
    ""
  } else {
    section("changed:", lines, shown_changes, "")
  }
}

///|
/// `Start, Coin x3`, in the order first heard.
fn tally(names : Array[String]) -> Array[String] {
  let counts : Map[String, Int32] = Map([])
  for name in names {
    counts[name] = counts.get(name).unwrap_or(0) + 1
  }
  counts
  .to_array()
  .map(pair => if pair.1 > 1 { "\{pair.0} x\{pair.1}" } else { pair.0 })
}

///|
/// The outcome of the script that just finished, as JSON.
pub fn Playtest::report(self : Playtest, world : World) -> Json {
  let changes = differences(self.before, flatten(world))
  if ["ui", "state", "scene"].iter().all(name => world.source(name) is None) {
    self.note(unpublished("state"))
  }
  let problem : Json = match self.problem {
    Some(problem) =>
      { "line": problem.line, "text": problem.text, "message": problem.message }
    None => null
  }
  {
    "ok": self.problem is None,
    "tick": world.source("tick").unwrap_or(null),
    "problem": problem,
    "notes": self.notes,
    "changes": changes.iter().take(shown_changes).to_array(),
    "hidden_changes": (changes.length() - shown_changes).max(0),
    "sounds": tally(world.strings("sounds")),
    "screen_problems": world.strings("problems"),
    "storyboards": self.boards
    .filter(board => !board.panels.is_empty())
    .map(board => board.to_json()),
  }
}

///|
/// The same outcome for a person or a model to read.
pub fn report_text(report : Json) -> String {
  let lines = []
  let tick = match report {
    { "tick": Number(value, ..), .. } => value.to_string()
    _ => "?"
  }
  match report {
    { "problem": Object(_) as problem, .. } => {
      let line = number_field(problem, "line")
      lines.push(
        if line > 0.0 {
          "stopped at tick \{tick}, line \{line}: \{text_field(problem, "text")}"
        } else {
          "stopped at tick \{tick}"
        },
      )
      for part in text_field(problem, "message").split("\n") {
        lines.push("  " + part.to_owned())
      }
    }
    _ => lines.push("ok, now at tick \{tick}")
  }
  fn list(name : String, title : String) {
    guard report is Object(fields) &&
      fields.get(name) is Some(Array(items)) &&
      !items.is_empty() else {
      return
    }
    lines.push(title)
    for item in items {
      lines.push("  " + plain(item))
    }
  }

  list("notes", "notes:")
  list("changes", "changed:")
  let hidden = number_field(report, "hidden_changes")
  if hidden > 0.0 {
    lines.push("  … \{hidden} more")
  }
  match report {
    { "sounds": Array([_, ..] as sounds), .. } =>
      lines.push("sounds: " + sounds.map(plain).join(", "))
    _ => ()
  }
  list("screen_problems", "problems on the screen:")
  if report is { "storyboards": Array(boards), .. } {
    for board in boards {
      lines.append(board_lines(board))
    }
  }
  list("pictures", "pictures:")
  list("log", "log:")
  lines.join("\n")
}
