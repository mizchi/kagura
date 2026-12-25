///|
/// The screens of the game. The game and Studio share this declaration.
///
/// A saved run may go on at any stop, so the title leads to all of them, and
/// every screen has a button back to the title. The
/// camp, the merchant and the stories lead back to the map.
pub fn definition() -> @scene_flow.Definition {
  let stops = [
    "embark", "map", "prepare", "spoils", "camp", "event", "merchant",
  ]
  let edges : Array[(String, String, String)] = [
    ("embark", "chosen", "map"),
    ("map", "battle", "prepare"),
    ("map", "treasure", "spoils"),
    ("map", "camp", "camp"),
    ("map", "event", "event"),
    ("map", "merchant", "merchant"),
    ("prepare", "begin", "fight"),
    ("fight", "won", "spoils"),
    ("fight", "lost", "map"),
    ("fight", "again", "prepare"),
    ("fight", "finish", "over"),
    ("spoils", "taken", "map"),
    ("spoils", "finish", "over"),
    ("camp", "rested", "map"),
    ("event", "told", "map"),
    ("merchant", "left", "map"),
    ("over", "retry", "embark"),
    ("over", "title", "title"),
  ]
  for stop in stops {
    edges.push(
      ("title", if stop == "embark" { "start" } else { "resume_" + stop }, stop),
    )
    edges.push((stop, "title", "title"))
  }
  edges.push(("fight", "title", "title"))
  {
    entry: "title",
    scenes: ["title", ..stops, "fight", "over"],
    terminal: [],
    transitions: edges.map(edge => { from: edge.0, event: edge.1, to: edge.2, }),
  }
}

///|
#export_name("definition_json")
pub fn definition_json() -> String {
  definition().to_json().stringify()
}
