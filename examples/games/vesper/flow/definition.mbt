///|
/// This graph also generates editor/scene-flow.json.
pub fn definition() -> @scene_flow.Definition {
  {
    entry: "duel",
    scenes: ["duel", "guide", "victory", "defeat"],
    terminal: [],
    transitions: [
      { from: "duel", event: "pause", to: "guide", },
      { from: "guide", event: "resume", to: "duel", },
      { from: "duel", event: "win", to: "victory", },
      { from: "duel", event: "lose", to: "defeat", },
      { from: "victory", event: "retry", to: "duel", },
      { from: "defeat", event: "retry", to: "duel", },
    ],
  }
}

///|
#export_name("definition_json")
pub fn definition_json() -> String {
  definition().to_json().stringify()
}
