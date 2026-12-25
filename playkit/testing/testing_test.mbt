///|
priv struct Counter {
  mut count : Int32
  mut steps : Int32
}

///|
impl @kit.Game for Counter with fn step(self, frame) {
  self.steps += 1
  if frame.click == "add" {
    self.count += 1
  }
}

///|
impl @kit.Game for Counter with fn draw(self, canvas) {
  canvas.text(20.0, 20.0, "\{self.count}回")
  canvas.button("add", 20.0, 60.0, 160.0, 44.0, "足す")
  canvas.button("off", 20.0, 120.0, 160.0, 44.0, "まだ", enabled=false)
  canvas.button("under", 20.0, 180.0, 160.0, 44.0, "下")
  canvas.area("over", 0.0, 170.0, 300.0, 80.0) |> ignore
}

///|
impl @kit.Game for Counter with fn snapshot(self) {
  "{\"count\":\{self.count}}"
}

///|
test "only what a player could press is pressed" {
  let game = Counter::{ count: 0, steps: 0, }
  @testing.press(game, "add")
  assert_eq(game.count, 1)
  for id in ["off", "under", "nowhere"] {
    assert_false(@testing.offers(game, id))
    let refused = try {
      @testing.press(game, id)
      false
    } catch {
      _ => true
    }
    assert_true(refused)
  }
  @testing.click(game, "nowhere")
  @testing.wait(game, 3)
  assert_eq((game.count, game.steps), (1, 5))
  assert_true(@testing.look(game).texts().contains("1回"))
}

///|
test "long texts are found" {
  @testing.fits("短い説明。", 200.0)
  let refused = try {
    @testing.fits(
      "とても長い説明が、二行に収まりません。", 64.0,
    )
    false
  } catch {
    _ => true
  }
  assert_true(refused)
}

///|
/// A chest that is opened in a scene.
priv struct Chest {
  cutscenes : @kit.Cutscenes[Unit]
  mut gold : Int32
}

///|
impl @kit.Game for Chest with fn step(self, frame) {
  self.cutscenes.step(frame) |> ignore
}

///|
impl @kit.Game for Chest with fn draw(self, canvas) {
  canvas.text(20.0, 20.0, "所持金 \{self.gold}")
  self.cutscenes.draw(canvas)
}

///|
impl @kit.Game for Chest with fn snapshot(self) {
  "{\"gold\":\{self.gold}}"
}

///|
/// What `watch` says about a scene that `build` writes, or "".
fn watched(build : (Chest, @cutscene.Cutscene[Unit]) -> Unit) -> String {
  try {
    @testing.watch(
      () => {
        let game : Chest = { cutscenes: @kit.Cutscenes::new(), gold: 0, }
        let scene : @cutscene.Cutscene[Unit] = @cutscene.Cutscene::new("chest")
        build(game, scene)
        game.cutscenes.play(scene)
        game
      },
      game => game.cutscenes,
    )
    ""
  } catch {
    Failure(problem) => problem
    _ => "something else"
  }
}

///|
test "a scene is watched and skipped" {
  let good = watched((game, scene) => {
    scene.line("宝箱だ。")
    scene.fact(() => game.gold += 10)
  })
  assert_eq(good, "")
  // The gold is lost with a skip.
  let uneven = watched((game, scene) => {
    scene.line("宝箱だ。")
    scene.cue(() => game.gold += 10)
  })
  assert_true(uneven.contains("skipped after 0 steps"))
  assert_true(uneven.contains("Watched: {\"gold\":10} Skipped: {\"gold\":0}"))
  let late = watched((_, scene) => scene.until("a key", () => false, limit=9))
  assert_true(late.contains("ran out of time: chest: a key"))
  // Seen before a player gets there.
  let missing = watched((_, scene) => scene.line("鱻"))
  assert_true(missing.contains("鱻"))
}
