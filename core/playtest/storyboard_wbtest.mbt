///|
/// A game with a scene that Enter turns, as `kagura play` sees it.
priv struct Theater {
  director : @cutscene.Director[Unit]
  /// The scene begins in this tick.
  starts : Int32
  page_key : Double
  mut tick : Int32
  shots : Array[String]
  scene : @cutscene.Cutscene[Unit]
  mut on_tick : (Int32) -> Unit
}

///|
fn Theater::new(starts~ : Int32 = 5, page_key~ : Double = 13.0) -> Theater {
  {
    director: @cutscene.Director::new(voices=name => {
      if name == "gate_1" {
        Some({ ticks: 60, stand_in: true, })
      } else {
        None
      }
    }),
    starts,
    page_key,
    tick: 0,
    shots: [],
    scene: gate(),
    on_tick: _ => (),
  }
}

///|
fn gate() -> @cutscene.Cutscene[Unit] {
  @cutscene.Cutscene::new("gate")
  ..shot(blend=10, (_, _) => ())
  ..wait(30)
  ..shot((_, _) => ())
  ..line("開いた。", by="門番", voice="gate_1")
  ..line("Go in.", voice="gate_2", draft=true)
  ..line("...", ticks=20)
  ..wait(5)
}

///|
fn Theater::play(
  self : Theater,
  playtest : Playtest,
  lines : Array[String],
) -> Json {
  let read = (source : String) => {
    match source {
      "state" => {
        let state : Json = {
          "tick": self.tick,
          "cutscene": self.director.report(),
          "stand_ins": ["guard"],
        }
        state.stringify()
      }
      "tick" => self.tick.to_string()
      _ => ""
    }
  }
  playtest.begin(lines, world=World::new(read))
  let hands : Hands = {
    edit: (_, _, _) => "no fields",
    shoot: file => {
      self.shots.push("\{file} at \{self.tick}")
      ""
    },
  }
  while playtest.advance(World::new(read), hands) is Some(input) {
    self.tick += 1
    if self.tick == self.starts {
      self.director.play(self.scene)
    }
    let turns = input.to_json() is { "keys": Array(keys), .. } &&
      keys.contains(Json::number(self.page_key))
    self.director.step(advance=turns)
    (self.on_tick)(self.tick)
  }
  playtest.report(World::new(read))
}

///|
test "a storyboard plays the next scene to its end and pictures every shot and line" {
  let theater = Theater::new()
  let playtest = Playtest::new(400.0, 300.0)
  let report = theater.play(playtest, ["storyboard out beside before", "wait 3"])
  assert_true(report is { "ok": true, .. })
  debug_inspect(
    theater.shots,
    content=(
      #|[
      #|  "out/01.png at 15",
      #|  "out/02.png at 43",
      #|  "out/03.png at 108",
      #|  "out/04.png at 115",
      #|]
    ),
  )
  guard report is { "storyboards": [board], .. } else {
    fail("no storyboard in \{report.stringify()}")
  }
  json_inspect(board, content={
    "folder": "out",
    "beside": "before",
    "complete": true,
    "stand_ins": ["guard", "voice gate_1", "gate: Go in.", "voice gate_2"],
    "panels": [
      {
        "picture": "out/01.png",
        "scene": "gate",
        "shot": 1,
        "by": "",
        "text": "",
        "stand_ins": [],
        "ticks": 10,
      },
      {
        "picture": "out/02.png",
        "scene": "gate",
        "shot": 2,
        "by": "門番",
        "text": "開いた。",
        "stand_ins": ["voice gate_1"],
        "ticks": 38,
      },
      {
        "picture": "out/03.png",
        "scene": "gate",
        "shot": 2,
        "by": "",
        "text": "Go in.",
        "stand_ins": ["line", "voice gate_2"],
        "ticks": 103,
      },
      {
        "picture": "out/04.png",
        "scene": "gate",
        "shot": 2,
        "by": "",
        "text": "...",
        "stand_ins": [],
        "ticks": 110,
      },
    ],
  })
  inspect(
    board_lines(board).join("\n"),
    content=(
      #|storyboard in out, 4 pictures:
      #|  out/01.png: gate shot 1, 0.2 s
      #|  out/02.png: gate shot 2, 0.6 s, 門番: 開いた。 (stand-in: voice gate_1)
      #|  out/03.png: gate shot 2, 1.7 s, Go in. (stand-in: line, voice gate_2)
      #|  out/04.png: gate shot 2, 1.8 s, ...
    ),
  )
}

///|
test "a replay turns the same pages without pictures" {
  let theater = Theater::new()
  let playtest = Playtest::new(400.0, 300.0)
  theater.play(playtest, ["wait 1", "storyboard out", "wait 3"]) |> ignore
  debug_inspect(
    playtest.history(),
    content=(
      #|[
      #|  "wait 1",
      #|  "wait 94",
      #|  "key enter",
      #|  "wait 11",
      #|  "key enter",
      #|  "wait 54",
      #|  "wait 3",
      #|]
    ),
  )
  let again = Theater::new()
  let second = Playtest::new(400.0, 300.0)
  again.play(second, playtest.history()) |> ignore
  assert_eq(again.tick, theater.tick)
  assert_eq(again.shots, [])
  assert_false(again.director.is_playing())
}

///|
test "a storyboard says why it cannot be made" {
  let problem = (theater : Theater) => {
    let playtest = Playtest::new(400.0, 300.0)
    match theater.play(playtest, ["storyboard out"]) {
      { "problem": { "message": String(message), .. }, .. } => message
      report => report.stringify()
    }
  }
  assert_eq(
    problem(Theater::new(starts=1000)),
    "no scene began within 600 ticks",
  )
  assert_eq(
    problem(Theater::new(page_key=32.0)),
    "Enter does not turn the page \"開いた。\"",
  )
  let toy = Toy::new()
  let report = play(toy, Playtest::new(400.0, 300.0), ["storyboard out"])
  assert_true(
    report_text(report).contains("this game says nothing about scenes"),
  )
}

///|
test "a storyboard that is stopped lets go of the key" {
  let playtest = Playtest::new(400.0, 300.0)
  let state =
    #|{"cutscene":{"playing":true,"id":"a","shot":1,"step":1,"line":"b","waits":true,"still":true}}
  let world = () => {
    World::new(source => if source == "state" { state } else { "" })
  }
  let hands : Hands = { edit: (_, _, _) => "", shoot: _ => "", }
  playtest.begin(["storyboard out", "wait 5"])
  assert_true(playtest.advance(world(), hands) is Some({ keys: [13], .. }))
  playtest.stop("cancelled")
  assert_true(playtest.advance(world(), hands) is Some({ keys: [], .. }))
  assert_true(playtest.advance(world(), hands) is None)
  assert_eq(playtest.history(), ["key enter"])
}

///|
test "a storyboard line names its folder, and another one to compare with" {
  let refused = (line : String) => {
    let playtest = Playtest::new(400.0, 300.0)
    guard play(Toy::new(), playtest, [line])
      is { "problem": { "message": String(message), .. }, .. } else {
      return ""
    }
    message
  }
  assert_true(
    refused("storyboard").contains("storyboard <folder> [beside <folder>]"),
  )
  assert_true(
    refused("storyboard a next b").contains(
      "storyboard <folder> [beside <folder>]",
    ),
  )
}

///|
test "a script tells what it writes" {
  json_inspect(
    outputs([
      "shot a.png", "storyboard\tout beside \"old one\"", "wait 5", "nonsense", "storyboard b",
    ]),
    content={
      "shots": ["a.png"],
      "storyboards": [
        { "folder": "out", "beside": "old one" },
        { "folder": "b", "beside": "" },
      ],
    },
  )
}

///|
/// A scene in which something can go wrong between two lines.
fn replayed(
  scene : @cutscene.Cutscene[Unit],
  lines : Array[String],
) -> Array[String] raise {
  let theater = { ..Theater::new(), scene, }
  let playtest = Playtest::new(400.0, 300.0)
  assert_true(theater.play(playtest, lines) is { "ok": true, .. })
  let again = { ..Theater::new(), scene, }
  let second = Playtest::new(400.0, 300.0)
  assert_true(again.play(second, playtest.history()) is { "ok": true, .. })
  assert_eq((again.tick, again.director.is_playing()), (theater.tick, false))
  playtest.history()
}

///|
test "a replay is as long, also when Enter ends the scene, or it is very long" {
  let scene : @cutscene.Cutscene[Unit] = @cutscene.Cutscene::new("short")
  assert_eq(
    replayed(scene..line("a"), ["storyboard\tout"]).last(),
    Some("key enter"),
  )
  let scene : @cutscene.Cutscene[Unit] = @cutscene.Cutscene::new("long")
  let history = replayed(scene..wait(max_ticks), ["storyboard out"])
  assert_eq(history[0], "wait \{max_ticks}")
  assert_eq(history.length(), 2)
}

///|
test "a shot that may end any moment is pictured, and again once it is still" {
  let open = Ref(false)
  let theater = {
    ..Theater::new(),
    scene: @cutscene.Cutscene::new("door")
    ..shot(over=20, (_, _) => ())
    ..until("open", limit=600, () => open.val)
    ..shot(over=20, (_, _) => ())
    ..until("shut", limit=600, () => true),
  }
  theater.on_tick = tick => open.val = tick >= 40
  let playtest = Playtest::new(400.0, 300.0)
  let report = theater.play(playtest, ["storyboard out"])
  assert_eq(theater.shots, ["out/01.png at 5", "out/01.png at 25"])
  guard report is { "storyboards": [{ "panels": Array(panels), .. }], .. } else {
    fail(report.stringify())
  }
  assert_eq(panels.length(), 1)
}
