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
