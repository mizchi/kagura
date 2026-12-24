///|
/// Every string a state shows must be drawable; a missing glyph is a blank. The
/// hint has room for two lines. Returns the texts.
fn Factory::check(self : Factory, over~ : String = "") -> Array[String] raise {
  let canvas = @kit.Canvas::new()
  @kit.Game::draw(self, canvas)
  let canvas = match canvas.spots().iter().find_first(spot => spot.id == over) {
    Some(spot) => {
      let canvas = @kit.Canvas::new(pointer=(spot.x + 2.0, spot.y + 2.0))
      @kit.Game::draw(self, canvas)
      canvas
    }
    None => {
      assert_eq(over, "")
      canvas
    }
  }
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  for text in [self.hint().0, self.notice.text()] {
    assert_true(@kit.wrap(text, 690.0).length() <= 2)
  }
  canvas.texts()
}

///|
/// A game in the valley the coordinates below are written for.
fn playing() -> Factory {
  let game = Factory::new()
  game.click("start")
  game.world = @sim.World::new(0)
  game.hand = 0
  game
}

///|
fn Factory::click(self : Factory, id : String) -> Unit {
  @kit.Game::step(self, @kit.Frame::clicking(id))
}

///|
fn Factory::wait(self : Factory, steps : Int32) -> Unit {
  for _ in 0..<steps {
    @kit.Game::step(self, @kit.Frame::idle())
  }
}

///|
/// Press on the first cell, move over the others, let go on the last.
fn Factory::trace(self : Factory, points : Array[(Int32, Int32)]) -> Unit {
  let at = (point : (Int32, Int32)) => {
    let (x, y) = center(point.0, point.1)
    (x, y, "c_\{point.0}_\{point.1}")
  }
  for i, point in points {
    let (x, y, hover) = at(point)
    @kit.Game::step(self, {
      ..@kit.Frame::idle(),
      x,
      y,
      hover,
      down: true,
      pressed: i == 0,
      click: if i == 0 {
        hover
      } else {
        ""
      },
    })
  }
  let (x, y, hover) = at(points[points.length() - 1])
  @kit.Game::step(self, {
    ..@kit.Frame::idle(),
    x,
    y,
    hover,
    released: true,
    drop: hover,
  })
}

///|
fn Factory::put(self : Factory, id : String, x : Int32, y : Int32) -> Unit {
  self.click(id)
  self.trace([(x, y)])
}

///|
/// Run until the order is over, checking what is on the screen every second.
fn Factory::finish(self : Factory) -> Unit raise {
  for _ in 0..<600 {
    if self.screen.current() != Play {
      return
    }
    self.wait(60)
    self.check() |> ignore
  }
}

///|
fn Factory::shows(self : Factory, part : String) -> Bool raise {
  self
  .check()
  .iter()
  .any(text => text.replace_all(old="\n", new="").contains(part))
}

///|
test "from the title to the second order with the mouse alone" {
  let game = Factory::new()
  game.check() |> ignore
  game.click("start")
  assert_true(game.shows("納品所までなぞって"))
  game.world = @sim.World::new(0)
  game.trace([(3, 3), (9, 3)])
  assert_true(game.shows("まだ納品所につながっていません"))
  game.trace([(9, 3), (17, 3), (17, 5)])
  assert_true(game.shows("つながりました"))
  // The first delivery comes well within the first minute and brings the miner.
  game.wait(720)
  assert_true(game.world.miner_ready)
  assert_true(game.shows("採掘機"))
  game.finish()
  assert_true(game.screen.current() == Brief)
  assert_true(game.shows("鉄板 50個"))
  game.click("accept")
  assert_eq(game.world.order, 1)
  // The new machine is already in hand, and goes onto the belt.
  game.trace([(8, 3)])
  assert_true(
    game.world.cell(8, 3) is Works(machine) && machine.kind == Furnace,
  )
  assert_true(game.shows("ベルトの途中に入れました"))
}

///|
test "a whole game through the screen, following the hints" {
  let game = playing()
  game.trace([(3, 3), (17, 3), (17, 5)])
  game.finish()
  game.click("accept")
  assert_true(game.shows("鉄板がありません"))
  game.put("build_furnace", 8, 3)
  game.wait(200)
  // A second furnace behind the first one has nothing left to do.
  game.put("build_furnace", 11, 3)
  game.wait(200)
  assert_true(game.shows("通り抜けるだけ"))
  game.click("remove")
  game.trace([(10, 3), (12, 3)])
  game.finish()
  game.click("accept")
  assert_true(game.shows("歯車がありません"))
  game.put("build_assembler", 14, 3)
  game.wait(300)
  assert_true(game.shows("銅鉱石の上に「採掘機」"))
  game.put("build_miner", 3, 8)
  game.wait(200)
  assert_true(game.shows("白い枠の採掘機"))
  game.trace([(3, 8), (14, 8), (14, 3)])
  assert_true(game.shows("銅鉱石が流れるベルトの上に「炉」"))
  game.put("build_furnace", 8, 8)
  game.finish()
  game.click("accept")
  game.put("build_assembler", 16, 3)
  game.wait(200)
  assert_true(game.shows("電力がありません"))
  game.put("build_generator", 13, 10)
  game.put("build_miner", 11, 10)
  game.trace([(11, 10), (13, 10)])
  game.wait(400)
  assert_true(game.shows("銅板が次の設備に届いていません"))
  game.trace([(14, 6), (16, 6), (16, 3)])
  assert_true(game.shows("銅板の道はつながっています"))
  game.wait(1200)
  // The meter and the hint show the shortage before it is paid for.
  for at in [(14, 3), (8, 8)] {
    game.trace([at])
    game.click("drive")
  }
  game.trace([(8, 3)])
  let texts = game.check(over="drive")
  assert_true(texts.contains("電力 使用 12→16 / 供給 12"))
  assert_true(texts.iter().any(text => text.contains("75% の力")))
  game.click("drive")
  assert_true(game.shows("75% の力で動いています"))
  game.finish()
  game.click("accept")
  game.wait(300)
  assert_true(game.shows("時計がありません"))
  game.put("build_assembler", 17, 4)
  game.trace([(15, 3), (15, 4), (17, 4)])
  game.finish()
  assert_true(game.world.status == Won && game.screen.current() == Over)
  assert_true(game.shows("遅かった所: 電力"))
  game.click("retry")
  assert_eq((game.world.order, game.world.belts.length()), (0, 0))
}

///|
test "losing says what was missing, and the order can be tried again" {
  let game = playing()
  game.trace([(3, 3), (17, 3), (17, 5)])
  game.finish()
  game.click("accept")
  game.click("fast")
  game.finish()
  assert_true(game.screen.current() == Over && game.world.status == Lost)
  assert_true(game.review()[0].contains("あと 50個"))
  assert_true(game.review()[2].contains("「炉」を置きましょう"))
  game.click("next")
  assert_true(game.screen.current() == Play)
  assert_eq((game.world.order, game.world.trust), (1, 3))
  assert_true(game.world.belts.length() > 0)
}

///|
test "refusals say why" {
  let game = playing()
  let refused = (part : String) => {
    assert_true(game.notice.text() != "")
    assert_eq(
      (game.notice.text().contains(part), game.notice.text()),
      (true, game.notice.text()),
    )
    game.notice.clear()
  }
  game.trace([(8, 7), (8, 8)])
  game.trace([(8, 5), (9, 5)])
  refused("岩や水の上")
  game.trace([(3, 3), (17, 3), (17, 5)])
  game.wait(720)
  game.put("build_miner", 6, 6)
  refused("鉱石か石炭の上")
  // Whatever is left buys fewer than twenty cells after these two.
  game.trace([(5, 9), (18, 9), (18, 7)])
  game.trace([(0, 7), (17, 7)])
  let money = game.world.money
  game.trace([(0, 10), (0, 0), (13, 0)])
  refused("足りません")
  assert_eq(game.world.money, money)
}

///|
/// The shortest way to the last order, with the plainest factory.
fn last_order() -> Factory {
  let game = playing()
  let world = game.world
  let fill = () => {
    while world.status == Playing {
      world.step()
    }
    world.next_order()
  }
  world.lay([
    (3, 3),
    (4, 3),
    (5, 3),
    (6, 3),
    (7, 3),
    (8, 3),
    (9, 3),
    (10, 3),
    (11, 3),
    (12, 3),
    (13, 3),
    (14, 3),
    (15, 3),
    (16, 3),
    (17, 3),
    (17, 4),
    (17, 5),
  ])
  |> ignore
  fill()
  world.place(Furnace, 8, 3, 0) |> ignore
  fill()
  world.place(Assembler, 14, 3, 0) |> ignore
  world.place(Miner, 3, 8, 0) |> ignore
  let path = [(3, 8)]
  world.stretch(path, (14, 8))
  world.stretch(path, (14, 3))
  world.lay(path) |> ignore
  world.place(Furnace, 8, 8, 0) |> ignore
  fill()
  world.place(Assembler, 16, 3, 0) |> ignore
  world.place(Generator, 12, 10, 0) |> ignore
  world.place(Miner, 11, 10, 0) |> ignore
  let path = [(14, 6)]
  world.stretch(path, (16, 6))
  world.stretch(path, (16, 3))
  world.lay(path) |> ignore
  fill()
  world.events.clear()
  game
}

///|
test "everything can be inspected, turned and taken back" {
  let game = last_order()
  let world = game.world
  assert_eq(world.order, 4)
  let places = [
    ("build_miner", (2, 9)),
    ("build_furnace", (6, 10)),
    ("build_assembler", (10, 6)),
    ("build_generator", (12, 6)),
  ]
  for entry in places {
    let (id, at) = entry
    game.put(id, at.0, at.1)
    assert_eq(game.chosen, Some(at))
    game.check(over=id) |> ignore
    if id != "build_generator" {
      game.check(over="turn") |> ignore
      game.click("turn")
      game.click("drive")
      game.check() |> ignore
    }
  }
  game.trace([(10, 6)])
  for item in @sim.assembled {
    game.click(make_id(item))
    assert_true(
      game.chosen_machine() is Some(machine) && machine.product == item,
    )
    game.check() |> ignore
  }
  game.click("lay")
  for at in [(10, 3), (14, 6)] {
    game.trace([at])
    game.check() |> ignore
  }
  game.click("clear")
  let assets = world.money +
    world.belts.length() * @sim.belt_cost +
    world.machines.fold(init=0, (sum, machine) => sum + machine.spent)
  game.click("take")
  game.check() |> ignore
  for row in 0..<@sim.rows {
    game.trace(Array::makei(@sim.columns, column => (column, row)))
  }
  assert_eq((world.machines.length(), world.belts.length()), (0, 0))
  assert_true(world.money >= assets)
}

///|
test "the clock stands while paused, and building goes on" {
  let game = playing()
  game.click("pause")
  let clock = game.world.clock
  game.trace([(3, 3), (17, 3), (17, 5)])
  game.wait(60)
  assert_eq(game.world.clock, clock)
  assert_eq(game.world.belts.length(), 15)
  assert_true(game.shows("一時停止中"))
  game.click("pause")
  game.click("fast")
  let clock = game.world.clock
  game.wait(10)
  assert_eq(game.world.clock, clock + 40)
}
