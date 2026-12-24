///|
/// Someone at the screen: presses only what is drawn, enabled and uncovered.
priv struct Guest {
  farm : Farm
  /// Hints seen on the way.
  hints : Array[String]
}

///|
/// The first press starts the game; the seed is fixed so that runs repeat.
fn Guest::new(seed : Int32) -> Guest raise {
  let farm = Farm::new()
  let guest = { farm, hints: [], }
  guest.press("start")
  farm.world = @sim.World::new(seed)
  guest
}

///|
/// Every string on screen must have its letters, and hints must fit the bar.
fn Guest::look(self : Guest) -> @kit.Canvas raise {
  let canvas = @kit.Canvas::new(pointer=(300.0, 250.0))
  @kit.Game::draw(self.farm, canvas)
  for text in canvas.texts() {
    assert_eq((@kit.missing_glyphs(text), text), ("", text))
  }
  if self.farm.screen.current() == Play {
    let hint = self.farm.hint()
    if !self.hints.contains(hint) {
      self.hints.push(hint)
      assert_true(@kit.wrap(hint, 690.0).length() <= 2)
    }
  }
  canvas
}

///|
fn Guest::press(self : Guest, id : String) -> Unit raise {
  let canvas = self.look()
  guard canvas.spots().iter().find_first(spot => spot.id == id) is Some(spot) else {
    fail("no \{id} on screen")
  }
  assert_true(spot.enabled)
  let (x, y) = (spot.x + spot.w / 2.0, spot.y + spot.h / 2.0)
  assert_eq(canvas.spot_at(x, y).unwrap().id, id)
  @kit.Game::step(self.farm, { ..@kit.Frame::clicking(id), x, y, })
  self.rest()
}

///|
/// Whether a button can be pressed now.
fn Guest::offers(self : Guest, id : String) -> Bool raise {
  self.look().spots().iter().any(spot => spot.id == id && spot.enabled)
}

///|
fn Guest::touch(self : Guest, x : Int32, y : Int32) -> Unit {
  let (px, py) = to_screen(x, y)
  @kit.Game::step(self.farm, { ..@kit.Frame::clicking("board"), x: px, y: py, })
  self.rest()
}

///|
/// Let the hero finish what was asked.
fn Guest::rest(self : Guest) -> Unit {
  let farm = self.farm
  for _ in 0..<2000 {
    if farm.errands.length() == 0 &&
      !farm.homing &&
      farm.fade == 0 &&
      farm.wait == 0 {
      break
    }
    @kit.Game::step(farm, @kit.Frame::idle())
  }
}

///|
fn Guest::touch_all(self : Guest, want : (Int32, Int32) -> Bool) -> Unit {
  for y in 0..<@sim.rows {
    for i in 0..<@sim.columns {
      // Back and forth, as a hand would go.
      let x = if y % 2 == 0 { i } else { @sim.columns - 1 - i }
      if want(x, y) && self.farm.window is Closed {
        self.touch(x, y)
      }
    }
  }
}

///|
/// The middle of a block of nine, kept for a sprinkler.
fn middle(x : Int32, y : Int32) -> Bool {
  x % 3 == 0 && (y == 5 || y == 8)
}

///|
fn Guest::water(self : Guest) -> Unit {
  let world = self.farm.world
  self.touch_all((x, y) => {
    @sim.ground(x, y) == Soil &&
    world.plot(x, y).thirsty() &&
    world.stamina >= world.water_cost()
  })
}

///|
fn Guest::shop(self : Guest) -> Unit raise {
  let world = self.farm.world
  self.touch(12, 6)
  if self.offers("sell") {
    self.press("sell")
  }
  if self.offers("tab_tools") {
    self.press("tab_tools")
    let mut sprinklers = world.count_plots(plot => plot.sprinkler)
    while sprinklers < 3 && world.day < 9 && self.offers("buy_sprinkler") {
      self.press("buy_sprinkler")
      sprinklers += 1
    }
    if world.day <= 8 && world.money >= 180 {
      for id in ["buy_coop", "buy_hen", "buy_hen", "buy_hen"] {
        if self.offers(id) {
          self.press(id)
        }
      }
    }
    self.press("tab_seeds")
  }
  let watered = 8 *
    (world.sprinklers + world.count_plots(plot => plot.sprinkler))
  let growing = world.count_plots(plot => plot.crop is Some(_))
  let mut room = (watered + 10 - growing).min(world.plantable())
  // A few strawberries for the days when nothing else is ripe.
  for _ in 0..<2 {
    if room > 0 && world.day <= 7 && self.offers("buy_strawberry_1") {
      self.press("buy_strawberry_1")
      room -= 1
    }
  }
  for name in ["pumpkin", "potato", "turnip", "radish"] {
    while room > 0 && self.offers("buy_\{name}_1") {
      if room >= 5 && self.offers("buy_\{name}_5") {
        self.press("buy_\{name}_5")
        room -= 5
      } else {
        self.press("buy_\{name}_1")
        room -= 1
      }
    }
  }
  self.press("close")
}

///|
fn Guest::sow(self : Guest) -> Unit raise {
  let world = self.farm.world
  for crop in @sim.crops {
    if world.seed_count(crop) == 0 {
      continue
    }
    self.press(hand_id(Seed(crop)))
    for tidy in [true, false] {
      self.touch_all((x, y) => {
        @sim.ground(x, y) == Soil &&
        !middle(x, y) &&
        world.plot(x, y).crop is None &&
        !world.plot(x, y).tilled &&
        world.covered(x, y) == tidy &&
        world.count_plots(plot => plot.tilled && plot.crop is None) <
        world.seed_count(crop) &&
        world.stamina >= 8
      })
    }
    self.touch_all((x, y) => {
      world.plot(x, y).tilled &&
      !middle(x, y) &&
      world.plot(x, y).crop is None &&
      world.seed_count(crop) > 0 &&
      world.stamina > 0
    })
    self.water()
  }
}

///|
/// Eggs in, grass out, when there is either.
fn Guest::tend(self : Guest) -> Unit {
  let world = self.farm.world
  if world.task_at(7, 1, self.farm.hand) is Some({ problem: "", .. }) {
    self.touch(7, 1)
  }
}

///|
fn Guest::mine(self : Guest) -> Unit raise {
  let world = self.farm.world
  self.touch(15, 1)
  self.press("floor_1")
  for ;; {
    let mut best = (-1, -1)
    let mut least = world.stamina + 1
    for y in 0..<@sim.rows {
      for x in 0..<@sim.columns {
        if world.cave().unwrap().at(x, y) is Ore(_) &&
          world.dig_plan(x, y) is Some((_, cost)) &&
          cost < least {
          least = cost
          best = (x, y)
        }
      }
    }
    if best.0 < 0 || world.minute > 1000 {
      break
    }
    self.touch(best.0, best.1)
  }
}

///|
/// One day of a player who follows the hints.
fn Guest::day(self : Guest) -> Unit raise {
  let world = self.farm.world
  self.touch_all((x, y) => @sim.ground(x, y) == Soil && world.plot(x, y).ripe())
  self.water()
  self.tend()
  if world.day >= @sim.shop_opens {
    self.shop()
  }
  for block in [(3, 5), (6, 5), (9, 5)] {
    if world.sprinklers > 0 && !world.plot(block.0, block.1).sprinkler {
      self.press("hand_sprinkler")
      self.touch(block.0, block.1)
    }
  }
  self.sow()
  self.touch_all((x, y) => world.has_grass(x, y) && world.stamina > 0)
  self.tend()
  if world.day >= @sim.mine_opens && world.day < 8 && world.stamina >= 12 {
    self.mine()
  }
  self.press("home")
  if self.farm.window is Bedtime {
    self.press("sleep")
  }
}

///|
test "a guest who follows the hints buys the valley by clicks alone" {
  let guest = Guest::new(1)
  for _ in 0..<@sim.last_day {
    guest.day()
    assert_true(guest.farm.window is Evening(_))
    guest.press("next")
    if guest.farm.screen.current() == Over {
      break
    }
    if guest.farm.window is News {
      guest.press("ok")
    }
  }
  guest.look() |> ignore
  assert_true(guest.farm.world.status == Won)
  // The run went through all that the valley offers.
  assert_true(guest.farm.world.books.any(book => book.earned[2] > 0))
  assert_true(guest.farm.world.count_plots(plot => plot.sprinkler) == 3)
  assert_true(guest.hints.length() > 20)
}

///|
/// Sleep through the days that are left.
fn Guest::doze(self : Guest) -> Unit raise {
  while self.farm.screen.current() == Play {
    if self.farm.window is News {
      self.press("ok")
    }
    self.press("home")
    if self.farm.window is Bedtime {
      self.press("sleep")
    }
    self.press("next")
  }
}

///|
test "doing nothing loses, the result says why, and it can be retried" {
  let guest = Guest::new(2)
  guest.doze()
  let farm = guest.farm
  assert_true(farm.world.status == Lost)
  assert_true(
    farm.review().any(line => line.contains("使わずに寝た体力")),
  )
  guest.press("retry")
  assert_true(farm.screen.current() == Play && farm.world.day == 1)
}

///|
test "the first plants are sown and watered from the keyboard" {
  let guest = Guest::new(3)
  let farm = guest.farm
  fn tap(key : @kit.Key) {
    @kit.Game::step(farm, @kit.Frame::typing(key))
    guest.rest()
  }

  // The hero starts at the door; the tilled soil is one step down.
  tap(Down)
  assert_eq(farm.key_target(), (3, 4))
  tap(Space)
  assert_true(farm.world.plot(3, 4).crop is Some(Radish))
  tap(Space)
  assert_true(farm.world.plot(3, 4).wet)
  tap(Left)
  assert_eq(farm.key_target(), (2, 4))
  assert_true(farm.faces_left)
  guest.look() |> ignore
}

///|
test "a drag repeats the first job over tilled soil only" {
  let guest = Guest::new(1)
  let farm = guest.farm
  for i, spot in [(2, 4), (3, 4), (4, 4), (5, 4)] {
    let (x, y) = to_screen(spot.0, spot.1)
    let click = if i == 0 { "board" } else { "" }
    @kit.Game::step(farm, {
      ..@kit.Frame::clicking(click),
      hover: "board",
      down: true,
      x,
      y,
    })
  }
  guest.rest()
  assert_eq(farm.world.count_plots(plot => plot.crop is Some(_)), 3)
  assert_eq(farm.world.count_plots(plot => plot.tilled), 8)
}

///|
test "closed places say when they open" {
  let guest = Guest::new(1)
  for
    place in [
      (12, 6, "店は明日から"),
      (15, 1, "3日目"),
      (7, 1, "6日目"),
    ] {
    guest.touch(place.0, place.1)
    assert_true(guest.farm.notice.text().contains(place.2))
  }
}

///|
test "going to bed with dry plants asks first" {
  let guest = Guest::new(1)
  guest.touch(2, 4)
  guest.press("home")
  assert_true(guest.farm.window is Bedtime)
  guest.press("stay")
  guest.touch(2, 4)
  guest.press("home")
  assert_true(guest.farm.window is Evening(_))
}

///|
test "running out of daylight ends the day outside" {
  let guest = Guest::new(1)
  let farm = guest.farm
  while farm.window is Closed {
    guest.touch(1, 4)
    guest.touch(1, 9)
  }
  assert_true(farm.window is Evening({ late: true, .. }))
  assert_eq(farm.world.stamina, @sim.tired_stamina)
  guest.look() |> ignore
}
