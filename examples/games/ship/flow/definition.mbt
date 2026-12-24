///|
/// The screens of the game. The game and Studio share this declaration.
pub fn definition() -> @scene_flow.Definition {
  {
    entry: "title",
    scenes: ["title", "play", "teach", "over"],
    terminal: [],
    transitions: [
      { from: "title", event: "start", to: "play", },
      { from: "play", event: "new-rule", to: "teach", },
      { from: "teach", event: "ready", to: "play", },
      { from: "play", event: "finish", to: "over", },
      { from: "over", event: "retry", to: "play", },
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
