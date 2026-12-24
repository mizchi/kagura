///|
#derive(Eq, Debug)
pub(all) enum Status {
  Playing
  Won
  Lost
}

///|
/// One day's money and stamina, kept so the ending can explain itself.
pub struct DayBook {
  /// Income by `trades`.
  earned : Array[Int32]
  mut spent : Int32
  /// Stamina by `chores`.
  effort : Array[Int32]
  /// Plants picked, by `crops`.
  picked : Array[Int32]
  /// Plants that missed a night for want of water.
  mut dry : Int32
  /// Stamina left over at bedtime.
  mut idle : Int32
}

///|
fn DayBook::new() -> DayBook {
  {
    earned: Array::make(trades.length(), 0),
    spent: 0,
    effort: Array::make(chores.length(), 0),
    picked: Array::make(crops.length(), 0),
    dry: 0,
    idle: 0,
  }
}

///|
pub fn DayBook::income(self : DayBook) -> Int32 {
  self.earned.fold(init=0, (sum, value) => sum + value)
}

///|
/// The basket, in the order it is shown.
pub let goods : Array[Good] = [
  Produce(Radish),
  Produce(Turnip),
  Produce(Potato),
  Produce(Strawberry),
  Produce(Pumpkin),
  Egg,
  Grass,
  Crystal,
  Gold,
  Copper,
]

///|
pub struct World {
  mut status : Status
  mut day : Int32
  mut minute : Int32
  mut stamina : Int32
  mut money : Int32
  mut x : Int32
  mut y : Int32
  mut facing : (Int32, Int32)
  /// 0 in the valley, else the floor of the mine.
  mut floor : Int32
  /// Deepest floor reached; the ladder goes straight there.
  mut deepest : Int32
  mut sprinklers : Int32
  mut light_can : Bool
  mut good_pick : Bool
  mut coop : Bool
  mut hens : Int32
  mut fed : Int32
  mut eggs : Int32
  /// Rain by day number.
  rain : Array[Bool]
  books : Array[DayBook]
  priv plots : Array[Plot]
  priv grass : Array[Bool]
  priv seeds : Array[Int32]
  priv basket : Array[Int32]
  priv caves : Array[Cave?]
  priv rng : @random.Rng
}

///|
pub fn World::new(seed : Int32) -> World {
  let rng = @random.Rng::new(seed)
  let rain = Array::make(last_day + 2, false)
  rain[mine_opens] = true
  // Two more wet days, never next to each other or on the last day.
  let first = 6 + rng.below(2)
  rain[first] = true
  rain[first + 2 + rng.below(3)] = true
  let world = {
    status: Playing,
    day: 1,
    minute: day_start,
    stamina: max_stamina,
    money: 60,
    x: 3,
    y: 3,
    facing: (0, 1),
    floor: 0,
    deepest: 1,
    sprinklers: 0,
    light_can: false,
    good_pick: false,
    coop: false,
    hens: 0,
    fed: 0,
    eggs: 0,
    rain,
    books: [DayBook::new()],
    plots: Array::makei(columns * rows, _ => Plot::new()),
    grass: Array::make(columns * rows, false),
    seeds: Array::make(crops.length(), 0),
    basket: Array::make(goods.length(), 0),
    caves: Array::make(cave_floors + 1, None),
    rng,
  }
  // The first field is a ring: its middle is where a sprinkler will fit.
  for cell in around(3, 5) {
    world.plots[index(cell.0, cell.1)].tilled = true
  }
  world.seeds[Radish.index()] = 8
  world.grow_grass(6)
  world
}

///|
pub fn World::plot(self : World, x : Int32, y : Int32) -> Plot {
  self.plots[index(x, y)]
}

///|
pub fn World::has_grass(self : World, x : Int32, y : Int32) -> Bool {
  inside(x, y) && self.grass[index(x, y)]
}

///|
pub fn World::seed_count(self : World, crop : Crop) -> Int32 {
  self.seeds[crop.index()]
}

///|
pub fn World::good_count(self : World, good : Good) -> Int32 {
  self.basket[goods.search(good).unwrap()]
}

///|
/// Cells of the field, counted by what they hold.
pub fn World::count_plots(self : World, test_ : (Plot) -> Bool) -> Int32 {
  self.plots.iter().filter(test_).count()
}

///|
fn World::add_good(self : World, good : Good, count : Int32) -> Unit {
  self.basket[goods.search(good).unwrap()] += count
}

///|
pub fn World::raining(self : World) -> Bool {
  self.rain[self.day]
}

///|
pub fn World::book(self : World) -> DayBook {
  self.books[self.day - 1]
}

///|
/// The day has no time left; only `sleep` can follow.
pub fn World::night(self : World) -> Bool {
  self.minute >= day_end
}

///|
pub fn World::cave(self : World) -> Cave? {
  self.caves[self.floor]
}

///|
/// New grass on free meadow, until ten tufts stand. Four a morning keep four
/// hens, and buy seeds for a player who has run out of money.
fn World::grow_grass(self : World, count : Int32) -> Unit {
  let free : Array[(Int32, Int32)] = []
  let mut standing = 0
  for y in 0..<rows {
    for x in 0..<columns {
      if self.has_grass(x, y) {
        standing += 1
      } else if ground(x, y) == Meadow {
        free.push((x, y))
      }
    }
  }
  for _ in 0..<count.min(10 - standing) {
    let (x, y) = free.remove(self.rng.below(free.length()))
    self.grass[index(x, y)] = true
  }
}

///|
/// A sprinkler stands next to this cell.
pub fn World::covered(self : World, x : Int32, y : Int32) -> Bool {
  around(x, y).iter().any(cell => self.plot(cell.0, cell.1).sprinkler)
}

///|
/// What the end of a day looked like, for the evening page.
pub(all) struct Report {
  day : Int32
  earned : Int32
  spent : Int32
  /// Of `earned`, what was sold from the basket overnight.
  shipped : Int32
  /// The hero was still out when the day ended.
  late : Bool
  /// Plants that stood dry and did not grow.
  dry : Int32
  /// What can be picked tomorrow.
  ripe : Array[(Crop, Int32)]
  eggs : Int32
}

///|
/// Money for the whole basket. Copper is kept: it is a material, not a crop.
/// Grass the hens still need is kept too.
pub fn World::basket_value(self : World) -> Int32 {
  goods
  .iter()
  .fold(init=0, (sum, good) => sum + good.price() * self.sellable(good))
}

///|
pub fn World::sellable(self : World, good : Good) -> Int32 {
  let count = self.good_count(good)
  match good {
    Copper => 0
    Grass => (count - self.hens * (last_day - self.day)).max(0)
    _ => count
  }
}

///|
/// Turn everything sellable into money now.
pub fn World::sell_basket(self : World) -> Int32 {
  let mut total = 0
  for good in goods {
    total += self.sell(good, self.sellable(good))
  }
  total
}

///|
fn World::sell(self : World, good : Good, count : Int32) -> Int32 {
  let amount = good.price() * count
  self.add_good(good, 0 - count)
  self.money += amount
  self.book().earned[trades.search(good.trade()).unwrap()] += amount
  amount
}

///|
/// End the day: ship the basket, grow what is wet, and wake up tomorrow, or
/// settle the game.
pub fn World::sleep(self : World) -> Report {
  let late = self.night()
  let mut shipped = self.sell_basket()
  if self.day == last_day {
    shipped += self.sell(Copper, self.good_count(Copper))
  }
  let book = self.book()
  book.idle = self.stamina
  for plot in self.plots {
    if plot.thirsty() {
      book.dry += 1
    } else if plot.crop is Some(_) && !plot.ripe() {
      plot.grown += 1
    }
    plot.wet = false
  }
  let ripe : Array[(Crop, Int32)] = []
  for crop in crops {
    let count = self.plots
      .iter()
      .filter(plot => plot.crop == Some(crop) && plot.ripe())
      .count()
    if count > 0 {
      ripe.push((crop, count))
    }
  }
  self.eggs += self.fed
  let report = {
    day: self.day,
    earned: book.income(),
    spent: book.spent,
    shipped,
    late,
    dry: book.dry,
    ripe,
    eggs: self.eggs,
  }
  if self.money >= goal {
    self.status = Won
  } else if self.day == last_day {
    self.status = Lost
  } else {
    self.wake(late)
  }
  report
}

///|
fn World::wake(self : World, late : Bool) -> Unit {
  self.day += 1
  self.minute = day_start
  self.stamina = if late { tired_stamina } else { max_stamina }
  self.fed = 0
  self.floor = 0
  self.stand_at(House)
  self.facing = (0, 1)
  self.books.push(DayBook::new())
  for y in 0..<rows {
    for x in 0..<columns {
      self.plot(x, y).wet = self.raining() || self.covered(x, y)
    }
  }
  self.grow_grass(4)
  for floor in 0..<self.caves.length() {
    self.caves[floor] = None
  }
}

///|
fn World::stand_at(self : World, building : Ground) -> Unit {
  let door = building.door().unwrap()
  self.x = door.0
  self.y = door.1
}

///|
pub fn World::snapshot(self : World) -> String {
  let mut planted = 0
  let mut ripe = 0
  let mut thirsty = 0
  for plot in self.plots {
    if plot.crop is Some(_) {
      planted += 1
    }
    if plot.ripe() {
      ripe += 1
    }
    if plot.thirsty() {
      thirsty += 1
    }
  }
  let value : Json = {
    "status": match self.status {
      Playing => "playing"
      Won => "won"
      Lost => "lost"
    },
    "day": self.day,
    "minute": self.minute,
    "stamina": self.stamina,
    "money": self.money,
    "hero": [self.x, self.y],
    "floor": self.floor,
    "planted": planted,
    "ripe": ripe,
    "thirsty": thirsty,
    "seeds": ToJson::to_json(self.seeds),
    "basket": self.basket_value(),
    "copper": self.good_count(Copper),
    "sprinklers": self.sprinklers,
    "hens": self.hens,
    "rain": self.raining(),
  }
  value.stringify()
}
