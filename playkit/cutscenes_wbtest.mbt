///|
/// A game that writes down what reaches it, with a button of its own.
priv struct Stagehand {
  cutscenes : Cutscenes[Unit]
  log : Array[String]
  mut walked : Double
  mut held : Int32
}

///|
impl Game for Stagehand with fn step(self, frame) {
  let frame = self.cutscenes.step(frame)
  self.walked += frame.direction().0
  if frame.click != "" {
    self.log.push("click \{frame.click}")
  }
  for key in frame.keys {
    self.log.push(@debug.to_string(key))
  }
  if frame.pressed {
    self.log.push("press")
  }
  if frame.released {
    self.log.push("release")
  }
  if frame.cancel {
    self.log.push("cancel")
  }
  // What lasts is counted, not listed.
  if frame.is_held(Space) || frame.repeat(Space) || frame.down {
    self.held += 1
  }
}

///|
impl Game for Stagehand with fn draw(self, canvas) {
  canvas.button("shop", 400.0, 200.0, 160.0, 44.0, "店", hotkey=Enter)
  self.cutscenes.draw(canvas)
}

///|
fn scene(bars~ : Bool = true) -> @cutscene.Cutscene[Unit] {
  @cutscene.Cutscene::new("scene", bars~)
}

///|
fn acting(scene : @cutscene.Cutscene[Unit]) -> Runner[Stagehand] {
  let game : Stagehand = {
    cutscenes: Cutscenes::new(),
    log: [],
    walked: 0.0,
    held: 0,
  }
  game.cutscenes.play(scene)
  Runner::new(game, 960, 540)
}

///|
fn Runner::act(
  self : Runner[Stagehand],
  lines : Array[String],
) -> Array[String] raise {
  self.game.log.clear()
  for line in lines {
    assert_eq((line, self.obey(line)), (line, ""))
  }
  self.game.log.copy()
}

///|
test "nothing but the scene answers while it plays" {
  let runner = acting(scene()..line("一", by="門番")..line("二")..wait(30))
  assert_eq(runner.act(["wait 10"]), [])
  // The button can be seen but not pressed; what lies over it turns the page.
  assert_true(runner.current().texts().contains("店"))
  assert_true(runner.current().texts().contains("門番"))
  assert_eq(runner.act(["click 480,220", "wait 10"]), [])
  assert_true(runner.current().texts().contains("二"))
  assert_eq(runner.act(["key enter", "key a", "hold d 5"]), [])
  assert_false(runner.current().texts().contains("二"))
  assert_eq(runner.game.walked, 0.0)
  // Between the lines too, a tool that asks what can be pressed is not told of it.
  assert_eq(runner.current().spots().map(spot => spot.id), ["skip"])
  assert_eq(runner.act(["wait 30", "click shop", "key enter"]), [
    "click shop", "press", "release", "click shop", "Enter",
  ])
}

///|
test "what was pressed in the scene acts only after it was let go" {
  let runner = acting(scene()..line("おわり"))
  let game = runner.game
  runner.act(["wait 10"]) |> ignore
  // Space ends the scene in the step in which it goes down.
  assert_eq(runner.act(["hold space+d 10"]), [])
  assert_false(game.cutscenes.is_playing())
  // Walking is the exception.
  assert_true(game.walked > 5.0)
  assert_eq(game.held, 0)
  assert_eq(runner.act(["key space"]), ["Space"])
  // The same for the pointer.
  let runner = acting(scene()..line("おわり"))
  runner.act(["wait 10"]) |> ignore
  assert_eq(runner.act(["press line", "wait 5", "release"]), [])
  assert_false(runner.game.cutscenes.is_playing())
  assert_eq(runner.game.held, 0)
  assert_eq(runner.act(["click 5,5"]), ["press", "release"])
  // Also when it was on nothing of the scene.
  let runner = acting(scene()..wait(10))
  assert_eq(runner.act(["wait 2", "press 5,5", "wait 20", "release"]), [])
  assert_eq((runner.game.cutscenes.is_playing(), runner.game.held), (false, 0))
}

///|
test "holding skips, by key or by pointer, and a tap does not" {
  for how in ["hold escape 40", "press skip"] {
    let paid = Ref(0)
    let runner = acting(scene()..line("長い話")..fact(() => paid.val += 1))
    let playing = () => runner.game.cutscenes.is_playing()
    runner.act(["wait 2", "key escape", "click skip", "wait 2"]) |> ignore
    assert_true(playing())
    assert_eq(runner.act([how, "wait 40", "release"]), [])
    assert_eq((playing(), paid.val), (false, 1))
  }
  // Sliding off lets go.
  let runner = acting(scene()..line("長い話"))
  runner.act(["wait 2", "press skip", "wait 20", "hover 100,100", "wait 40"])
  |> ignore
  assert_true(runner.game.cutscenes.is_playing())
}

///|
test "a scene can leave walking to the player, or everything but its keys" {
  let runner = acting(scene()..allow(Move)..line("歩きながら聞け"))
  assert_eq(runner.act(["wait 2", "hold d 10", "key b", "click 480,220"]), [
    "Char('D')",
  ])
  assert_true(runner.game.walked > 5.0)
  assert_true(runner.game.cutscenes.is_playing())
  // Only the box turns the page now.
  runner.act(["wait 10", "click line"]) |> ignore
  assert_false(runner.game.cutscenes.is_playing())
  let runner = acting(scene()..allow(Free)..line("好きにしろ")..wait(9))
  assert_eq(runner.act(["wait 12", "click shop", "key a"]), [
    "click shop", "press", "release", "Char('A')",
  ])
  assert_true(runner.current().texts().contains("好きにしろ"))
  // Enter would press the shop, but a page is waiting for it.
  assert_eq(runner.act(["key enter"]), [])
  assert_false(runner.current().texts().contains("好きにしろ"))
}

///|
test "a line appears letter by letter in the place it will have" {
  assert_eq(reveal("ab\ncd", 3), "ab\nc")
  assert_eq(reveal("ab\ncd", 0), "")
  let text = "箱を全部、台から押し落とせばいい。時間は四十五秒しかない。急げ。落ちるなよ。"
  for bars in [true, false] {
    for entry in themes {
      let runner = acting(scene(bars~)..line(text, by="監督"))
      for tick in 0..<90 {
        runner.step()
        let canvas = Canvas::new(tick~, theme=entry.1)
        Game::draw(runner.game, canvas)
        assert_eq(canvas.problems(), [])
        assert_true(
          canvas
          .texts()
          .any(shown => shown.replace_all(old="\n", new="") == text),
        )
      }
    }
  }
}

///|
test "a storyboard line plays the scene and stops at every picture" {
  let short = () => {
    scene()..shot((_, _) => ())..wait(20)..line("一", by="門番")..line("二")
  }
  let runner = acting(short())
  runner.begin(["storyboard out"])
  assert_true(
    runner.play_on() is { "shots": [String("out/01.png")], "report": Null, .. },
  )
  assert_true(
    runner.play_on() is { "shots": [String("out/02.png")], "report": Null, .. },
  )
  assert_true(
    runner.play_on()
    is {
      "shots": [],
      "report": {
        "ok": true,
        "storyboards": [
          {
            "panels": [
              { "by": String("門番"), "text": String("一"), .. },
              { "text": String("二"), .. },
            ],
            ..
          },
        ],
        ..
      },
      ..
    },
  )
  assert_false(runner.game.cutscenes.is_playing())
  // In a test the same line goes on without pictures.
  let runner = acting(short())
  assert_eq(runner.act(["storyboard out"]), [])
  assert_false(runner.game.cutscenes.is_playing())
}
