///|
/// A tiny game: a start button that opens a counter, and a drop slot that only
/// exists while something is dragged.
priv struct Toy {
  mut started : Bool
  mut score : Int32
  mut down : Bool
  mut tick : Int32
  mut lives : Double
  pressed : Array[(Double, Double)]
  held : Array[String]
  shots : Array[String]
}

///|
fn Toy::new() -> Toy {
  {
    started: false,
    score: 0,
    down: false,
    tick: 0,
    lives: 3.0,
    pressed: [],
    held: [],
    shots: [],
  }
}

///|
fn Toy::step(self : Toy, input : Json) -> Unit {
  let down = input is { "mouse_buttons": [_, ..], .. }
  let (x, y) = (
    number_field(input, "cursor_x"),
    number_field(input, "cursor_y"),
  )
  if down && !self.down {
    self.pressed.push((x, y))
    if x >= 100.0 && x < 140.0 && y >= 50.0 && y < 70.0 {
      self.started = true
    }
  }
  self.down = down
  if input is { "keys": Array(keys), .. } && !keys.is_empty() {
    self.held.push(Json::array(keys).stringify())
  }
  if self.started {
    self.score += 1
  }
  self.tick += 1
}

///|
fn button(id : String, left : Double, text : String) -> Json {
  {
    "id": id,
    "path": "menu>\{id}",
    "role": "button",
    "left": left,
    "top": 50,
    "width": 40,
    "height": 20,
    "z": 1,
    "visible": true,
    "focusable": id != "locked",
    "text": text,
    "hit": { "left": left, "top": 50, "width": 40, "height": 20 },
  }
}

///|
fn Toy::read(self : Toy, source : String) -> String {
  let value : Json = match source {
    "tick" => Json::number(self.tick.to_double())
    "state" =>
      {
        "score": Json::number(self.score.to_double()),
        "bag": ["key", "map"],
        "curses": [],
        "lives": self.lives,
      }
    "ui" => {
      let nodes = [button("start", 100.0, "New game")]
      nodes.push(button("locked", 200.0, "Continue"))
      if self.down {
        nodes.push(button("slot", 300.0, ""))
      }
      { "screen": { "width": 400, "height": 300 }, "nodes": nodes }
    }
    "passing" => if self.score == 3 { ["+3"] } else { [] }
    "sounds" => ["Tick", "Coin", "Tick"]
    "problems" => ["texts overlap"]
    _ => return ""
  }
  value.stringify()
}

///|
fn play(toy : Toy, playtest : Playtest, lines : Array[String]) -> Json {
  let world = () => World::new(source => toy.read(source))
  let hands : Hands = {
    edit: (subject, field, value) => {
      if subject == "player" && field == "lives" {
        toy.lives = value
        ""
      } else {
        "no field"
      }
    },
    shoot: file => {
      toy.shots.push("\{file} at \{toy.tick}")
      ""
    },
  }
  playtest.begin(lines, world=world())
  while playtest.advance(world(), hands) is Some(input) {
    toy.step(input.to_json())
  }
  playtest.report(world())
}

///|
test "a script clicks by id or text, waits for state and reports what changed" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  let report = play(toy, playtest, [
    "click \"New game\"", "until state score >= 10", "expect state bag.1 == map",
    "expect state bag.length == 2",
  ])
  assert_eq(toy.pressed, [(120.0, 60.0)])
  assert_eq(toy.score, 10)
  inspect(
    report_text(report),
    content=(
      #|ok, now at tick 10
      #|changed:
      #|  state score: 0 -> 10
      #|sounds: Tick x2, Coin
      #|problems on the screen:
      #|  texts overlap
    ),
  )
  assert_eq(playtest.history.length(), 4)
}

///|
test "keys are held for the asked number of ticks and combine" {
  let toy = Toy::new()
  play(toy, Playtest::new(400.0, 300.0), ["hold shift+right 2", "key a"])
  |> ignore
  assert_eq(toy.held, ["[16,39]", "[16,39]", "[65]"])
  assert_eq(toy.tick, 5)
}

///|
test "a mistake in any line stops the script before the first tick" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  let report = play(toy, playtest, ["wait 5", "clik start"])
  assert_eq(toy.tick, 0)
  assert_true(
    report_text(report).has_prefix(
      "stopped at tick 0, line 2: clik start\n  no command \"clik\"",
    ),
  )
  let report = play(toy, playtest, ["until state score"])
  assert_true(report_text(report).contains("a condition ends with exists"))
  assert_eq(playtest.history, [])
}

///|
test "failures say what is there instead" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  fn message(line : String) -> String {
    match play(toy, playtest, [line]) {
      { "problem": { "message": String(message), .. }, .. } => message
      _ => ""
    }
  }

  inspect(
    message("click strat"),
    content=(
      #|no UI node with the id or text "strat". There is: start, locked
    ),
  )
  inspect(message("expect state score > 3"), content="state score is 0")
  inspect(
    message("expect state scor == 0"),
    content="state scor is missing. There is: score, bag, curses, lives",
  )
  assert_true(
    message("expect scene a exists").contains("publishes no 3D scene"),
  )
  assert_eq(message("expect state hp missing"), "")
  assert_eq(message("expect state curses == []"), "")
  inspect(
    message("expect state bag == []"),
    content=(
      #|state bag is ["key","map"]
    ),
  )
  assert_eq(toy.tick, 0)
}

///|
test "a wait that ran out is recorded as the time it took" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  let report = play(toy, playtest, ["until state score > 0 within 30", "wait 5"])
  assert_true(
    report_text(report).contains(
      "still not true after 30 ticks: state score is 0",
    ),
  )
  assert_eq(toy.tick, 30)
  assert_eq(playtest.history, ["wait 30"])
}

///|
test "a drag finds a target that appears once it starts, or lets go" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  assert_true(play(toy, playtest, ["drag locked slot"]) is { "ok": true, .. })
  assert_true(
    play(toy, playtest, ["drag locked nowhere", "wait 9"])
    is { "ok": false, .. },
  )
  assert_false(toy.down)
  assert_eq(playtest.history, ["drag locked slot", "press locked", "release"])
  // The history alone leads to the same tick.
  let again = Toy::new()
  play(again, Playtest::new(400.0, 300.0), playtest.history.copy()) |> ignore
  assert_eq(again.tick, toy.tick)
  assert_eq(again.pressed, toy.pressed)
}

///|
test "presses that may not land are noted, not refused" {
  let toy = Toy::new()
  let report = play(toy, Playtest::new(400.0, 300.0), [
    "click locked", "click 500,10",
  ])
  assert_true(report is { "ok": true, .. })
  assert_true(report_text(report).contains("locked looks disabled"))
  assert_true(
    report_text(report).contains("500,10 is outside the 400x300 screen"),
  )
}

///|
test "set edits a published field and later lines see it" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  let report = play(toy, playtest, [
    "set player lives 1", "expect state lives == 1",
  ])
  assert_true(report is { "ok": true, .. })
  assert_true(
    report_text(play(toy, playtest, ["set player speed 1"])).contains(
      "no field",
    ),
  )
}

///|
test "a press lands inside the clip and scales to the viewport" {
  let node : Json = {
    "id": "row",
    "path": "list>row",
    "left": 0,
    "top": 90,
    "width": 100,
    "height": 40,
    "clip": { "left": 0, "top": 0, "width": 100, "height": 100 },
  }
  let world = World::new(source => {
    let value : Json = {
      "screen": { "width": 200, "height": 100 },
      "nodes": [node],
    }
    if source == "ui" {
      value.stringify()
    } else {
      ""
    }
  })
  let playtest = Playtest::new(400.0, 200.0)
  assert_eq(playtest.locate(Node("row"), world), Ok((100.0, 190.0)))
}

///|
test "a long state is outlined and a path shows it in full" {
  let world = World::new(source => {
    let items = Array::makei(900, index => Json::string("item \{index}"))
    let value : Json = { "level": 3, "items": items }
    if source == "state" {
      value.stringify()
    } else {
      ""
    }
  })
  let text = describe(world, "", "")
  assert_true(text.contains("{\"level\":3,\"items\":\"[900 items]\"}"))
  assert_true(text.contains("not published by this game: ui, scene, fields"))
  assert_eq(
    describe(world, "state", "items.899"),
    "state items.899: \"item 899\"",
  )
  assert_true(describe(world, "state", "items.900").contains("0 to 899"))
}

///|
test "a script waits for text anywhere on the screen, also for one that passes" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  let report = play(toy, playtest, [
    "expect screen contains Continue", "click start", "until screen contains +3 within 20",
  ])
  assert_true(report is { "ok": true, .. })
  assert_eq(toy.score, 3)
  assert_true(
    play(toy, playtest, ["expect screen contains Quit"])
    is {
      "problem": { "message": "screen is \"New game\\nContinue\\n+3\"", .. },
      ..
    },
  )
}

///|
test "a picture is taken between two lines and is no part of the replay" {
  let toy = Toy::new()
  let playtest = Playtest::new(400.0, 300.0)
  play(toy, playtest, ["wait 5", "shot out/a.png", "wait 2"]) |> ignore
  assert_eq(toy.shots, ["out/a.png at 5"])
  assert_eq(playtest.history(), ["wait 5", "wait 2"])
  assert_true(
    report_text(play(toy, playtest, ["shot a.jpg"])).contains(
      "a.jpg does not end in .png",
    ),
  )
}

///|
test "a last target may have spaces without quotes" {
  let toy = Toy::new()
  play(toy, Playtest::new(400.0, 300.0), ["click New game", "press start"])
  |> ignore
  assert_eq(toy.pressed, [(120.0, 60.0), (120.0, 60.0)])
}

///|
test "a script line is told from a project by its command" {
  assert_eq(
    [
      "click start", "at 1 2", "release", "shot a.png", "my game", "./click start",
      "", "<target>:",
    ].map(is_script_line),
    [true, true, true, true, false, false, false, false],
  )
}
