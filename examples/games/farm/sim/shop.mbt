///|
/// Sown today and watered every day, it can still be picked in time.
pub fn Crop::finishes(self : Crop, day : Int32) -> Bool {
  day + self.info().nights <= last_day
}

///|
/// Times one plant sown today can be picked before the end.
pub fn Crop::pickings(self : Crop, day : Int32) -> Int32 {
  let info = self.info()
  let spare = last_day - day - info.nights
  if spare < 0 {
    0
  } else if info.again == 0 {
    1
  } else {
    1 + spare / info.again
  }
}

///|
/// What one seed sown today leaves after its price.
pub fn Crop::profit(self : Crop, day : Int32) -> Int32 {
  let info = self.info()
  self.pickings(day) * info.price - info.seed
}

///|
pub fn World::shop_open(self : World) -> Bool {
  self.day >= shop_opens
}

///|
/// Why seeds cannot be bought now, or "".
pub fn World::seed_problem(self : World, crop : Crop, count : Int32) -> String {
  let info = crop.info()
  if self.day < info.opens {
    "\{info.opens}日目から"
  } else if !crop.finishes(self.day) {
    "もう間に合いません"
  } else if self.money < info.seed * count {
    "お金が足りません"
  } else {
    ""
  }
}

///|
pub fn World::buy_seeds(self : World, crop : Crop, count : Int32) -> Bool {
  if self.seed_problem(crop, count) != "" {
    return false
  }
  self.pay(crop.info().seed * count)
  self.seeds[crop.index()] += count
  true
}

///|
fn World::pay(self : World, cost : Int32) -> Unit {
  self.money -= cost
  self.book().spent += cost
}

///|
/// Why a ware cannot be bought now, or "".
pub fn World::ware_problem(self : World, ware : Ware) -> String {
  let info = ware.info()
  let owned = match ware {
    WateringCan => self.light_can
    Pickaxe => self.good_pick
    Coop => self.coop
    Hen => self.hens >= max_hens
    Sprinkler => false
  }
  if self.day < info.opens {
    "\{info.opens}日目から"
  } else if owned {
    if ware == Hen {
      "小屋がいっぱいです"
    } else {
      "もう持っています"
    }
  } else if ware == Hen && !self.coop {
    "小屋の修理が先"
  } else if self.good_count(Copper) < info.copper {
    "銅が足りません"
  } else if self.money < info.cost {
    "お金が足りません"
  } else {
    ""
  }
}

///|
pub fn World::buy_ware(self : World, ware : Ware) -> Bool {
  if self.ware_problem(ware) != "" {
    return false
  }
  let info = ware.info()
  self.pay(info.cost)
  self.add_good(Copper, 0 - info.copper)
  match ware {
    Sprinkler => self.sprinklers += 1
    WateringCan => self.light_can = true
    Pickaxe => self.good_pick = true
    Coop => self.coop = true
    Hen => self.hens += 1
  }
  true
}

///|
/// Sell one piece of copper that no tool needs.
pub fn World::sell_copper(self : World) -> Int32 {
  if self.good_count(Copper) == 0 {
    0
  } else {
    self.sell(Copper, 1)
  }
}

///|
/// Money a hen bought today brings in by the end, after its price, if it is
/// fed every day from today.
pub fn World::hen_outlook(self : World) -> Int32 {
  (last_day - self.day) * Egg.price() - Ware::Hen.info().cost
}

///|
/// Plants that need the watering can tomorrow if it does not rain.
pub fn World::hand_watered(self : World) -> Int32 {
  let mut count = 0
  for y in 0..<rows {
    for x in 0..<columns {
      if self.plot(x, y).crop is Some(_) && !self.covered(x, y) {
        count += 1
      }
    }
  }
  count
}

///|
/// Tilled cells a sprinkler here would newly take over.
pub fn World::relieved(self : World, x : Int32, y : Int32) -> Int32 {
  around(x, y)
  .iter()
  .filter(cell => {
    let plot = self.plot(cell.0, cell.1)
    plot.tilled && !plot.sprinkler && !self.covered(cell.0, cell.1)
  })
  .count()
}

///|
/// What the plants in the ground will still sell for if none misses a night.
pub fn World::field_value(self : World) -> Int32 {
  let mut total = 0
  for plot in self.plots {
    guard plot.crop is Some(crop) else { continue }
    let info = crop.info()
    let spare = last_day - self.day - plot.nights_left()
    if spare >= 0 {
      total += info.price
      if info.again > 0 {
        total += spare / info.again * info.price
      }
    }
  }
  total
}

///|
/// How many more plants today's stamina can sow and water, opening new ground
/// once the tilled cells run out.
pub fn World::plantable(self : World) -> Int32 {
  let costs : Array[Int32] = []
  for y in 0..<rows {
    for x in 0..<columns {
      let plot = self.plot(x, y)
      if ground(x, y) == Soil && plot.crop is None && !plot.sprinkler {
        let water = if self.raining() || self.covered(x, y) {
          0
        } else {
          self.water_cost()
        }
        costs.push(1 + water + (if plot.tilled { 0 } else { 3 }))
      }
    }
  }
  costs.sort()
  let mut left = self.stamina -
    self.count_plots(plot => plot.thirsty()) * self.water_cost()
  let mut count = 0
  for cost in costs {
    if cost > left {
      break
    }
    left -= cost
    count += 1
  }
  count
}
