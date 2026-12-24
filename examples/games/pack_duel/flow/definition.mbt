///|
/// The screens of the game. The game and Studio share this declaration.
pub fn definition() -> @scene_flow.Definition {
  {
    entry: "title",
    scenes: ["title", "shop", "fight", "report", "over"],
    terminal: [],
    transitions: [
      { from: "title", event: "start", to: "shop", },
      { from: "shop", event: "fight", to: "fight", },
      { from: "fight", event: "settle", to: "report", },
      { from: "report", event: "next-rival", to: "shop", },
      { from: "report", event: "finish", to: "over", },
      { from: "over", event: "retry", to: "shop", },
    ],
  }
}

///|
pub fn check(from : String, to : String) -> Unit raise {
  definition().require_transition(from, to)
}

///|
#export_name("definition_json")
pub fn definition_json() -> String {
  definition().to_json().stringify()
}
