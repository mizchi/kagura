///|
/// A button that counts presses, another that is disabled, and a board cell.
priv struct Probe {
  mut clicks : Int32
  mut drops : Int32
  mut steps : Int32
  keys : Array[Key]
}

///|
impl Game for Probe with fn step(self, frame) {
  self.steps += 1
  if frame.click == "go" {
    self.clicks += 1
  }
  if frame.drop == "cell" {
    self.drops += 1
  }
  self.keys.append(frame.keys)
}

///|
impl Game for Probe with fn draw(_self, canvas) {
  canvas.area("cell", 0.0, 0.0, 50.0, 50.0) |> ignore
  canvas.button("off", 100.0, 0.0, 50.0, 50.0, "off", enabled=false) |> ignore
  canvas.button("go", 200.0, 0.0, 50.0, 50.0, "go", hotkey=Char('G')) |> ignore
}

///|
impl Game for Probe with fn snapshot(self) {
  self.clicks.to_string()
}

///|
fn probe() -> Runner[Probe] {
  Runner::new({ clicks: 0, drops: 0, steps: 0, keys: [], }, 960, 540)
}

///|
fn mouse(x : Double, y : Double, down : Bool) -> @core.InputSnapshot {
  @core.new_input_snapshot_full(
    x,
    y,
    0.0,
    0.0,
    [],
    if down {
      [0]
    } else {
      []
    },
    [],
    [],
  )
}

///|
fn keyboard(codes : Array[Int32]) -> @core.InputSnapshot {
  @core.new_input_snapshot(-1.0, -1.0, 0.0, 0.0, codes)
}

///|
test "a click between two steps is delivered once" {
  let runner = probe()
  runner.sample(mouse(210.0, 10.0, false), 1.0, 1.0)
  runner.sample(mouse(210.0, 10.0, true), 1.0, 1.0)
  runner.sample(mouse(210.0, 10.0, true), 1.0, 1.0)
  runner.step()
  runner.step()
  inspect(runner.game.clicks, content="1")
}

///|
test "the canvas may be shown at another size" {
  let runner = probe()
  runner.sample(mouse(105.0, 5.0, false), 2.0, 2.0)
  runner.sample(mouse(105.0, 5.0, true), 2.0, 2.0)
  runner.step()
  inspect(runner.game.clicks, content="1")
}

///|
test "disabled buttons do not answer" {
  let runner = probe()
  runner.sample(mouse(110.0, 10.0, false), 1.0, 1.0)
  runner.sample(mouse(110.0, 10.0, true), 1.0, 1.0)
  runner.step()
  inspect(runner.game.clicks, content="0")
}

///|
test "releasing reports where a drag ended" {
  let runner = probe()
  runner.sample(mouse(210.0, 10.0, true), 1.0, 1.0)
  runner.step()
  runner.sample(mouse(10.0, 10.0, true), 1.0, 1.0)
  runner.sample(mouse(10.0, 10.0, false), 1.0, 1.0)
  runner.step()
  inspect(runner.game.drops, content="1")
}

///|
test "a hotkey, and Tab then Enter, press the button" {
  let runner = probe()
  runner.sample(keyboard([71]), 1.0, 1.0)
  runner.step()
  runner.sample(keyboard([]), 1.0, 1.0)
  runner.step()
  inspect(runner.game.clicks, content="1")
  runner.sample(keyboard([9]), 1.0, 1.0)
  runner.step()
  runner.sample(keyboard([13]), 1.0, 1.0)
  runner.step()
  inspect(runner.game.clicks, content="2")
  // The Enter that pressed the button is not also a game key.
  assert_false(runner.game.keys.contains(Enter))
}

///|
test "a script reports lines it cannot follow instead of skipping them" {
  let runner = probe()
  runner.follow(["click go"], 0) |> ignore
  inspect(runner.game.clicks, content="1")
  inspect(runner.follow(["wait 5"], 0), content="1")
  inspect(runner.game.steps, content="7")
}

///|
test "wrap keeps words whole and closing punctuation off line starts" {
  debug_inspect(
    wrap("敵を撃つ。塔は、増やす", 144.0),
    content=(
      #|["敵を撃つ。塔は、", "増やす"]
    ),
  )
  debug_inspect(
    wrap("あいうえ。おか", 64.0),
    content=(
      #|["あいう", "え。おか"]
    ),
  )
  debug_inspect(
    wrap("go tower now", 72.0),
    content=(
      #|["go tower", "now"]
    ),
  )
}

///|
test "the baked font covers what the shared screens say" {
  let canvas = Canvas::new()
  title_card(canvas, title="題", goal="目的", steps=[], controls="操作")
  result_card(canvas, won=true, title="勝ち", lines=["理由"], next="次へ")
  for text in canvas.texts() {
    inspect(missing_glyphs(text), content="")
  }
  inspect(missing_glyphs("🙂あ→○×α"), content="🙂α")
}

///|
test "the same seed replays" {
  let (a, b) = (Rng::new(3), Rng::new(3))
  for _ in 0..<20 {
    assert_eq(a.below(100), b.below(100))
  }
  let c = Rng::new(4)
  assert_true(
    Array::makei(8, _ => c.below(1000)) != Array::makei(8, _ => a.below(1000)),
  )
}
