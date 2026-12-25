///|
fn started() -> Twentyfold {
  let game = Twentyfold::new()
  game.run = None
  game
}

///|
/// Pictures never load in a test, so the title is stepped over.
fn embarked(difficulty~ : Int32 = 0) -> Twentyfold {
  let game = started()
  game.difficulty = difficulty
  game.embark()
  game
}

///|
fn current(game : Twentyfold) -> @sim.Run raise {
  guard game.run is Some(run) else { fail("no run") }
  run
}

///|
/// Go on from wherever the game is, the way a hurried player would.
fn advance(game : Twentyfold) -> Unit raise {
  let run = current(game)
  let first = (prefix : String) => {
    for i in 0..<30 {
      if @testing.offers(game, "\{prefix}\{i}") {
        return "\{prefix}\{i}"
      }
    }
    fail("nothing to choose among \{prefix}")
  }
  match game.screen.current() {
    Title => game.embark()
    Embark => @testing.press(game, "patron_1")
    Map => @testing.press(game, "node_\{run.paths()[0]}")
    Prepare => {
      for slot in 0..<run.shop.length() {
        if run.can_buy(slot) {
          @testing.press(game, "shop_\{slot}")
        }
      }
      @testing.press(game, "fight")
    }
    Fight => {
      game.speed = 4
      let mut frames = 0
      while !(game.battle is Some(battle) && battle.outcome is Some(_)) {
        @testing.wait(game, 40)
        @testing.look(game) |> ignore
        frames += 1
        assert_true(frames < 60)
      }
      @testing.wait(game, result_delay + 2)
      @testing.press(game, "proceed")
    }
    Spoils => @testing.press(game, first("offer_"))
    Camp => @testing.press(game, "evening_0")
    Event =>
      if run.stage is Told(tale) {
        @testing.wait(game, throw_ticks(tale))
        @testing.press(game, "next")
      } else {
        @testing.press(game, first("choice_"))
      }
    Merchant => @testing.press(game, "next")
    Over => ()
  }
}

///|
test "a whole run can be played with the buttons, and every screen reads well" {
  let seen : Array[String] = []
  for round in 0..<3 {
    let game = embarked(difficulty=round % 2)
    game.runs += round
    for _ in 0..<160 {
      let name = game.screen.id()
      if !seen.contains(name) {
        seen.push(name)
      }
      @testing.look(game) |> ignore
      if game.screen.current() == Over {
        break
      }
      advance(game)
    }
    assert_eq(game.screen.id(), "over")
    assert_true(game.record.best[round % 2] > 0)
    @testing.press(game, "retry")
    assert_eq(game.screen.id(), "embark")
  }
  for name in ["embark", "map", "prepare", "fight", "spoils", "camp", "over"] {
    assert_true(seen.contains(name))
  }
}

///|
/// A game that waits before its first battle.
fn preparing() -> Twentyfold raise {
  let game = embarked()
  advance(game)
  advance(game)
  assert_eq(game.screen.id(), "prepare")
  game
}

///|
test "a hero is moved with two clicks or one drag" {
  let game = preparing()
  let run = current(game)
  let hero = run.party[0]
  let from = hero.cell
  let to = @sim.cell_at(1, 4)
  let click = (cell : Int32) => {
    let (x, y) = cell_point(cell)
    let id = "cell_\{cell}"
    let press = { ..@kit.Frame::clicking(id), x, y, }
    @kit.Game::step(game, press)
    @kit.Game::step(game, {
      ..@kit.Frame::idle(),
      x,
      y,
      hover: id,
      drop: id,
      released: true,
    })
  }
  click(from)
  assert_true(game.held == Hero(hero.id))
  @testing.look(game) |> ignore
  click(to)
  assert_eq(hero.cell, to)
  assert_true(game.held is Nothing)
  // One movement from the board to the bench.
  let (x, y) = cell_point(to)
  let (x1, y1) = seat_point(3)
  @kit.Game::step(game, { ..@kit.Frame::clicking("cell_\{to}"), x, y, })
  @kit.Game::step(game, {
    ..@kit.Frame::idle(),
    x: x1,
    y: y1,
    down: true,
    hover: "seat_3",
  })
  @kit.Game::step(game, {
    ..@kit.Frame::idle(),
    x: x1,
    y: y1,
    hover: "seat_3",
    drop: "seat_3",
    released: true,
  })
  assert_eq((hero.cell, hero.seat), (-1, 3))
  assert_true(game.held is Nothing)
}

///|
test "a hero dropped on the tavern is sold" {
  let game = preparing()
  let run = current(game)
  let hero = run.party[0]
  let gold = run.gold
  game.held = Hero(hero.id)
  assert_true(@testing.offers(game, "sell"))
  @testing.press(game, "sell")
  assert_true(run.hero(hero.id) is None)
  assert_eq(run.gold, gold + @sim.worth(hero.kind, hero.stars))
}

///|
test "the board refuses heroes on the side of the foes" {
  let game = preparing()
  let run = current(game)
  let hero = run.party[0]
  let cell = hero.cell
  assert_false(game.place(run, hero.id, "cell_\{@sim.cell_at(6, 4)}"))
  assert_eq(hero.cell, cell)
  assert_true(game.notice.is_warning())
}

///|
test "leaving for the title keeps the run" {
  let game = preparing()
  let gold = current(game).gold
  @testing.press(game, "leave_run")
  assert_false(@testing.offers(game, "fight"))
  @testing.press(game, "stay")
  assert_eq(game.screen.id(), "prepare")
  @testing.press(game, "leave_run")
  @testing.press(game, "to_title")
  assert_eq(game.screen.id(), "title")
  assert_eq(current(game).gold, gold)
  @testing.click(game, "resume")
  // Only once the pictures are there.
  assert_eq(game.screen.id(), if loading() { "title" } else { "prepare" })
}

///|
test "winning opens the next difficulty" {
  let game = embarked(difficulty=1)
  let run = current(game)
  let open = game.record.open
  game.remember(run, true)
  assert_eq(game.record.open, open.max(2))
  assert_true(game.record.cleared[1] > 0)
}

///|
test "the chance shown is the share of faces that succeed" {
  assert_eq(chance(0, 11, false), 50)
  assert_eq(chance(4, 13, false), 60)
  assert_eq(chance(0, 11, true), 75)
  // A 20 always succeeds and a 1 never does.
  assert_eq(chance(0, 30, false), 5)
  assert_eq(chance(30, 5, false), 95)
}

///|
test "every screen of the declaration is one of the game" {
  let screens : Array[Screen] = [
    Title,
    Embark,
    Map,
    Prepare,
    Fight,
    Spoils,
    Camp,
    Event,
    Merchant,
    Over,
  ]
  let names = screens.map(screen => screen.id())
  for scene in @flow.definition().scenes {
    assert_true(names.contains(scene))
  }
  assert_eq(names.length(), @flow.definition().scenes.length())
}

///|
/// Watch the battle at hand to its end, without going on from its result.
fn see_out(game : Twentyfold) -> Unit raise {
  game.speed = 4
  for _ in 0..<60 {
    @testing.wait(game, 40)
  }
  guard game.battle is Some(battle) else { fail("no battle") }
  assert_true(battle.outcome is Some(_))
}

///|
/// The game at its next battle, on the last boss's doorstep. `growth` makes the
/// foes stronger, or feeble when it is below 0.
fn at_the_last_door(growth : Double) -> Twentyfold raise {
  let game = preparing()
  let saved = @json.parse(current(game).save())
  guard saved
    is Object(
      { "nodes": Array(nodes), "stage": Array([_, Object(foes)]), .. } as fields,
    ) else {
    fail("unexpected save")
  }
  fields["floor"] = Json::number((@sim.floors - 1).to_double())
  fields["at"] = Json::number((nodes.length() - 1).to_double())
  fields["fate"] = Json::number(1)
  foes["place"] = Json::string("Boss")
  foes["health"] = Json::number(growth)
  foes["damage"] = Json::number(growth)
  guard @sim.Run::restore(saved.stringify()) is Some(run) else {
    fail("cannot restore")
  }
  game.run = Some(run)
  game
}

///|
test "the end of a run is kept as soon as its last battle is decided" {
  for growth in [-95.0, 900.0] {
    let won = growth < 0.0
    let game = at_the_last_door(growth)
    let cleared = game.record.cleared[0]
    @testing.press(game, "fight")
    see_out(game)
    assert_true(current(game).stage is Ended(end) && end == won)
    assert_eq(game.record.cleared[0], cleared + won.to_int())
    assert_eq(@kit.load(run_key), "")
    // The finished run does not come back.
    @testing.press(game, "proceed")
    assert_eq(game.screen.id(), "over")
    @testing.press(game, "title")
    assert_true(game.run is None)
    assert_eq(game.record.cleared[0], cleared + won.to_int())
  }
}

///|
test "a battle can be left for the title and begun again" {
  let game = preparing()
  @testing.press(game, "fight")
  @testing.wait(game, 30)
  @testing.press(game, "leave_run")
  @testing.press(game, "to_title")
  assert_eq(game.screen.id(), "title")
  assert_true(current(game).stage is Prepare(_))
}

///|
test "Enter on the title goes on with the run there is" {
  let game = started()
  let keyed = () => {
    let canvas = @kit.Canvas::new()
    game.draw_departures(canvas, 0.0) |> ignore
    canvas
    .spots()
    .iter()
    .filter(spot => spot.hotkey == Some(@kit.Key::Enter))
    .map(spot => spot.id)
    .collect()
  }
  assert_eq(keyed(), ["start"])
  game.run = Some(@sim.Run::new(3, difficulty=0))
  assert_eq(keyed(), ["resume"])
}

///|
test "everything in a full bag can be reached" {
  let game = preparing()
  let run = current(game)
  run.bag.clear()
  assert_false(@testing.offers(game, "turn_bag"))
  for i in 0..<(bag_page * 2 + 1) {
    run.bag.push(i % @sim.rune_count)
  }
  let seen : Array[Int32] = []
  for _ in 0..<3 {
    for spot in @testing.look(game).spots() {
      if @kit.spot_numbers(spot.id, "bag_") is [index] {
        seen.push(index)
      }
    }
    @testing.press(game, "turn_bag")
  }
  assert_eq(seen, Array::makei(run.bag.length(), i => i))
  assert_eq(game.bag_shown, 0)
  // Giving things away on the last page leads back to one that is left.
  game.bag_shown = 2
  run.bag.pop() |> ignore
  assert_true(@testing.offers(game, "bag_\{bag_page}"))
}

///|
test "the card of a foe shows the hit points it will have" {
  let saved = at_the_last_door(40.0)
  guard current(saved).stage is Prepare(foes) else { fail("no foes") }
  @testing.press(saved, "fight")
  guard saved.battle is Some(battle) else { fail("no battle") }
  let shown = foes.posts.map(post => foe_sketch(foes, post).hp)
  let real = battle.living(Theirs).map(one => one.max_hp.to_string())
  assert_eq(shown, real)
}

///|
test "a press takes the hex it is drawn in" {
  let canvas = @kit.Canvas::new()
  cell_areas(canvas)
  let mut wrong = 0
  for cell in 0..<@sim.cells {
    let (x, y) = cell_point(cell)
    // Just inside every corner of the hex.
    for corner in hex_points(x, y, 0.97) {
      guard canvas.spot_at(corner.0, corner.1) is Some(spot) else {
        fail("nothing at a corner of cell_\{cell}")
      }
      assert_eq(pointed_cell(spot.id, corner.0, corner.1), "cell_\{cell}")
      wrong += (spot.id != "cell_\{cell}").to_int()
    }
    assert_eq(pointed_cell("cell_\{cell}", -1.0, -1.0), "cell_\{cell}")
  }
  // The rectangles alone would not do.
  assert_true(wrong > 0)
  assert_eq(pointed_cell("seat_3", 10.0, 10.0), "seat_3")
}
