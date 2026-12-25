///|
priv enum Test {
  Exists
  Missing
  /// Operator and the value it is compared with.
  Compare(String, Json)
}

///|
priv struct Condition {
  source : String
  path : Array[String]
  test_ : Test
}

///|
let operators : Array[String] = ["==", "!=", "<=", ">=", "<", ">", "contains"]

///|
fn literal(word : Word) -> Json {
  if word.quoted {
    return Json::string(word.text)
  }
  match word.text {
    "true" => Json::boolean(true)
    "false" => Json::boolean(false)
    "null" => Json::null()
    "[]" => Json::array([])
    text =>
      match number_word(text) {
        Some(value) => Json::number(value)
        None => Json::string(text)
      }
  }
}

///|
fn parse_condition(words : ArrayView[Word]) -> Condition raise ScriptError {
  let (subject, test_) : (ArrayView[Word], Test) = match words {
    [.. subject, { text: "exists", quoted: false, }] => (subject, Exists)
    [.. subject, { text: "missing", quoted: false, }] => (subject, Missing)
    [.. subject, { text: operator, quoted: false, }, value] if operators.contains(
        operator,
      ) => (subject, Compare(operator, literal(value)))
    _ =>
      raise ScriptError(
        "a condition ends with exists, missing, or an operator (\{operators.join(" ")}) and a value",
      )
  }
  let words = subject.map(word => word.text)
  guard words is [source, .. rest] else {
    raise ScriptError(
      "a condition starts with ui, state, scene, field, screen or tick",
    )
  }
  let path = rest.to_owned()
  let count = path.length()
  let fits = match source {
    "tick" | "screen" => count == 0
    "state" => count <= 1
    "ui" | "scene" => count == 1 || count == 2
    "field" => count == 2
    _ =>
      raise ScriptError(
        "a condition starts with ui, state, scene, field, screen or tick, not \"\{source}\"",
      )
  }
  if !fits {
    raise ScriptError(
      "write the condition as tick, screen, state <path>, ui <id> [field], scene <path> [field] or field <subject> <name>. Quote an id that has spaces",
    )
  }
  { source, path, test_, }
}

///|
fn compare(actual : Json, operator : String, wanted : Json) -> Bool {
  match (operator, actual, wanted) {
    ("contains", String(text), _) => text.contains(plain(wanted))
    ("contains", Array(items), _) => items.contains(wanted)
    ("contains", _, _) => false
    // Text such as a score is compared by what it says.
    ("==", String(text), _) => text == plain(wanted)
    ("!=", String(text), _) => text != plain(wanted)
    ("==", _, _) => actual == wanted
    ("!=", _, _) => actual != wanted
    (_, Number(a, ..), Number(b, ..)) =>
      match operator {
        "<" => a < b
        "<=" => a <= b
        ">" => a > b
        _ => a >= b
      }
    _ => false
  }
}

///|
/// A JSON scalar as a person would write it.
fn plain(json : Json) -> String {
  match json {
    String(text) => text
    _ => json.stringify()
  }
}

///|
fn Condition::holds(self : Condition, world : World) -> Bool {
  match (world.lookup(self.source, self.path), self.test_) {
    (found, Exists) => found is Some(_)
    (found, Missing) => found is None
    (Some(actual), Compare(operator, wanted)) =>
      compare(actual, operator, wanted)
    (None, Compare(_)) => false
  }
}

///|
/// Why it does not hold: the value now, or what could have been meant.
fn Condition::explain(self : Condition, world : World) -> String {
  let subject = [self.source, ..self.path].map(quote_word).join(" ")
  if world.lookup(self.source, self.path) is Some(actual) {
    return "\{subject} is \{brief(actual, 200)}"
  }
  let source = match self.source {
    "field" => "fields"
    "screen" => "ui"
    source => source
  }
  if world.source(source) is None {
    return unpublished(source)
  }
  let known = world.names(self.source, self.path)
  if known.is_empty() {
    "\{subject} is missing"
  } else {
    "\{subject} is missing. There is: \{listing(known)}"
  }
}

///|
/// The names one level up from a path that was not found.
fn World::names(
  self : World,
  source : String,
  path : Array[String],
) -> Array[String] {
  match (source, path) {
    ("ui", [_]) => self.nodes("ui").map(node => text_field(node, "id"))
    ("scene", [_]) => self.nodes("scene").map(node => text_field(node, "path"))
    ("ui" | "scene", [name, ..]) => keys_of(self.lookup(source, [name]))
    ("field", [subject, ..]) => {
      for item in self.subjects() {
        if text_field(item, "id") == subject &&
          item is Object({ "fields": Array(fields), .. }) {
          return fields.map(field => text_field(field, "id"))
        }
      }
      self.subjects().map(item => text_field(item, "id"))
    }
    ("state", [path]) => {
      let parts = path.split(".").map(part => part.to_owned()).to_array()
      while !parts.is_empty() {
        parts.pop() |> ignore
        let parent = self.lookup("state", [parts.join(".")])
        if parent is Some(_) {
          return keys_of(parent)
        }
      }
      []
    }
    _ => []
  }
}

///|
fn keys_of(json : Json?) -> Array[String] {
  match json {
    Some(Object(fields)) => fields.keys().to_array()
    Some(Array(items)) => ["0 to \{items.length() - 1}", "length"]
    _ => []
  }
}

///|
fn listing(names : Array[String]) -> String {
  let shown = names.iter().filter(name => name != "").take(24).to_array()
  let rest = names.length() - shown.length()
  shown.map(quote_word).join(", ") + (if rest > 0 { ", …" } else { "" })
}

///|
fn unpublished(source : String) -> String {
  match source {
    "ui" =>
      "this game publishes no UI snapshot (@ui.publish_ui_snapshot_lazy), so use points and state"
    "scene" =>
      "this game publishes no 3D scene (@scene3d.DrawnScene or publish_scene3d_snapshot_lazy)"
    "fields" =>
      "this game publishes no fields (engine/inspection register_fields)"
    _ =>
      "this game publishes no state. Call @inspection.publish_state(() => json) before @engine.run"
  }
}
