///|
let anchor : Anchor = { x: 0, y: 0, width: 20, height: 10, angle: 0, }

///|
test "both clocks are independently seekable across a stop and exclusive end" {
  let layer = metal_guard.layers[0]
  let recipe : Recipe = { layers: [layer, { ..layer, clock: Simulation, }], }
  assert_eq(
    recipe.sample(anchor, presentation_ms=20, simulation_ms=20).length(),
    0,
  )
  assert_eq(
    recipe.sample(anchor, presentation_ms=50, simulation_ms=0).length(),
    4,
  )
  assert_eq(
    recipe.sample(anchor, presentation_ms=50, simulation_ms=50).length(),
    8,
  )
  assert_eq(
    recipe.sample(anchor, presentation_ms=8000.0 / 60, simulation_ms=0).length(),
    0,
  )
  assert_eq(
    recipe
    .sample(anchor, presentation_ms=50, simulation_ms=0, strength=0)
    .length(),
    0,
  )
}

///|
test "JSON recipe round trip preserves timed bitmap frame, alpha and orientation" {
  let recipe : Recipe = @json.from_json(@json.ToJson::to_json(card_placed))
  let first = recipe.sample(
    anchor,
    presentation_ms=4000.0 / 60,
    simulation_ms=0,
  )
  let second = recipe.sample(anchor, presentation_ms=120, simulation_ms=0)
  assert_eq(first.length(), 5)
  assert_true(second.length() > first.length())
  let sparks : Recipe = { layers: [metal_guard.layers[1]], }
  let left = sparks.sample(
    { ..anchor, angle: @math.PI, },
    presentation_ms=50,
    simulation_ms=0,
  )
  let right = sparks.sample(anchor, presentation_ms=50, simulation_ms=0)
  assert_true(left.all(s => s.x + s.w / 2 < 0))
  assert_true(right.all(s => s.x + s.w / 2 > 0))
}

///|
test "shifting onset two ticks preserves flipbook boundaries" {
  let brush = card_placed.layers[1].brush
  let layer = { ..metal_guard.layers[0], brush, }
  let early : Recipe = { layers: [layer], }
  let late : Recipe = {
    layers: [{ ..layer, pulse: { ..layer.pulse, onset_ms: 4000.0 / 60, }, }],
  }
  for tick in 0..<16 {
    let a = early.sample(
      anchor,
      presentation_ms=tick.to_double() * 1000 / 60,
      simulation_ms=0,
    )
    let b = late.sample(
      anchor,
      presentation_ms=(tick + 2).to_double() * 1000 / 60,
      simulation_ms=0,
    )
    assert_eq(a.length(), b.length())
    for i in 0..<a.length() {
      assert_eq(a[i].x, b[i].x)
      assert_true((a[i].alpha - b[i].alpha).abs() < 0.000001)
    }
  }
}
