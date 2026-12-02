///|
extern "js" fn read_input() -> String =
  #| () => process.getBuiltinModule("node:fs").readFileSync(0, "utf8")

///|
#derive(FromJson)
priv struct SampleRequest {
  recipe : @fx2d.Recipe
  anchor : @fx2d.Anchor
  ages_ms : Array[Array[Double]]
}

///|
fn main {
  let input = @json.parse(read_input())
  let request : SampleRequest = match input {
    Object(fields) if fields.contains("layers") =>
      {
        recipe: @json.from_json(input),
        anchor: { x: 0, y: 0, width: 20, height: 20, angle: 0, },
        ages_ms: Array::makei(60, frame => [frame.to_double() * 1000 / 60]),
      }
    _ => @json.from_json(input)
  }
  let trace : Array[Array[@fx2d.Stamp]] = []
  for ages in request.ages_ms {
    let frame = []
    for age in ages {
      frame.append(
        request.recipe.sample(
          request.anchor,
          presentation_ms=age,
          simulation_ms=age,
        ),
      )
    }
    trace.push(frame)
  }
  println(@json.ToJson::to_json(trace).stringify())
}
