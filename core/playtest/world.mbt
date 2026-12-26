///|
/// What the game shows after the current tick. `read` returns the JSON text of a
/// source, or "" when the game does not publish it. Reading can be costly for
/// the game, so each source is read at most once per tick and only on demand.
struct World {
  read : (String) -> String
  sources : Map[String, Json?]
}

///|
/// `read` answers with the JSON text of `ui`, `scene`, `state`, `fields`, `tick`
/// or `viewport`. Optional are `passing` (texts that show only for a moment and
/// are not UI nodes), `sounds` (names heard since the last report) and
/// `problems` (what the game itself finds wrong with its screen), all lists of
/// strings, and `cutscene` (`Director::report` of the scene that plays).
pub fn World::new(read : (String) -> String) -> World {
  { read, sources: Map([]), }
}

///|
fn World::source(self : World, name : String) -> Json? {
  if self.sources.get(name) is Some(value) {
    return value
  }
  let text = (self.read)(name)
  let value : Json? = if text == "" {
    None
  } else {
    Some(@json.parse(text)) catch {
      _ => None
    }
  }
  self.sources[name] = value
  value
}

///|
fn World::nodes(self : World, source : String) -> Array[Json] {
  match self.source(source) {
    Some({ "nodes": Array(nodes), .. }) => nodes
    _ => []
  }
}

///|
/// Every text a player can read now, one per line.
fn World::screen_text(self : World) -> String {
  let texts = self
    .nodes("ui")
    .filter(node => flag_field(node, "visible", true))
    .map(node => text_field(node, "text"))
  texts.append(self.strings("passing"))
  texts.filter(text => text != "").join("\n")
}

///|
fn World::strings(self : World, name : String) -> Array[String] {
  match self.source(name) {
    Some(Array(items)) => items.map(plain)
    _ => []
  }
}

///|
fn text_field(json : Json, name : String) -> String {
  match json {
    Object(fields) =>
      match fields.get(name) {
        Some(String(text)) => text
        _ => ""
      }
    _ => ""
  }
}

///|
fn number_field(json : Json, name : String) -> Double {
  match json {
    Object(fields) =>
      match fields.get(name) {
        Some(Number(value, ..)) => value
        _ => 0.0
      }
    _ => 0.0
  }
}

///|
fn flag_field(json : Json, name : String, fallback : Bool) -> Bool {
  match json {
    Object(fields) =>
      match fields.get(name) {
        Some(True) => true
        Some(False) => false
        _ => fallback
      }
    _ => fallback
  }
}

///|
/// `player.items.0.name`; `items.length` counts an array.
fn walk(json : Json, path : String) -> Json? {
  if path == "" {
    return Some(json)
  }
  let mut current = json
  for part in path.split(".") {
    let name = part.to_owned()
    match current {
      Object(fields) =>
        match fields.get(name) {
          Some(value) => current = value
          None => return None
        }
      Array(items) =>
        if name == "length" {
          current = Json::number(items.length().to_double())
        } else {
          let index = @string.parse_int(name) catch { _ => -1 }
          guard items.get(index) is Some(value) else { return None }
          current = value
        }
      _ => return None
    }
  }
  Some(current)
}

///|
fn World::lookup(self : World, source : String, path : Array[String]) -> Json? {
  match (source, path) {
    ("tick", _) => self.source("tick")
    ("screen", _) =>
      if self.source("ui") is Some(_) {
        Some(Json::string(self.screen_text()))
      } else {
        None
      }
    ("state", []) => self.source("state")
    ("state", [path, ..]) =>
      match self.source("state") {
        Some(state) => walk(state, path)
        None => None
      }
    ("ui" | "scene", [name, .. rest]) => {
      let keys = if source == "ui" { ["id", "path"] } else { ["path"] }
      for key in keys {
        // Several nodes may share an id; the visible one is meant.
        let mut found : Json? = None
        for node in self.nodes(source) {
          if text_field(node, key) == name {
            if flag_field(node, "visible", true) {
              found = Some(node)
              break
            }
            if found is None {
              found = Some(node)
            }
          }
        }
        if found is Some(node) {
          return walk(node, rest.join("."))
        }
      }
      None
    }
    ("field", [subject, name, ..]) =>
      match self.field(subject, name) {
        Some(field) => walk(field, "value")
        None => None
      }
    _ => None
  }
}

///|
fn World::subjects(self : World) -> Array[Json] {
  match self.source("fields") {
    Some({ "subjects": Array(subjects), .. }) => subjects
    _ => []
  }
}

///|
fn World::field(self : World, subject : String, name : String) -> Json? {
  for item in self.subjects() {
    if text_field(item, "id") == subject &&
      item is Object({ "fields": Array(fields), .. }) {
      return fields.iter().find_first(field => text_field(field, "id") == name)
    }
  }
  None
}
