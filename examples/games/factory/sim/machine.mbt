///|
pub struct Machine {
  kind : Kind
  x : Int32
  y : Int32
  /// Where finished items leave.
  mut direction : Int32
  /// What an assembler is set to, or what a miner digs. A furnace makes
  /// whatever its ore becomes.
  mut product : Item
  mut electric : Bool
  /// Everything paid for it; removing gives all of it back.
  mut spent : Int32
  /// Material waiting inside, by `Item::index`.
  stock : Array[Int32]
  mut making : Item?
  /// Has started at least once; an unused furnace has no product yet.
  mut used : Bool
  mut progress : Double
  /// Finished, waiting to leave.
  out : Array[Item]
  /// Share of recent time spent waiting for material, and for the exit.
  mut hungry : Double
  mut stuck : Double
  priv made : Meter
}

///|
/// Most of one material a machine keeps.
pub let stock_limit : Int32 = 4

///|
let out_limit : Int32 = 2

///|
/// What a machine is doing, as shown by its mark.
#derive(Eq, Debug)
pub(all) enum Mark {
  Working
  Hungry
  Stuck
  Dim
}

///|
fn Machine::new(
  kind : Kind,
  x : Int32,
  y : Int32,
  direction : Int32,
  product : Item,
) -> Machine {
  {
    kind,
    x,
    y,
    direction,
    product,
    electric: false,
    spent: kind.cost(),
    stock: Array::make(items.length(), 0),
    making: None,
    used: false,
    progress: 0.0,
    out: [],
    hungry: 0.0,
    stuck: 0.0,
    made: Meter::new(16),
  }
}

///|
/// Materials this machine can use.
pub fn Machine::inputs(self : Machine) -> Array[Item] {
  match self.kind {
    Miner => []
    Furnace => [IronOre, CopperOre]
    Assembler => self.product.recipe().inputs
    Generator => [Coal]
  }
}

///|
fn Machine::has_room(self : Machine, item : Item) -> Bool {
  self.inputs().contains(item) && self.stock[item.index()] < stock_limit
}

///|
/// Items per minute at normal speed.
fn Machine::rated_pace(self : Machine) -> Int32 {
  if self.kind == Generator {
    coal_pace
  } else {
    self.product.recipe().pace
  }
}

///|
/// Items per minute when nothing holds it up.
pub fn Machine::capacity(self : Machine) -> Int32 {
  self.rated_pace() * (if self.electric { electric_boost.to_int() } else { 1 })
}

///|
/// Items per minute lately.
pub fn Machine::pace(self : Machine) -> Double {
  self.made.per_minute()
}

///|
/// Speed at this supply of power, relative to a normal machine.
fn Machine::speed(self : Machine, power : Double) -> Double {
  if !self.electric {
    1.0
  } else if self.kind == Assembler && self.product.recipe().electric {
    electric_boost * power
  } else {
    (electric_boost * power).max(hand_speed)
  }
}

///|
pub fn World::mark(self : World, machine : Machine) -> Mark {
  if machine.stuck > 0.3 {
    Stuck
  } else if machine.hungry > 0.3 {
    Hungry
  } else if machine.electric && self.power() < enough_power {
    Dim
  } else {
    Working
  }
}

///|
/// Take the materials for the next item. False when something is missing.
fn Machine::begin(self : Machine) -> Bool {
  match self.kind {
    Miner => self.making = Some(self.product)
    Generator => {
      if self.stock[Item::Coal.index()] == 0 {
        return false
      }
      self.stock[Item::Coal.index()] -= 1
      self.making = Some(Coal)
    }
    Furnace => {
      let ore : Item = if self.stock[Item::IronOre.index()] >=
        self.stock[Item::CopperOre.index()] {
        IronOre
      } else {
        CopperOre
      }
      if self.stock[ore.index()] == 0 {
        return false
      }
      self.stock[ore.index()] -= 1
      self.product = if ore == IronOre { IronPlate } else { CopperPlate }
      self.making = Some(self.product)
    }
    Assembler => {
      let inputs = self.inputs()
      if inputs.iter().any(item => self.stock[item.index()] == 0) {
        return false
      }
      for item in inputs {
        self.stock[item.index()] -= 1
      }
      self.making = Some(self.product)
    }
  }
  true
}

///|
fn World::run(self : World, machine : Machine) -> Unit {
  if machine.out.length() > 0 &&
    self.offer(machine.x, machine.y, machine.direction, machine.out[0]) {
    machine.out.remove(0) |> ignore
  }
  let blocked = machine.making is None && machine.out.length() >= out_limit
  let ready = !blocked && (machine.making is Some(_) || machine.begin())
  // About two seconds of memory: long enough that a mark does not flicker with
  // every item, short enough to answer a repair at once.
  let ease = 1.0 / 100.0
  let hungry = if !ready && !blocked { 1.0 } else { 0.0 }
  machine.hungry += (hungry - machine.hungry) * ease
  machine.stuck += ((if blocked { 1.0 } else { 0.0 }) - machine.stuck) * ease
  if !ready {
    return
  }
  machine.used = true
  let amount = machine.rated_pace().to_double() /
    3600.0 *
    machine.speed(self.power())
  machine.progress += amount
  machine.made.add(amount)
  if machine.progress > 0.9999 {
    machine.progress = 0.0
    if machine.kind != Generator && machine.making is Some(item) {
      machine.out.push(item)
    }
    machine.making = None
    // Refuel in the same step, or the lights would blink with every coal.
    if machine.kind == Generator {
      machine.begin() |> ignore
    }
  }
}
