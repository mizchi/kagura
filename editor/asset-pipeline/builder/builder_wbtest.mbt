///|
test "baked flipbooks are seekable in the game with exact layer boundaries" {
  let project = preset(0)
  let cell = { ..project.layers[0], start: 2, frames: 6, }
  let src = { ..project, fps: 24, layers: [cell], }
  let a = compile_project(@json.Json(src).stringify())
  let b = compile_project(@json.Json(src).stringify())
  assert_eq(recipe_json(a), recipe_json(b))
  let game : @fx2d.Recipe = @json.from_json(@json.parse(recipe_json(a)))
  let anchor : @fx2d.Anchor = { x: 48, y: 48, width: 0, height: 0, angle: 0, }
  for frame in 0..<10 {
    let ms = frame.to_double() * 1000 / 24
    let stamps = game.sample(anchor, presentation_ms=ms, simulation_ms=0)
    assert_eq(stamps.is_empty(), frame < 2 || frame >= 8)
    let mut count = 0
    paint(a, frame, (x, y, w, color, alpha) => {
      let stamp = stamps[count]
      try! assert_true(
        stamp.x == x.to_double() &&
        stamp.y == y.to_double() &&
        stamp.w == w.to_double() &&
        stamp.color == color &&
        stamp.alpha == alpha,
      )
      count += 1
    })
    assert_eq(count, stamps.length())
  }
}

///|
test "every preset and variation is playable, with a reproducible seed" {
  for index in 0..<6 {
    let source = preset_json(index)
    let variant = variation(source, 1729)
    assert_eq(variant, variation(source, 1729))
    assert_true(variant != variation(source, 314))
    for raw in [source, variant] {
      let effect = compile_project(raw)
      let mut dots = 0
      paint(effect, 4, (_x, _y, w, _c, _a) => dots += w)
      assert_true(dots > 50)
    }
  }
}

///|
test "invalid or unbounded documents never reach the rasterizer" {
  let open_effect = create_compiler()
  let p = preset(1)
  let bad = { ..p.layers[0], frames: 1000000, }
  for
    raw in [
      "{",
      "{}",
      @json.Json({ ..p, format: "v2", }).stringify(),
      @json.Json({ ..p, fps: 0, }).stringify(),
      @json.Json({ ..p, layers: [bad], }).stringify(),
    ] {
    assert_true(open_effect(raw, _ => abort("accepted invalid project")) != "")
  }
}

///|
test "cropped rows keep asymmetric pixels and blank rows at the original coordinates" {
  let rows = Array::makei(96, _ => Array::make(96, 0))
  rows[46][25] = 255
  rows[46][26] = 255
  rows[49][56] = 85
  let image : Mask = { rows, x: 48, y: 48, cos: 1, sin: 0, width: 1, fade: 1, }
  let trimmed = image.trim()
  assert_eq(trimmed.length(), 4)
  assert_eq(trimmed[0].length(), 46)
  assert_true(trimmed[1].is_empty())
  assert_eq(trimmed[3].length(), 18)
  let recipe : @fx2d.Recipe = {
    layers: [
      {
        brush: Flipbook(frames=[trimmed], pixel=1),
        clock: Presentation,
        color: 0xffffff,
        pulse: { onset_ms: 0, duration_ms: 1, sampled_ms: 0, samples: [1], },
      },
    ],
  }
  let stamps = recipe.sample(
    { x: 48, y: 48, width: 0, height: 0, angle: 0, },
    presentation_ms=0,
    simulation_ms=0,
  )
  assert_eq(stamps.length(), 2)
  assert_eq(stamps[0].x, 25)
  assert_eq(stamps[0].y, 46)
  assert_eq(stamps[0].w, 2)
  assert_eq(stamps[1].x, 56)
  assert_eq(stamps[1].y, 49)
}

///|
test "changing timing on a partially viewed effect still exports every frame" {
  let original = preset(0)
  let cell = original.layers[2]
  let a = compile_project(
    @json.Json({ ..original, layers: [cell], }).stringify(),
  )
  paint(a, 3, (_, _, _, _, _) => ())
  let moved = { ..cell, start: 4, color: 0x112233, }
  let raw = @json.Json({ ..original, layers: [moved], fps: 37, }).stringify()
  let b = compile_project(raw, previous=a)
  let mut visible = 0
  paint(b, 7, (_, _, _, c, _) => if c == moved.color { visible += 1 })
  assert_true(visible > 0)
  let exported = recipe_json(b)
  assert_eq(exported, recipe_json(compile_project(raw)))
  let decoded : @fx2d.Recipe = @json.from_json(@json.parse(exported))
  guard decoded.layers[0].brush is Flipbook(frames~, ..) else {
    fail("expected flipbook")
  }
  assert_eq(frames.length(), cell.frames)
  assert_true(frames.all(frame => !frame.is_empty()))
}
