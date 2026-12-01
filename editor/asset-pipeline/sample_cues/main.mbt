///|
extern "js" fn read_input() -> String =
  #| () => process.getBuiltinModule("node:fs").readFileSync(0, "utf8")

///|
#derive(FromJson)
priv struct Request {
  recipe : @fx2d.Recipe
  ages_ms : Array[Array[Double]]
}

///|
fn main {
  let request : Request = @json.from_json(@json.parse(read_input()))
  let result : Array[Array[@fx2d.Stamp]] = []
  let anchor : @fx2d.Anchor = {
    x: 0,
    y: 0,
    width: 14,
    height: 8,
    angle: -1.5707963267948966,
  }
  for ages in request.ages_ms {
    let frame = []
    for age in ages {
      frame.append(
        request.recipe.sample(anchor, presentation_ms=age, simulation_ms=age),
      )
    }
    result.push(frame)
  }
  println(@json.ToJson::to_json(result).stringify())
}
