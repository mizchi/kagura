///|
/// Every string a state shows must be drawable; a missing glyph is a blank.
/// Drawing must also leave the game as it was.
fn check_screen(
  game : Workshop,
  pointer~ : (Double, Double) = (-1.0, -1.0),
) -> @kit.Canvas raise {
  let before = @kit.Game::snapshot(game)
  let canvas = @kit.Canvas::new(pointer~)
  @kit.Game::draw(game, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  let hint = if game.notice.text() != "" {
    game.notice.text()
  } else {
    game.hint()
  }
  assert_true(@kit.wrap(hint, 586.0).length() <= 2)
  assert_eq(@kit.Game::snapshot(game), before)
  canvas
}

///|
fn Workshop::click(self : Workshop, id : String) -> Unit {
  @kit.Game::step(self, @kit.Frame::clicking(id))
}

///|
fn Workshop::wait(self : Workshop, steps : Int32) -> Unit {
  for _ in 0..<steps {
    @kit.Game::step(self, @kit.Frame::idle())
  }
}

///|
/// Click a button that exists and can be pressed on the drawn screen.
fn Workshop::press(self : Workshop, id : String) -> Unit raise {
  let canvas = check_screen(self)
  assert_true(canvas.spots().iter().any(spot => spot.id == id && spot.enabled))
  self.click(id)
}

///|
/// Aim at the star with the most neighbours and throw.
fn Workshop::throw_well(self : Workshop) -> Unit {
  let mut top = 0
  let mut at = (300.0, 200.0)
  for star in self.world.stars {
    let found = self.world.preview(star.x, star.y)
    if found.count > top && star.x > 0.0 && star.y > 0.0 {
      top = found.count
      at = (star.x, star.y)
    }
  }
  @kit.Game::step(self, {
    ..@kit.Frame::clicking("sky"),
    x: at.0 + scene_x,
    y: at.1 + scene_y,
  })
}

///|
/// A night stored part way.
fn stored(
  floor~ : Int32 = 0,
  night~ : Int32 = 1,
  dust~ : Double = 0.0,
  owned~ : String = "0,0,0,0,0,0,0",
  style~ : Int32 = 0,
  lens~ : Int32 = 0,
  voyage~ : String = "",
  ticks~ : Int32 = 7200,
  idle~ : Int32 = 0,
) -> String {
  "{\"version\":1,\"dust\":\{dust},\"gathered\":\{dust},\"netted\":0,\"best\":0,\"share\":0.4,\"owned\":[\{owned}],\"voyage\":[\{voyage}],\"pace\":[0],\"last_pace\":[],\"counts\":[\{floor},\{style},\{lens},1,2,\{night},\{ticks},\{ticks},100,350,4,\{idle},0]}"
}

///|
/// Continue a stored night from the title.
fn go_on(text : String) -> Workshop raise {
  let game = Workshop::open(text, "")
  assert_true(game.saved is Some(_))
  game.press("start")
  game
}

///|
test "from the title to the first part of the lighthouse with the mouse alone" {
  let game = Workshop::open("", "")
  assert_true(
    check_screen(game)
    .texts()
    .iter()
    .all(text => text != "最初から始める"),
  )
  game.press("start")
  game.world = @sim.World::new(1)
  assert_true(game.hint().contains("網を投げます"))
  for _ in 0..<40 {
    game.throw_well()
    game.wait(30)
    if game.world.dust >= 10.0 {
      break
    }
  }
  check_screen(game) |> ignore
  assert_true(game.hint().contains("見習い"))
  game.press("buy_1")
  assert_eq(game.world.count(Helper), 1)
  // The next thing to buy introduces itself.
  assert_true(game.notice.text().contains("磨き布"))
  for _ in 0..<400 {
    if game.world.floor_problem() == "" {
      break
    }
    game.throw_well()
    if game.world.count(Helper) < 5 {
      game.click("buy_1")
    }
    game.wait(30)
  }
  game.press("floor")
  assert_eq(game.world.floor, 1)
  assert_true(game.notice.text().contains("気球"))
  check_screen(game) |> ignore
}

///|
test "refusals say why" {
  let game = go_on(stored(floor=1, dust=5.0))
  game.click("buy_2")
  assert_true(game.notice.text().contains("足りません"))
  assert_true(game.notice.text().contains("195"))
  game.click("floor")
  assert_true(game.notice.text().contains("足りません"))
  let game = go_on(stored(floor=4, dust=5.0e6, style=1))
  game.click("floor")
  assert_true(game.notice.text().contains("夜明け"))
  check_screen(game) |> ignore
}

///|
test "both choices show their numbers and stop the clock" {
  let game = go_on(stored(floor=1, dust=3000.0, owned="6,1,0,0,2,1,0"))
  game.press("floor")
  assert_true(game.window == ChooseStyle)
  let ticks = game.world.ticks
  game.wait(100)
  assert_eq(game.world.ticks, ticks)
  let canvas = check_screen(game)
  assert_true(canvas.texts().iter().any(text => text.contains("→")))
  assert_true(canvas.spots().iter().all(spot => spot.id is ("hands" | "gears")))
  game.press("gears")
  assert_eq(game.world.style, Some(Gears))
  assert_true(game.window == Closed)
  let game = go_on(
    stored(floor=4, night=2, dust=5.0e6, owned="9,9,3,1,4,3,2", style=2),
  )
  game.press("floor")
  assert_true(game.window == ChooseLens)
  game.press("harbor")
  assert_eq(game.world.lens, Some(Harbor))
}

///|
test "a voyage is sent, returns, and is told of" {
  let game = go_on(stored(floor=3, dust=100.0, owned="9,5,0,0,0,0,0", style=2))
  assert_true(game.hint().contains("遠征"))
  game.press("voyage")
  check_screen(game) |> ignore
  game.press("port_3")
  assert_true(game.world.voyage is Some(_))
  assert_true(game.window == Closed)
  check_screen(game) |> ignore
  game.wait(40 * 60)
  assert_true(game.world.voyage is None)
  assert_true(game.notice.text().contains("ほうき星"))
  check_screen(game) |> ignore
}

///|
test "the dawn lists what stays and what goes before it is taken" {
  let game = go_on(stored(floor=4, dust=3.0e5, owned="9,8,3,0,4,3,2", style=1))
  game.press("dawn")
  let texts = check_screen(game).texts()
  for line in ["残るもの", "灯台 4段", "消えるもの"] {
    assert_true(texts.contains(line))
  }
  assert_true(
    texts.iter().any(text => text.contains("見習い9、気球8、飛び船3")),
  )
  game.press("close")
  assert_eq(game.world.night, 1)
  game.press("dawn")
  game.press("accept")
  assert_eq((game.world.night, game.world.floor), (2, 4))
  check_screen(game) |> ignore
  // The light passes, then the style is chosen again.
  game.wait(120)
  assert_true(game.window == ChooseStyle)
}

///|
test "lighting the lamp ends the game, explains the time, and can be replayed" {
  let game = go_on(
    stored(
      floor=6,
      night=2,
      dust=6.0e8,
      owned="30,25,20,10,12,8,8",
      style=2,
      lens=1,
      ticks=43200,
      idle=9000,
    ),
  )
  game.press("floor")
  assert_true(game.world.done())
  check_screen(game) |> ignore
  game.wait(300)
  assert_true(game.screen.current() == Over)
  let lines = game.review()
  assert_true(lines[0].contains("12分0秒"))
  assert_true(lines[1].contains("はじめて"))
  assert_true(lines[2].contains("船が港で休んでいた"))
  assert_true(lines.length() <= 4)
  game.press("retry")
  assert_eq((game.world.floor, game.world.ticks), (0, 0))
  assert_eq(game.record, 43200)
  check_screen(game) |> ignore
}

///|
test "a stored night waits on the title and is only thrown away when sure" {
  let text = stored(floor=2, dust=50.0, owned="3,1,0,0,0,0,0", style=1)
  let game = Workshop::open(text, "36000")
  assert_true(
    check_screen(game)
    .texts()
    .iter()
    .any(text => text.contains("灯台 2/7段")),
  )
  game.press("fresh")
  assert_true(game.screen.current() == Title)
  check_screen(game) |> ignore
  game.press("fresh")
  assert_true(game.screen.current() == Play)
  assert_eq(game.world.floor, 0)
  assert_eq(game.record, 36000)
  // The same from the pause menu.
  let game = go_on(text)
  assert_eq(game.world.floor, 2)
  game.press("menu")
  check_screen(game) |> ignore
  game.press("fresh")
  assert_eq(game.world.floor, 2)
  game.press("fresh")
  assert_eq(game.world.floor, 0)
}

///|
test "damaged storage still boots to a new game" {
  for text in ["{", "null", "\u{0}", stored(floor=9), "{\"version\":1}"] {
    let game = Workshop::open(text, "いいえ")
    assert_true(game.saved is None)
    assert_eq(game.record, 0)
    game.press("start")
    assert_eq(game.world.floor, 0)
  }
}

///|
test "holding a button keeps buying, and stops quietly" {
  let game = go_on(stored(dust=150.0))
  game.click("buy_1")
  for _ in 0..<200 {
    @kit.Game::step(game, { ..@kit.Frame::idle(), down: true, hover: "buy_1", })
  }
  assert_true(game.world.count(Helper) > 4)
  assert_true(!game.notice.text().contains("足りません"))
}

///|
test "every row, card and tip can be read at every stage" {
  let owned = [
    "0,0,0,0,0,0,0", "4,0,0,0,1,0,0", "9,5,0,0,3,2,1", "14,9,2,0,5,3,2", "24,16,6,0,9,5,4",
    "36,25,15,6,14,8,6", "54,40,30,25,20,8,8",
  ]
  for floor in 0..<7 {
    for style in [1, 2] {
      let game = go_on(
        stored(
          floor~,
          night=if floor >= 4 { 2 } else { 1 },
          dust=@sim.floors[floor] * 0.6,
          owned=owned[floor],
          style=if floor >= 2 { style } else { 0 },
          lens=if floor >= 5 { style } else { 0 },
          voyage=if floor >= 3 && style == 1 { "1,700,1500" } else { "" },
        ),
      )
      check_screen(game) |> ignore
      for spot in check_screen(game).spots().copy() {
        check_screen(game, pointer=(spot.x + 10.0, spot.y + 10.0)) |> ignore
      }
      for _ in 0..<20 {
        game.throw_well()
        game.wait(31)
        check_screen(game) |> ignore
      }
    }
  }
}

///|
test "news and advice fit the hint bar" {
  let lines : Array[String] = []
  for good in @sim.goods {
    lines.push(good_news(good))
  }
  for floor in 1..<8 {
    lines.push(floor_news(floor))
  }
  let world = @sim.World::new(1)
  for port in @sim.ports {
    for success in [true, false] {
      let voyage : @sim.Voyage = { port, left: 0, total: 900, }
      let stones = if success { port.course().stones } else { 0 }
      lines.push(voyage_news(world, voyage, { success, stones, dust: 1.23e7, }))
    }
  }
  for line in lines {
    assert_eq((@kit.missing_glyphs(line), line), ("", line))
    assert_true(@kit.wrap(line, 586.0).length() <= 2)
  }
}

///|
test "amounts stay short at any size" {
  inspect(amount(9999.9), content="9999")
  inspect(amount(12345.0), content="1.23万")
  inspect(amount(4.0e6), content="400万")
  inspect(amount(5.0e8), content="5.00億")
  inspect(rate(2.56), content="2.6")
  inspect(seconds(59.2), content="1分0秒")
  inspect(clock(3661 * 60), content="61:01")
}
