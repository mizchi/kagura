///|
extern "js" fn read_recipe() -> String =
  #| () => process.getBuiltinModule("node:fs").readFileSync(0, "utf8")

///|
/// Sample 60 frames at 60 Hz through the production decoder and renderer input.
/// All elapsed times are relative to one event fired at frame zero.
fn main {
  let recipe : @fx2d.Recipe = @json.from_json(@json.parse(read_recipe()))
  let anchor : @fx2d.Anchor = { x: 0, y: 0, width: 20, height: 20, angle: 0, }
  let trace = []
  for frame in 0..<60 {
    let ms = frame.to_double() * 1000 / 60
    trace.push(recipe.sample(anchor, presentation_ms=ms, simulation_ms=ms))
  }
  println(@json.ToJson::to_json(trace).stringify())
}
