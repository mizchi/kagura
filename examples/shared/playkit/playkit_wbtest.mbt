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
  canvas.button("off", 100.0, 0.0, 50.0, 50.0, "off", enabled=false)
  canvas.button("go", 200.0, 0.0, 50.0, 50.0, "go", hotkey=Char('G'))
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
test "a notice takes the hint's place until it runs out" {
  let notice = Notice::new(ticks=2)
  assert_eq(notice.text(), "")
  notice.say("届きました。")
  notice.step()
  assert_eq(notice.text(), "届きました。")
  assert_false(notice.is_warning())
  notice.step()
  assert_eq(notice.text(), "")
  notice.refuse("足りません。", ticks=5)
  assert_true(notice.is_warning())
  let canvas = Canvas::new()
  notice.bar(canvas, 0.0, 0.0, 400.0, 40.0, hint=() => "次の一手")
  notice.clear()
  assert_false(notice.is_warning())
  notice.bar(canvas, 0.0, 0.0, 400.0, 40.0, hint=() => "次の一手")
  debug_inspect(
    canvas.texts(),
    content=(
      #|["足りません。", "次の一手"]
    ),
  )
}

///|
test "a board tells cells and points apart" {
  let board = Board::{ x: 100.0, y: 40.0, cell: 20.0, columns: 5, rows: 3, }
  assert_eq(board.corner(2, 1), (140.0, 60.0))
  assert_eq(board.center(2, 1), (150.0, 70.0))
  assert_eq(board.cell_at(150.0, 70.0), (2, 1))
  assert_eq(board.cell_at(99.0, 40.0), (-1, 0))
  assert_eq(board.point(board.place(123.0, 45.0)), (123.0, 45.0))
  let canvas = Canvas::new(pointer=(199.0, 99.0))
  assert_true(board.area(canvas, "board"))
  assert_true(canvas.points_at("board"))
}

///|
test "trails age and disappear" {
  let trails : Trails[String] = Trails::new(4)
  let seen : Array[(String, Double)] = []
  trails.add("old")
  trails.step()
  trails.step()
  trails.add("new")
  trails.step()
  trails.each((item, age) => seen.push((item, age)))
  debug_inspect(seen, content="[(\"old\", 0.75), (\"new\", 0.25)]")
  trails.step()
  seen.clear()
  trails.each((item, age) => seen.push((item, age)))
  debug_inspect(seen, content="[(\"new\", 0.5)]")
}

///|
test "numbers as text" {
  assert_eq(tenths(125), "12.5")
  assert_eq(tenths(5), "0.5")
  assert_eq(clock(605), "10:05")
  assert_eq(clock(59), "0:59")
}

///|
test "numbers out of spot ids" {
  assert_true(spot_numbers("cell_3_12", "cell_") is [3, 12])
  assert_true(spot_numbers("item7", "item") is [7])
  for other in ["cell_x", "cell_", "cell_1_", "bench_1"] {
    assert_true(spot_numbers(other, "cell_") is [])
  }
}

///|
test "sliding stops exactly at the end" {
  assert_eq(slide(0.0, 1.0, 0.4), 0.4)
  assert_eq(slide(0.8, 1.0, 0.4), 1.0)
  assert_eq(slide(1.0, 0.0, 0.25), 0.75)
}

///|
let themes : Array[(String, Theme)] = [
  ("stone", stone),
  ("starlight", starlight),
  ("wood", wood),
  ("leather", leather),
  ("hazard", hazard),
  ("royal", royal),
  ("field", field),
  ("brass", brass),
  ("terminal", terminal),
]

///|
test "every text color of a theme can be read on its surfaces" {
  let weak : Array[String] = []
  for entry in themes {
    let (name, theme) = entry
    let colors = [
      ("ink", theme.ink),
      ("soft", theme.soft),
      ("dim", theme.dim),
      ("gold", theme.gold),
      ("good", theme.good),
      ("bad", theme.bad),
      ("sky", theme.sky),
      ("violet", theme.violet),
      ("orange", theme.orange),
    ]
    let surfaces = [
      ("page", theme.page),
      ("panel", theme.panel),
      ("tip", theme.tip),
      ("well", theme.well),
      ("button", theme.button),
    ]
    for surface in surfaces {
      for color in colors {
        let ratio = @skin.contrast(color.1, surface.1)
        if ratio < 4.5 {
          weak.push("\{name}: \{color.0} on \{surface.0} \{ratio}")
        }
      }
    }
    if @skin.contrast(theme.dim, theme.off) < 4.5 {
      weak.push("\{name}: dim on off")
    }
    for fill in [theme.go, theme.stop, theme.boost] {
      if @skin.contrast(theme.on(fill), fill) < 4.0 {
        weak.push("\{name}: label on \{fill}")
      }
    }
  }
  debug_inspect(weak, content="[]")
}

///|
test "a box drawn before is taken from memory, for its own look and size only" {
  let size : Cut = {
    w: 90.0,
    h: 40.0,
    fill: 0x223344,
    border: 0x8899aa,
    alpha: 1.0,
  }
  let first = cut(leather.panel_box, size)
  assert_true(physical_equal(cut(leather.panel_box, size), first))
  assert_true(cut(brass.panel_box, size) != first)
  assert_true(cut(leather.panel_box, { ..size, w: 91.0, }) != first)
  assert_eq(cut(leather.panel_box, size), first)
  for i in 0..<(cuts_kept * 2) {
    cut(wood.button_box, { ..size, w: 100.0 + i.to_double(), }) |> ignore
    cut({ ..wood.button_box, marks: [], }, size) |> ignore
  }
  assert_true(cuts.length() <= cuts_kept)
  assert_true(cuts.iter().all(entry => entry.1.length() <= 8))
}
