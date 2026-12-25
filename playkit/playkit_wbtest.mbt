///|
/// A button that counts presses, another that is disabled, and a board cell.
priv struct Probe {
  mut clicks : Int32
  mut drops : Int32
  mut steps : Int32
  keys : Array[Key]
  refused : Array[String]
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
  if frame.refused != "" {
    self.refused.push(frame.refused)
  }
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
  Runner::new(
    { clicks: 0, drops: 0, steps: 0, keys: [], refused: [], },
    960,
    540,
  )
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
test "problems name what a look at the picture would find" {
  let canvas = Canvas::new()
  canvas.text(20.0, 20.0, "読める文字")
  canvas.button("ok", 20.0, 60.0, 160.0, 44.0, "はい")
  assert_eq(canvas.problems(), [])
  canvas.text(940.0, 300.0, "右の外へ出る")
  canvas.button("long", 20.0, 120.0, 40.0, 44.0, "長すぎる見出し")
  canvas.text(24.0, 24.0, "重なる")
  canvas.text(20.0, 400.0, "\u{1F600}")
  let found = canvas.problems()
  for
    part in [
      "右の外へ出る", "長すぎる見出し", "重なる", "\u{1F600}",
    ] {
    assert_true(found.any(line => line.contains(part)))
  }
  // A window over the text is no overlap.
  let covered = Canvas::new()
  covered.text(300.0, 260.0, "下の文字")
  covered.modal()
  covered.panel(200.0, 200.0, 400.0, 150.0)
  covered.text(300.0, 262.0, "上の文字")
  assert_eq(covered.problems(), [])
}

///|
test "held arrows and letters give one direction of length one" {
  assert_eq(Frame::holding([Right]).direction(), (1.0, 0.0))
  assert_eq(Frame::holding([Char('W')]).direction(), (0.0, -1.0))
  assert_eq(Frame::holding([Left, Right]).direction(), (0.0, 0.0))
  assert_eq(Frame::holding([Right, Char('D')]).direction(), (1.0, 0.0))
  let (x, y) = Frame::holding([Down, Left]).direction()
  assert_true(x < 0.0 && y > 0.0)
  assert_true((x * x + y * y - 1.0).abs() < 1.0e-9)
}

///|
test "a reel shows one thing at a time and hands it back when done" {
  let reel : Reel[String] = Reel::new()
  assert_true(reel.step() is None)
  reel.add("slide", 2)
  reel.add("fall", 1)
  assert_eq(reel.now(), Some(("slide", 0.0)))
  assert_eq(reel.step(), None)
  assert_eq(reel.now(), Some(("slide", 0.5)))
  assert_eq(reel.step(), Some("slide"))
  assert_eq(reel.now(), Some(("fall", 0.0)))
  assert_eq(reel.step(), Some("fall"))
  assert_true(reel.is_empty())
}

///|
/// Two spots whose ids have spaces, as cells of a board do.
priv struct Pair {
  said : Array[String]
}

///|
impl Game for Pair with fn step(self, frame) {
  if frame.click != "" {
    self.said.push(frame.click)
  }
  if frame.drop != "" {
    self.said.push("on \{frame.drop}")
  }
}

///|
impl Game for Pair with fn draw(_self, canvas) {
  canvas.area("cell 1", 0.0, 0.0, 50.0, 50.0) |> ignore
  canvas.area("cell 2", 100.0, 0.0, 50.0, 50.0) |> ignore
}

///|
test "a script names spots whose ids have spaces" {
  let game = Pair::{ said: [], }
  let play = Rehearsal::new(game)
  play.play("click cell 2")
  play.play("drag \"cell 1\" \"cell 2\"")
  play.play("drag 10,10 110,10")
  debug_inspect(
    game.said,
    content=(
      #|["cell 2", "on cell 2", "cell 1", "on cell 2", "cell 1", "on cell 2"]
    ),
  )
}

///|
test "a script stops at the line it cannot follow" {
  let runner = probe()
  let script : FixedArray[String] = ["click off", "click go"]
  let mut line = 0
  for _ in 0..<4 {
    line = runner.follow(script, line)
  }
  assert_eq(runner.game.clicks, 0)
}

///|
test "a rehearsal fails like the tool, and gives the command that repeats it" {
  let game : Probe = { clicks: 0, drops: 0, steps: 0, keys: [], refused: [], }
  let play = Rehearsal::new(game)
  play.play("click go")
  play.play("hold right 3")
  play.play("shot win.png")
  // One step before the first line, as in `kagura play`.
  assert_eq((game.clicks, game.steps), (1, 7))
  assert_eq(
    play.command(seed=4),
    "kagura play --seed 4 \"click go\" \"hold right 3\" \"shot win.png\"",
  )
  for line in ["click nowhere", "click off", "clik go"] {
    let refused = try {
      play.play(line)
      false
    } catch {
      _ => true
    }
    assert_true(refused)
  }
}

///|
test "a line with quotes reaches the shell whole" {
  assert_eq(shell_word("click go"), "\"click go\"")
  assert_eq(
    shell_word("until screen contains \"it's over\""),
    "'until screen contains \"it'\\''s over\"'",
  )
}

///|
test "a page plays up to each picture and is told what became of its script" {
  let runner = probe()
  runner.begin(["shot a.png", "click go", "shot b.png", "wait 2"])
  assert_true(
    runner.play_on() is { "shots": [String("a.png")], "report": Null, .. },
  )
  assert_eq(runner.tick, 1)
  assert_true(
    runner.play_on() is { "shots": [String("b.png")], "report": Null, .. },
  )
  assert_eq(runner.tick, 3)
  assert_true(
    runner.play_on()
    is {
      "shots": [],
      "report": {
        "ok": true,
        "tick": 5,
        "changes": [String("state : 0 -> 1")],
        "screen_problems": [],
        ..
      },
      ..
    },
  )
}

///|
test "toward points at the pressed pointer" {
  let frame = { ..Frame::idle(), x: 130.0, y: 140.0, down: true, }
  assert_eq(frame.toward(100.0, 100.0), (0.6, 0.8))
  assert_eq(frame.toward(130.0, 140.0), (0.0, 0.0))
  assert_eq({ ..frame, down: false, }.toward(100.0, 100.0), (0.0, 0.0))
}

///|
test "a dented polygon leaves its dent empty" {
  let canvas = Canvas::new(width=64.0, height=64.0)
  canvas.rect(0.0, 0.0, 64.0, 64.0, 0x000000)
  canvas.polygon(
    [(8.0, 8.0), (56.0, 8.0), (56.0, 56.0), (32.0, 20.0), (8.0, 56.0)],
    0xffffff,
  )
  let frame = @engine.render_headless_frame(
    update=_ => (),
    draw=ctx => canvas.commands(ctx),
    width=64,
    height=64,
    frames=0,
  )
  let red = (x : Int32, y : Int32) => frame.pixels[(y * 64 + x) * 4]
  assert_eq((red(32, 14), red(12, 40), red(32, 44)), (255, 255, 0))
}

///|
priv struct Passing {
  fx : Fx
  mut tick : Int32
}

///|
impl Game for Passing with fn step(self, _) {
  self.tick += 1
  if self.tick == 5 {
    self.fx.pop(100.0, 100.0, "耐久 -1", bad)
  }
  self.fx.step()
}

///|
impl Game for Passing with fn draw(self, canvas) {
  self.fx.draw(canvas)
}

///|
test "a script can wait for a text that only passes" {
  let game : Passing = { fx: Fx::new(), tick: 0, }
  Rehearsal::new(game).play("until screen contains \"耐久 -1\" within 60")
  assert_eq(game.tick, 5)
}

///|
test "a disabled spot says that it was refused" {
  let runner = probe()
  assert_true(runner.obey("click 120,20") == "")
  assert_eq((runner.game.clicks, runner.game.refused), (0, ["off"]))
}

///|
test "the numbers of an id come after its prefix" {
  assert_eq(spot_numbers("cell_3_12", "cell_"), [3, 12])
  assert_eq(spot_numbers("cell 3 12", "cell"), [3, 12])
  assert_eq(spot_numbers("card0", "card"), [0])
  for other in ["cell", "cell_", "cells 3", "cell 3 x", "buy"] {
    assert_eq(spot_numbers(other, "cell"), [])
  }
}

///|
test "a bot that gets nowhere fails instead of running for ever" {
  let game : Probe = { clicks: 0, drops: 0, steps: 0, keys: [], refused: [], }
  let play = Rehearsal::new(game, limit=100)
  let message = try {
    for ;; {
      play.play("wait 30")
    }
    ""
  } catch {
    Failure(message) => message
    _ => ""
  }
  assert_true(message.contains("not over after 100 steps"))
  assert_true(message.contains("The screen shows: off | go"))
  assert_eq(game.steps, 121)
}

///|
priv struct Beam {
  mut held : Int32
}

///|
impl Game for Beam with fn step(self, frame) {
  if frame.down {
    self.held += 1
  }
}

///|
impl Game for Beam with fn draw(_, _) {

}

///|
test "press keeps the button down until release" {
  let game : Beam = { held: 0, }
  let play = Rehearsal::new(game)
  for line in ["press 5,5", "wait 9", "release", "wait 5"] {
    play.play(line)
  }
  assert_eq(game.held, 10)
}

///|
test "a pixel picture paints runs, one command for each color" {
  let canvas = Canvas::new()
  let corners = () => {
    canvas.batches.map(batch => {
      let points = Array::makei(batch.vertices.length() / 16, i => {
        let (x, y) = (batch.vertices[i * 16], batch.vertices[i * 16 + 1])
        (((x + 1.0) * 480.0).round(), ((1.0 - y) * 270.0).round())
      })
      (batch.color, points)
    })
  }
  canvas.pixels(["rr.w", ".rrw"], 10.0, 20.0, size=2.0)
  assert_eq(corners(), [
    (0xe2574c, [(10.0, 20.0), (12.0, 22.0)]),
    (0xf2f0e6, [(16.0, 20.0), (16.0, 22.0)]),
  ])
  canvas.batches.clear()
  canvas.pixels(["rr.w"], 10.0, 20.0, size=2.0, flip=true)
  assert_eq(corners(), [(0xe2574c, [(14.0, 20.0)]), (0xf2f0e6, [(10.0, 20.0)])])
  canvas.batches.clear()
  canvas.pixels(["rw", "x"], 0.0, 0.0, colors={ 'x': 0x123456 }, flash=ink)
  assert_eq(corners(), [(ink, [(0.0, 4.0)])])
}

///|
/// Two pixels, red and blue.
let two_pixels : Bytes = b"\x89\x50\x4e\x47\x0d\x0a\x1a\x0a\x00\x00\x00\x0d\x49\x48\x44\x52\x00\x00\x00\x02\x00\x00\x00\x01\x08\x06\x00\x00\x00\xf4\x22\x7f\x8a\x00\x00\x00\x11\x49\x44\x41\x54\x78\x9c\x63\xf8\xcf\xc0\xf0\x9f\x81\xe1\xff\x7f\x00\x0f\xf9\x03\xfd\x68\xff\x7e\xba\x00\x00\x00\x00\x49\x45\x4e\x44\xae\x42\x60\x82"

///|
test "a picture is drawn once it has arrived, from the part asked for" {
  let sheet = Sheet::new("assets/two.png", 2, 1)
  let draw = (flip : Bool, turn : Double) => {
    let canvas = Canvas::new()
    canvas.image(
      sheet,
      (1.0, 0.0, 1.0, 1.0),
      10.0,
      20.0,
      8.0,
      4.0,
      flip~,
      turn~,
    )
    canvas.batches
  }
  assert_false(sheet.settled() || sheet.ready())
  assert_eq(draw(false, 0.0).length(), 0)
  sheet.decode(two_pixels)
  assert_true(sheet.ready())
  guard draw(false, 0.0) is [batch] else { fail("one batch expected") }
  assert_eq(batch.page, sheet.id)
  assert_eq(batch.indices.length(), 6)
  // Half a turn around the middle covers the same pixels.
  guard draw(false, @math.PI) is [turned] else { fail("one batch expected") }
  assert_eq(turned.indices.length(), 6)
}

///|
test "a picture that cannot be read does not keep the game waiting" {
  let sheet = Sheet::new("assets/broken.png", 2, 1)
  sheet.decode(b"not a picture")
  assert_true(sheet.settled())
  assert_false(sheet.ready())
}

///|
test "pictures get pages of their own" {
  let first = Sheet::new("assets/a.png", 1, 1)
  let second = Sheet::new("assets/b.png", 1, 1)
  assert_true(first.id != second.id && first.id > page_id)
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
