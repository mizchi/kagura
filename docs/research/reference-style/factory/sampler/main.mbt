///|
/// Emit the same MoonBit stamps that the game scene adapter receives.
fn main {
  let cases : Map[String, Array[Array[@fx2d.Stamp]]] = Map([])
  for
    (name, preset, w, h) in [
      ("guard", @fx2d.metal_guard, 10.0, 16.0),
      ("card", @fx2d.card_placed, 84.0, 54.0),
    ] {
    let anchor : @fx2d.Anchor = { x: 80, y: 52, width: w, height: h, angle: 0, }
    for (timing, onset) in [("early", 2000.0 / 60), ("late", 4000.0 / 60)] {
      let base = preset.layers[0]
      let pulse = { ..base.pulse, onset_ms: onset, }
      for
        (brush, layers) in [
          (
            "mixed",
            preset.layers.map(l => {
              ..l,
              pulse: { ..l.pulse, onset_ms: onset, },
            }),
          ),
          ("border", [{ ..base, pulse, }]),
          (
            "sparks",
            [{ ..base, pulse, brush: @fx2d.metal_guard.layers[1].brush, }],
          ),
          (
            "frames",
            [{ ..base, pulse, brush: @fx2d.card_placed.layers[1].brush, }],
          ),
        ] {
        let recipe : @fx2d.Recipe = { layers, }
        let frames = []
        for frame in 0..<24 {
          let ms = frame.to_double() * 1000 / 60
          frames.push(
            recipe.sample(anchor, presentation_ms=ms, simulation_ms=ms),
          )
        }
        cases[name + "-" + timing + "-" + brush] = frames
      }
    }
  }
  println(@json.ToJson::to_json(cases).stringify())
}
