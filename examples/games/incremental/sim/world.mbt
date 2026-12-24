///|
/// What happened during the last steps, for sound and effects. The view drains
/// it; the rules never read it.
pub(all) enum Event {
  Caught(Double, Double, Catch)
  /// Where, and how long a chain it ended.
  Missed(Double, Double, Int32)
  /// Machine number `slot` of a kind came home with this much.
  Delivered(Good, Int32, Double)
  MeteorCame
  Bought(Good)
  Built(Int32)
  Returned(Voyage, Haul)
  Dawned(Int32)
}

///|
/// A ship on its way.
pub(all) struct Voyage {
  port : Port
  mut left : Int32
  total : Int32
}

///|
pub(all) struct Haul {
  success : Bool
  stones : Int32
  dust : Double
}

///|
pub struct World {
  /// Stardust in hand.
  mut dust : Double
  /// Stardust gathered this night, spent or not.
  mut gathered : Double
  /// The most gathered in one finished night. Star seeds are counted from this.
  mut best : Double
  priv owned : Array[Int32]
  /// Parts of the lighthouse built.
  mut floor : Int32
  mut style : Style?
  mut lens : Lens?
  mut seeds : Int32
  mut stones : Int32
  mut charts : Int32
  mut night : Int32
  mut voyage : Voyage?
  /// Play time, windows excluded.
  mut ticks : Int32
  mut night_ticks : Int32
  mut chain : Int32
  /// Ticks until the net can be thrown again.
  mut winding : Int32
  /// Ticks of double speed left for the machines.
  mut rush : Int32
  /// Recent stardust per second from the net.
  mut hand_rate : Double
  stars : Array[Star]
  /// Progress of each visible machine through its round trip, 0 to 1.
  trips : Array[Array[Double]]
  events : Array[Event]
  /// `gathered` at every tenth second of this night, and of the last one.
  pace : Array[Double]
  last_pace : Array[Double]
  /// Stardust the net brought this night, and its share of the last one.
  mut netted : Double
  mut last_net_share : Double
  // What the result card talks about.
  mut throws : Int32
  mut caught : Int32
  mut misses : Int32
  /// Ticks the ship lay in port.
  mut ship_idle : Int32
  /// Ticks a machine could have been bought twice over and was not.
  mut unspent : Int32
  priv rng : @random.Rng
  priv mut until_bunch : Double
  priv mut until_meteor : Int32
}

///|
/// Seconds over which `hand_rate` forgets a catch.
let hand_memory : Double = 12.0

///|
pub let hands_bonus : Double = 3.0

///|
/// Each cloth multiplies the worth of a star by this.
pub let cloth_bonus : Double = 1.4

///|
pub let gears_bonus : Double = 1.4

///|
/// Length of the double speed after a good catch.
pub let rush_ticks : Int32 = 240

///|
pub let meteor_gap : Int32 = 8

///|
/// A meteor's stardust, in seconds of income.
pub let meteor_haul : Double = 10.0

///|
/// The lamp room makes everything earn this much more.
pub let lamp_bonus : Double = 1.5

///|
pub fn World::new(seed : Int32) -> World {
  let world = {
    dust: 0.0,
    gathered: 0.0,
    best: 0.0,
    owned: Array::make(goods.length(), 0),
    floor: 0,
    style: None,
    lens: None,
    seeds: 0,
    stones: 0,
    charts: 0,
    night: 1,
    voyage: None,
    ticks: 0,
    night_ticks: 0,
    chain: 0,
    winding: 0,
    rush: 0,
    hand_rate: 0.0,
    stars: [],
    trips: [[], [], [], []],
    events: [],
    pace: [],
    last_pace: [],
    netted: 0.0,
    last_net_share: 0.0,
    throws: 0,
    caught: 0,
    misses: 0,
    ship_idle: 0,
    unspent: 0,
    rng: @random.Rng::new(seed),
    until_bunch: 0.0,
    until_meteor: 60,
  }
  // Begin under a sky that already has stars in it.
  for _ in 0..<300 {
    world.step_sky()
  }
  world
}

///|
pub fn World::count(self : World, good : Good) -> Int32 {
  self.owned[good.index()]
}

///|
/// The lamp is lit: the game is over.
pub fn World::done(self : World) -> Bool {
  self.floor >= floors.length()
}

///|
/// Goods appear one at a time, when there is a use for them.
pub fn World::unlocked(self : World, good : Good) -> Bool {
  match good {
    Helper => true
    Cloth => self.count(Helper) >= 1 || self.floor >= 1
    Net => self.count(Cloth) >= 1 || self.floor >= 1
    Balloon => self.floor >= 1
    Flute => self.count(Balloon) >= 1 || self.floor >= 2
    Skiff => (self.count(Balloon) >= 5 && self.floor >= 2) || self.floor >= 4
    Mill => self.night >= 2
  }
}

///|
/// What seeds, moonstones and the lamp room multiply all income by.
pub fn World::blessing(self : World, more_seeds~ : Int32 = 0) -> Double {
  let lamp = if self.floor >= 6 { lamp_bonus } else { 1.0 }
  (1.0 + seed_bonus * (self.seeds + more_seeds).to_double()) *
  (1.0 + stone_bonus * self.stones.to_double()) *
  lamp
}

///|
/// Stardust per second from `count` machines of one kind.
fn World::rate_of(self : World, good : Good, count : Int32) -> Double {
  let craft = if self.style == Some(Gears) { gears_bonus } else { 1.0 }
  good.output() *
  count.to_double() *
  @math.pow(2.0, (count / milestone).to_double()) *
  craft *
  self.blessing()
}

///|
/// Stardust per second from the machines, without any rush.
pub fn World::machine_rate(self : World) -> Double {
  let mut sum = 0.0
  for good in goods {
    if good.is_machine() {
      sum += self.rate_of(good, self.count(good))
    }
  }
  sum
}

///|
/// How many times their usual speed the machines run at.
pub fn World::speed(self : World) -> Double {
  if self.rush > 0 {
    2.0
  } else {
    1.0
  }
}

///|
/// Everything that comes in per second, going by the last catches.
pub fn World::income(self : World) -> Double {
  self.machine_rate() * self.speed() + self.hand_rate
}

///|
pub fn World::meteor_value(self : World) -> Double {
  self.lump(meteor_haul)
}

///|
/// Some seconds of steady income at once. Never nothing, even right after a
/// dawn.
fn World::lump(self : World, seconds : Double) -> Double {
  ((self.machine_rate() + self.hand_rate) * seconds).max(
    self.star_value() * 10.0,
  )
}

///|
pub fn World::cost(self : World, good : Good) -> Double {
  let price = good.price()
  (price.first * @math.pow(price.growth, self.count(good).to_double())).ceil()
}

///|
/// Added stardust per second from buying one more. Exact for machines; for the
/// net's goods it follows the recent catches.
pub fn World::gain(self : World, good : Good) -> Double {
  match good {
    Cloth => self.hand_rate * (cloth_bonus - 1.0)
    Net => self.hand_rate * 0.25
    Flute => self.hand_rate * 0.25
    _ =>
      self.rate_of(good, self.count(good) + 1) -
      self.rate_of(good, self.count(good))
  }
}

///|
/// Why this cannot be bought now, or "" when it can.
pub fn World::buy_problem(self : World, good : Good) -> String {
  if self.done() || !self.unlocked(good) {
    "まだ買えません。"
  } else if self.count(good) >= good.limit() {
    "これ以上は強くできません。"
  } else if self.dust < self.cost(good) {
    "星くずが足りません。"
  } else {
    ""
  }
}

///|
pub fn World::buy(self : World, good : Good) -> Bool {
  if self.buy_problem(good) != "" {
    return false
  }
  self.dust -= self.cost(good)
  self.owned[good.index()] += 1
  self.fill_crew()
  self.events.push(Bought(good))
  true
}

///|
/// Give every visible machine a trip, evenly spread when several start at once.
fn World::fill_crew(self : World) -> Unit {
  for good in goods {
    if good.is_machine() {
      let trips = self.trips[good.index()]
      let crew = self.count(good).min(good.crew())
      let missing = crew - trips.length()
      for i in 0..<missing {
        trips.push(i.to_double() / missing.to_double())
      }
    }
  }
}

///|
/// Seconds until `cost` is in hand at the present pace; None without income.
pub fn World::wait_for(self : World, cost : Double) -> Double? {
  if self.dust >= cost {
    Some(0.0)
  } else {
    let income = self.income()
    if income <= 0.01 {
      None
    } else {
      Some((cost - self.dust) / income)
    }
  }
}

///|
fn World::gather(self : World, amount : Double) -> Unit {
  self.dust += amount
  self.gathered += amount
}

///|
pub fn World::step(self : World) -> Unit {
  if self.done() {
    // Nothing counts any more, but the workshop does not freeze.
    self.step_sky()
    self.step_machines()
    return
  }
  if self.night_ticks % 600 == 0 {
    self.pace.push(self.gathered)
  }
  self.ticks += 1
  self.night_ticks += 1
  if self.winding > 0 {
    self.winding -= 1
  }
  self.hand_rate -= self.hand_rate / (hand_memory * 60.0)
  self.step_sky()
  self.step_machines()
  self.step_ship()
  if self.hoards() {
    self.unspent += 1
  }
}

///|
/// Sitting on the price of two machines, with the next part of the lighthouse
/// too far off to be the reason.
fn World::hoards(self : World) -> Bool {
  if !self.needs_dawn() &&
    self.wait_for(floors[self.floor]).unwrap_or(1.0e6) < 30.0 {
    return false
  }
  goods
  .iter()
  .any(good => {
    good.is_machine() &&
    self.unlocked(good) &&
    self.dust >= self.cost(good) * 2.4
  })
}

///|
fn World::step_machines(self : World) -> Unit {
  let speed = self.speed()
  if self.rush > 0 {
    self.rush -= 1
  }
  for good in goods {
    if good.is_machine() {
      self.step_machine(good, speed)
    }
  }
}

///|
fn World::step_machine(self : World, good : Good, speed : Double) -> Unit {
  let trips = self.trips[good.index()]
  let period = good.period()
  for slot in 0..<trips.length() {
    trips[slot] += speed / (period * 60.0)
    if trips[slot] >= 1.0 {
      trips[slot] -= 1.0
      let amount = self.rate_of(good, self.count(good)) *
        period /
        trips.length().to_double()
      self.gather(amount)
      self.events.push(Delivered(good, slot, amount))
    }
  }
}

///|
/// How many times more was gathered than at this moment of the last night.
pub fn World::pace_ratio(self : World) -> Double? {
  let index = self.night_ticks / 600
  if index < 1 || self.last_pace.length() == 0 {
    return None
  }
  let then = self.last_pace[index.min(self.last_pace.length() - 1)]
  if then <= 0.0 {
    None
  } else {
    Some(self.gathered / then)
  }
}
