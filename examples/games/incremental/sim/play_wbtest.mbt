///|
/// A player with habits: how often the net is thrown and how well, what is
/// bought, and which choices are taken.
priv struct Habits {
  /// Ticks between throws; 0 never throws.
  throw_gap : Int32
  /// Pixels the net lands off the chosen spot.
  slip : Double
  /// Ticks between two purchases.
  buy_gap : Int32
  buys : Buys
  style : Style
  lens : Lens
  port : Port?
}

///|
priv enum Buys {
  Nothing
  Cheapest
  /// The thing that pays itself back first, saving up when a part of the
  /// lighthouse is close.
  Payback
  Only(Good)
  /// Whatever the dice say, and dawns whenever one is allowed.
  Anything
}

///|
fn usual() -> Habits {
  {
    throw_gap: 50,
    slip: 12.0,
    buy_gap: 30,
    buys: Payback,
    style: Hands,
    lens: Meteors,
    port: None,
  }
}

///|
/// Throws half as often and misses its aim by more.
fn clumsy() -> Habits {
  { ..usual(), throw_gap: 110, slip: 25.0, buy_gap: 120, }
}

///|
priv struct Record {
  world : World
  /// Seconds each stretch lasted in which nothing at all could be bought.
  waits : Array[Double]
  /// Length and stardust of the first night.
  mut first_night : (Int32, Double)
  /// Ticks the second night needed to gather as much as the first.
  mut caught_up : Int32
}

///|
/// The best throw at any star, by a player who looks at its neighbours.
fn World::aim(self : World) -> (Double, Double)? {
  let mut best : (Double, Double)? = None
  let mut top = 0.0
  for star in self.stars {
    if star.y > 0.0 && star.x > 0.0 {
      let (x, y) = (star.x + 6.0, star.y + 6.0)
      let found = self.preview(x, y)
      if found.gain > top {
        top = found.gain
        best = Some((x, y))
      }
    }
  }
  best
}

///|
/// What to buy next under a rule that ranks goods, lowest first.
fn World::rank(self : World, score : (Good) -> Double) -> Good? {
  let mut best : Good? = None
  let mut low = 1.0e30
  for good in goods {
    if self.unlocked(good) && self.count(good) < good.limit() {
      let score = score(good)
      if score < low {
        low = score
        best = Some(good)
      }
    }
  }
  best
}

///|
fn World::shop(self : World, buys : Buys, rng : @random.Rng) -> Bool {
  match buys {
    Nothing => false
    Cheapest =>
      self.build_floor() ||
      (self.rank(good => self.cost(good)) is Some(good) && self.buy(good))
    Only(good) => self.build_floor() || self.buy(good)
    Anything => {
      if rng.below(20) == 0 && self.dawn() {
        return true
      }
      self.build_floor() || self.buy(goods[rng.below(goods.length())])
    }
    Payback => {
      if self.build_floor() {
        return true
      }
      fn payback(good : Good) {
        let gain = self.gain(good)
        if gain <= 0.0 {
          1.0e31
        } else {
          self.cost(good) / gain
        }
      }

      guard self.rank(good => {
          payback(good) + self.wait_for(self.cost(good)).unwrap_or(1.0e6)
        })
        is Some(good) else {
        return false
      }
      let floor_wait = if self.needs_dawn() {
        1.0e6
      } else {
        self.wait_for(floors[self.floor]).unwrap_or(1.0e6)
      }
      (floor_wait > 30.0 || payback(good) < floor_wait) && self.buy(good)
    }
  }
}

///|
fn World::anything_to_buy(self : World) -> Bool {
  goods.iter().any(good => self.buy_problem(good) == "") ||
  self.floor_problem() == ""
}

///|
/// Play until the lamp is lit or `minutes` have passed. The first dawn is taken
/// as soon as the lens needs it.
fn play(seed : Int32, habits : Habits, minutes~ : Int32) -> Record {
  let world = World::new(seed)
  let rng = @random.Rng::new(seed + 1000)
  let record = { world, waits: [], first_night: (0, 0.0), caught_up: 0, }
  let mut waiting = 0
  while !world.done() && world.ticks < minutes * 3600 {
    world.choose_style(habits.style)
    world.choose_lens(habits.lens)
    if habits.throw_gap > 0 &&
      world.ticks % habits.throw_gap == 0 &&
      world.aim() is Some((x, y)) {
      let slip = habits.slip
      world.throw_net(
        x + rng.between(-slip, slip),
        y + rng.between(-slip, slip),
      )
      |> ignore
    }
    if world.ticks % habits.buy_gap == 0 {
      world.shop(habits.buys, rng) |> ignore
    }
    if world.anything_to_buy() {
      if waiting > 0 {
        record.waits.push(waiting.to_double() / 60.0)
      }
      waiting = 0
    } else {
      waiting += 1
    }
    world.sail(
      habits.port.unwrap_or(if world.charts >= 2 { Comet } else { Moon }),
    )
    |> ignore
    if world.needs_dawn() {
      record.first_night = (world.night_ticks, world.gathered)
      world.dawn() |> ignore
    }
    if world.night == 2 &&
      record.caught_up == 0 &&
      world.gathered >= record.first_night.1 {
      record.caught_up = world.night_ticks
    }
    world.step()
    world.events.clear()
  }
  record
}

///|
let seeds : Int32 = 8

///|
fn runs(habits : Habits, minutes~ : Int32 = 30) -> Array[Record] {
  Array::makei(seeds, i => play(i + 1, habits, minutes~))
}

///|
/// Mean finish time in seconds. Fails if any run does not finish.
fn finish(runs : Array[Record]) -> Double raise {
  for run in runs {
    assert_true(run.world.done())
  }
  runs.fold(init=0.0, (sum, run) => sum + run.world.ticks.to_double() / 60.0) /
  runs.length().to_double()
}

///|
/// Longest and 95th percentile of the seconds with nothing to buy.
fn waits(runs : Array[Record]) -> (Double, Double) {
  let sorted = runs.map(run => run.waits).flatten()
  sorted.sort()
  (sorted[sorted.length() - 1], sorted[sorted.length() * 95 / 100])
}

///|
fn ways() -> Array[(Style, Lens)] {
  [(Hands, Meteors), (Hands, Harbor), (Gears, Meteors), (Gears, Harbor)]
}

///|
test "every pair of choices finishes in 8 to 13 minutes, and close together" {
  for habits in [usual(), clumsy()] {
    let times = ways().map(way => {
      let (style, lens) = way
      runs({ ..habits, style, lens, })
    })
    let mut fast = 1.0e9
    let mut slow = 0.0
    for group in times {
      let mean = finish(group)
      assert_true(mean > 480.0 && mean < 780.0)
      fast = fast.min(mean)
      slow = slow.max(mean)
    }
    assert_true(slow < fast * 1.2)
  }
}

///|
test "someone who throws is never left waiting long for the next purchase" {
  for habits in [usual(), clumsy()] {
    for way in ways() {
      let (style, lens) = way
      let (longest, most) = waits(runs({ ..habits, style, lens, }))
      assert_true(longest < 10.0)
      assert_true(most < 6.0)
    }
  }
  // Buying the cheapest thing keeps all prices level, which is the worst case.
  let (longest, most) = waits(runs({ ..usual(), buys: Cheapest, }))
  assert_true(longest < 25.0)
  assert_true(most < 10.0)
}

///|
test "each port is a way to the end" {
  let times : Array[Double] = []
  for port in ports {
    times.push(finish(runs({ ..usual(), port: Some(port), })))
  }
  for time in times {
    assert_true(time < times[1] * 1.2 && time > times[1] * 0.8)
  }
}

///|
test "careless play gets there late, or never" {
  let good = finish(runs(usual()))
  // Random purchases and dawns: slower, but nothing can be bought that blocks
  // the way.
  for style in [Hands, Gears] {
    let random = runs({ ..usual(), buys: Anything, style, }, minutes=40)
    assert_true(finish(random) > good * 1.3)
  }
  // One kind of thing only.
  for only in [Helper, Cloth] {
    assert_true(
      finish(runs({ ..usual(), buys: Only(only), }, minutes=60)) > good * 2.0,
    )
  }
  // No purchases: an hour of throwing is not even the first part of it.
  for run in runs({ ..usual(), buys: Nothing, }, minutes=60) {
    assert_eq(run.world.floor, 0)
  }
  // No throws: without the first ten stars nothing ever starts.
  for run in runs({ ..usual(), throw_gap: 0, }, minutes=60) {
    assert_eq(run.world.gathered, 0.0)
  }
}

///|
test "the second night catches up with the first in a third of the time" {
  for run in runs(usual()) {
    assert_true(run.caught_up > 0)
    assert_true(run.caught_up * 3 < run.first_night.0)
  }
}
