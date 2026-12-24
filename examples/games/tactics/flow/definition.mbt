///|
/// The screens of the game. The game and Studio share this declaration.
pub fn definition() -> @scene_flow.Definition {
  {
    entry: "title",
    scenes: ["title", "play", "briefing", "over"],
    terminal: [],
    transitions: [
      { from: "title", event: "start-first-map", to: "play", },
      { from: "title", event: "choose-map", to: "briefing", },
      { from: "briefing", event: "begin", to: "play", },
      { from: "play", event: "finish", to: "over", },
      { from: "over", event: "retry", to: "play", },
      { from: "over", event: "next-map", to: "briefing", },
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
