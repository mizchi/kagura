///|
/// A way of playing, for measuring how hard the valley is.
priv struct Policy {
  /// Seeds this policy would sow today, best first by its own taste.
  likes : (World) -> Array[Crop]
  /// Most plants to keep alive with the watering can.
  by_hand : Int32
  sprinklers : Int32
  /// Buys the better can and pickaxe.
  tools : Bool
  hens : Int32
  mines : Bool
}

///|
/// The crops that still fit the days left, by profit per night.
fn thoughtful(world : World) -> Array[Crop] {
  fn rate(crop : Crop) {
    let info = crop.info()
    let span = info.nights + (crop.pickings(world.day) - 1) * info.again
    crop.profit(world.day) * 100 / span
  }

  let list = crops.filter(crop => {
    crop.finishes(world.day) && world.day >= crop.info().opens
  })
  list.sort_by((a, b) => rate(b) - rate(a))
  list
}

///|
/// Everything the game offers, all at once.
let everything : Policy = {
  likes: thoughtful,
  by_hand: 16,
  sprinklers: 4,
  tools: true,
  hens: 4,
  mines: true,
}

///|
/// A small field, two sprinklers and the mine; no hens and no better tools.
let two_sprinklers : Policy = {
  likes: thoughtful,
  by_hand: 10,
  sprinklers: 2,
  tools: false,
  hens: 0,
  mines: true,
}

///|
/// Repeat small steps until the target is dealt with.
fn World::go(self : World, x : Int32, y : Int32, hand : Hand) -> Step {
  for _ in 0..<400 {
    match self.advance(x, y, hand) {
      Walked => ()
      Worked(Break(_)) if !self.walkable(x, y) => ()
      step => return step
    }
  }
  abort("never arrived")
}

///|
fn World::visit(self : World, building : Ground) -> Step {
  for y in 0..<grid.rows {
    for x in 0..<grid.columns {
      if ground(x, y) == building {
        return self.go(x, y, SprinklerInHand)
      }
    }
  }
  abort("no such building")
}

///|
/// The wanted cell with the shortest walk, if its job can be done now.
fn World::nearest(
  self : World,
  hand : Hand,
  want : (Int32, Int32) -> Bool,
) -> (Int32, Int32)? {
  let mut best : (Int32, Int32)? = None
  let mut least = 1000
  for y in 0..<grid.rows {
    for x in 0..<grid.columns {
      let far = (x - self.x).abs() + (y - self.y).abs()
      if far < least &&
        want(x, y) &&
        self.task_at(x, y, hand) is Some(task) &&
        task.problem == "" {
        least = far
        best = Some((x, y))
      }
    }
  }
  best
}

///|
fn World::sweep(
  self : World,
  hand : Hand,
  want : (Int32, Int32) -> Bool,
) -> Unit {
  while self.nearest(hand, want) is Some((x, y)) {
    if !(self.go(x, y, hand) is Worked(_)) {
      break
    }
  }
}

///|
/// Free for a plant. The middles of six blocks of nine wait for sprinklers.
fn World::free_plot(self : World, x : Int32, y : Int32) -> Bool {
  ground(x, y) == Soil &&
  self.plot(x, y).crop is None &&
  !self.plot(x, y).sprinkler &&
  !(x % 3 == 0 && (y == 5 || y == 8))
}

///|
fn World::water_all(self : World) -> Unit {
  self.sweep(Seed(Radish), (x, y) => {
    ground(x, y) == Soil && self.plot(x, y).thirsty()
  })
}

///|
fn World::sprinklers_owned(self : World) -> Int32 {
  self.sprinklers + self.count_plots(plot => plot.sprinkler)
}

///|
fn World::live_day(self : World, policy : Policy) -> Unit {
  self.sweep(Seed(Radish), (x, y) => {
    ground(x, y) == Soil && self.plot(x, y).ripe()
  })
  self.water_all()
  if self.coop {
    self.visit(Coop) |> ignore
  }
  if self.shop_open() {
    self.visit(Shop) |> ignore
    self.sell_basket() |> ignore
    self.invest(policy)
    self.buy_for(policy)
  }
  for middle in [(3, 5), (6, 5), (9, 5), (3, 8), (6, 8), (9, 8)] {
    if self.sprinklers > 0 && !self.plot(middle.0, middle.1).sprinkler {
      self.go(middle.0, middle.1, SprinklerInHand) |> ignore
    }
  }
  self.sow_all()
  self.sweep(Seed(Radish), (x, y) => self.has_grass(x, y))
  if policy.mines && self.day >= mine_opens && self.stamina >= 12 {
    let copper = self.day < 9 &&
      self.sprinklers_owned() + self.good_count(Copper) / 2 < policy.sprinklers
    self.dig_out(copper)
  }
  if !self.night() {
    self.visit(House) |> ignore
  }
}

///|
fn World::invest(self : World, policy : Policy) -> Unit {
  while self.sprinklers_owned() < policy.sprinklers &&
        self.day <= last_day - 3 &&
        self.buy_ware(Sprinkler) {

  }
  if policy.tools && self.day <= 8 {
    self.buy_ware(WateringCan) |> ignore
    if self.sprinklers_owned() >= policy.sprinklers {
      self.buy_ware(Pickaxe) |> ignore
    }
  }
  if policy.hens > 0 && self.day <= 8 && self.money > 400 {
    self.buy_ware(Coop) |> ignore
    while self.hens < policy.hens && self.buy_ware(Hen) {

    }
  }
}

///|
/// Buy seeds for the room there is: cells a sprinkler reaches, and as many
/// more as the can keeps up with.
fn World::buy_for(self : World, policy : Policy) -> Unit {
  let mut reached = self.sprinklers * 8
  for y in 0..<grid.rows {
    for x in 0..<grid.columns {
      if self.free_plot(x, y) && self.covered(x, y) {
        reached += 1
      }
    }
  }
  let room = reached + (policy.by_hand - self.hand_watered()).max(0)
  let options = (policy.likes)(self)
  let left = room.min(self.plantable()) - sum(self.seeds)
  if options.length() == 0 {
    return
  }
  let cheapest = options.fold(init=1000, (low, crop) => {
    low.min(crop.info().seed)
  })
  for rest = left - 1; rest >= 0; rest = rest - 1 {
    // Pay for a better seed only when the rest of the room can still be filled.
    let crop = options
      .iter()
      .find_first(crop => self.money - crop.info().seed >= rest * cheapest)
      .unwrap_or(options[options.length() - 1])
    if !self.buy_seeds(crop, 1) {
      break
    }
  }
}

///|
fn sum(values : Array[Int32]) -> Int32 {
  values.fold(init=0, (total, value) => total + value)
}

///|
fn World::sow_all(self : World) -> Unit {
  for crop in crops {
    let hand = Seed(crop)
    while self.seed_count(crop) > 0 {
      // Covered and tilled ground first, bare soil last.
      let mut spot : (Int32, Int32)? = None
      for wish in [(true, true), (false, true), (true, false), (false, false)] {
        if spot is None {
          spot = self.nearest(hand, (x, y) => {
            self.free_plot(x, y) &&
            (self.plot(x, y).tilled || !wish.0) &&
            (self.covered(x, y) || !wish.1)
          })
        }
      }
      guard spot is Some((x, y)) else { break }
      if !self.plot(x, y).tilled {
        self.go(x, y, hand) |> ignore
      }
      if !(self.go(x, y, hand) is Worked(Sow(_))) {
        break
      }
      self.water_all()
    }
  }
}

///|
/// Take ores in order of worth per stamina, copper first while sprinklers need
/// it, and leave in time.
fn World::dig_out(self : World, copper : Bool) -> Unit {
  if self.visit(MineMouth) != AtDoor(MineMouth) {
    return
  }
  self.enter(if copper { 1 } else { self.deepest })
  for ;; {
    let mut best : (Int32, Int32)? = None
    let mut worth = 0.0
    for y in 0..<grid.rows {
      for x in 0..<grid.columns {
        let value = match self.cave().unwrap().at(x, y) {
          Ore(Copper) if copper => 90
          Ore(good) => good.price()
          Stairs => if copper { 10 } else { 100 }
          _ => continue
        }
        guard self.dig_plan(x, y) is Some((path, cost)) else { continue }
        let rate = value.to_double() / (cost + path.length()).to_double()
        if rate > worth &&
          cost <= self.stamina &&
          self.minute + path.length() * 12 + self.minutes_home() < day_end - 40 {
          worth = rate
          best = Some((x, y))
        }
      }
    }
    guard best is Some((x, y)) else { break }
    self.go(x, y, SprinklerInHand) |> ignore
  }
  self.go(cave_exit.0, cave_exit.1, SprinklerInHand) |> ignore
}

///|
fn play(seed : Int32, policy : Policy) -> World {
  let world = World::new(seed)
  while world.status == Playing {
    world.live_day(policy)
    world.sleep() |> ignore
  }
  world
}

///|
let trials : Int32 = 20

///|
fn play_all(policy : Policy) -> Array[World] {
  Array::makei(trials, i => play(i + 1, policy))
}

///|
fn wins(worlds : Array[World]) -> Int32 {
  worlds.filter(world => world.status == Won).length()
}

///|
/// Percent of all stamina that went into the watering can.
fn watering_share(worlds : Array[World]) -> Int32 {
  let mut water = 0
  let mut all = 0
  for world in worlds {
    for book in world.books {
      water += book.effort[chores.search(Watering).unwrap()]
      all += sum(book.effort)
    }
  }
  water * 100 / all
}

///|
fn finish_days(worlds : Array[World]) -> Int32 {
  sum(worlds.map(world => world.day))
}

///|
test "reinvesting in crops and one helper buys the valley" {
  assert_eq(wins(play_all(everything)), trials)
  assert_eq(wins(play_all({ ..everything, hens: 0, })), trials)
  assert_eq(wins(play_all(two_sprinklers)), trials)
  assert_eq(
    wins(play_all({ ..two_sprinklers, sprinklers: 0, by_hand: 12, })),
    trials,
  )
}

///|
test "one habit alone never buys the valley" {
  let field : Policy = { ..two_sprinklers, sprinklers: 0, mines: false, }
  let habits : Array[Policy] = [
    { ..field, by_hand: 20, likes: _ => [Radish], },
    { ..field, by_hand: 20, likes: _ => [Turnip], },
    { ..field, by_hand: 8, },
    { ..field, by_hand: 14, },
    { ..field, by_hand: 0, likes: _ => [], },
    { ..two_sprinklers, sprinklers: 0, by_hand: 0, likes: _ => [], },
  ]
  for habit in habits {
    assert_eq(wins(play_all(habit)), 0)
  }
}

///|
test "sprinklers move stamina out of watering and finish sooner" {
  let with_them = play_all(everything)
  let without = play_all({ ..everything, sprinklers: 0, by_hand: 24, })
  assert_true(watering_share(with_them) + 10 <= watering_share(without))
  assert_true(finish_days(with_them) < finish_days(without))
}
