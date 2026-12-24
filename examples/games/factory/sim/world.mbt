///|
/// What occupies one cell.
pub(all) enum Cell {
  Free
  Line(Belt)
  Works(Machine)
  Depot
}

///|
/// What happened during the last steps, for sound and effects. The view drains
/// it; the rules never read it.
#derive(Debug)
pub(all) enum Event {
  /// The item, and whether the current order wanted it.
  Delivered(Item, Bool)
  Unlocked(Kind)
  Filled
  /// A deadline passed. The trust left.
  Missed(Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum Status {
  Playing
  /// An order was filled; `next_order` starts the following one.
  Between
  Won
  Lost
}

///|
/// How one order went.
pub struct Report {
  /// Steps it took.
  mut time : Int32
  mut missed : Int32
  /// Seconds each place was the slowest, once items were arriving.
  slowest : Array[(Cause, Int32)]
}

///|
pub struct World {
  site : Site
  cells : Array[Cell]
  machines : Array[Machine]
  belts : Array[Belt]
  mut money : Int32
  mut trust : Int32
  /// Index into `orders`.
  mut order : Int32
  /// Ordered items delivered so far.
  mut delivered : Int32
  /// Steps until the deadline.
  mut left : Int32
  mut status : Status
  mut miner_ready : Bool
  /// Orders started over after losing all trust.
  mut retries : Int32
  reports : Array[Report]
  events : Array[Event]
  mut clock : Int32
  mut stray : Stray?
  mut clog : Clog?
  /// Last cell of the latest stroke, when it was new belt.
  priv mut stroke_end : (Int32, Int32)?
  priv arrivals : Meter
  /// Steps since the first item of this order arrived; -1 before it.
  priv mut flowing : Int32
}

///|
fn Report::new() -> Report {
  { time: 0, missed: 0, slowest: [], }
}

///|
pub fn World::new(seed : Int32) -> World {
  let site = Site::new(seed)
  let world = {
    site,
    cells: Array::make(grid.size(), Free),
    machines: [],
    belts: [],
    money: start_money,
    trust: start_trust,
    order: 0,
    delivered: 0,
    left: orders[0].seconds * 60,
    status: Playing,
    miner_ready: false,
    retries: 0,
    reports: [Report::new()],
    events: [],
    clock: 0,
    stray: None,
    clog: None,
    stroke_end: None,
    arrivals: Meter::new(31),
    flowing: -1,
  }
  let (x, y) = site.depot
  for dy in 0..<2 {
    for dx in 0..<2 {
      world.cells[grid.cell(x + dx, y + dy)] = Depot
    }
  }
  let (x, y) = site.first_miner
  world.insert(Machine::new(Miner, x, y, world.home(), IronOre))
  world
}

///|
/// Direction from the mines to the depot: the natural way for new belts.
pub fn World::home(self : World) -> Int32 {
  if self.site.flip_x {
    2
  } else {
    0
  }
}

///|
pub fn World::cell(self : World, x : Int32, y : Int32) -> Cell {
  if grid.contains(x, y) {
    self.cells[grid.cell(x, y)]
  } else {
    Free
  }
}

///|
/// What stands next to `(x, y)` in this direction.
fn World::beside(self : World, x : Int32, y : Int32, direction : Int32) -> Cell {
  let (dx, dy) = steps[direction]
  self.cell(x + dx, y + dy)
}

///|
fn World::insert(self : World, machine : Machine) -> Unit {
  self.machines.push(machine)
  self.cells[grid.cell(machine.x, machine.y)] = Works(machine)
}

///|
pub fn World::current(self : World) -> Order {
  orders[self.order]
}

///|
pub fn World::unlocked(self : World, kind : Kind) -> Bool {
  self.order >= kind.unlocked_at() && (kind != Miner || self.miner_ready)
}

///|
/// Power the electric machines ask for. It counts idle ones too, so placing a
/// machine changes it by a known amount.
pub fn World::demand(self : World) -> Int32 {
  self.machines.iter().filter(machine => machine.electric).count() *
  electric_draw
}

///|
/// Power from the generators that are burning coal.
pub fn World::supply(self : World) -> Int32 {
  self.machines
  .iter()
  .filter(machine => machine.kind == Generator && machine.making is Some(_))
  .count() *
  generator_output
}

///|
/// With less than this share of the demand met, the shortage shows.
pub let enough_power : Double = 0.98

///|
/// Share of the demand that is met, 0 to 1.
pub fn World::power(self : World) -> Double {
  self.power_with(0, 0)
}

///|
/// The same after adding this much demand and supply.
pub fn World::power_with(
  self : World,
  demand : Int32,
  supply : Int32,
) -> Double {
  let demand = self.demand() + demand
  if demand == 0 {
    1.0
  } else {
    ((self.supply() + supply).to_double() / demand.to_double()).min(1.0)
  }
}

///|
/// Money plus everything that would come back from removing the factory.
fn World::assets(self : World) -> Int32 {
  self.machines.fold(init=self.money + self.belts.length() * belt_cost, (
    sum,
    machine,
  ) => sum + machine.spent)
}

///|
fn World::deliver(self : World, item : Item) -> Unit {
  let wanted = item == self.current().item &&
    self.delivered < self.current().count
  self.money += item.price()
  self.events.push(Delivered(item, wanted))
  if !self.miner_ready {
    self.miner_ready = true
    self.events.push(Unlocked(Miner))
  }
  if !wanted {
    return
  }
  self.delivered += 1
  if self.flowing < 0 {
    self.flowing = 0
    self.arrivals.reset()
  } else {
    self.arrivals.add(1.0)
  }
}

///|
/// What the current speed of delivery means for the deadline.
pub(all) struct Forecast {
  /// Ordered items per minute lately.
  pace : Double
  /// Items per minute that would just make it.
  needed : Double
  /// Seconds it will be late; negative when there is time to spare.
  late : Int32
  /// False until items have been arriving long enough to tell.
  known : Bool
}

///|
pub fn World::forecast(self : World) -> Forecast {
  let open = (self.current().count - self.delivered).to_double()
  let left = self.left.to_double() / 60.0
  let pace = self.arrivals.per_minute()
  {
    pace: if self.flowing < 0 {
      0.0
    } else {
      pace
    },
    needed: open / left.max(1.0) * 60.0,
    late: if pace < 0.1 {
      9999
    } else {
      (open / pace * 60.0 - left).to_int()
    },
    known: self.flowing > 900,
  }
}

///|
pub fn World::step(self : World) -> Unit {
  if self.status != Playing {
    return
  }
  self.clock += 1
  self.left -= 1
  let report = self.reports[self.order]
  report.time += 1
  if self.flowing >= 0 {
    self.flowing += 1
  }
  for machine in self.machines {
    self.run(machine)
  }
  for belt in self.belts {
    self.move_belt(belt)
  }
  if self.clock % 60 == 0 {
    self.arrivals.roll()
    for machine in self.machines {
      machine.made.roll()
    }
    for belt in self.belts {
      belt.flow.roll()
    }
    self.clog = self.find_clog()
    if self.flowing >= 0 {
      report.note(self.diagnose(self.current().item))
    }
  }
  if self.delivered >= self.current().count {
    self.fill()
  } else if self.left <= 0 {
    self.trust -= 1
    report.missed += 1
    self.events.push(Missed(self.trust))
    self.left = extension * 60
    if self.trust <= 0 {
      self.status = Lost
    }
  }
}

///|
/// Extra pay for the time left on the current order.
pub fn World::bonus(self : World) -> Int32 {
  if self.reports[self.order].missed > 0 {
    0
  } else {
    self.left / 60 / 3
  }
}

///|
fn World::fill(self : World) -> Unit {
  self.money += self.current().reward + self.bonus()
  self.events.push(Filled)
  self.status = if self.order == orders.length() - 1 { Won } else { Between }
}

///|
/// Take the next order. Building goes on with whatever is standing.
pub fn World::next_order(self : World) -> Unit {
  guard self.status == Between else { return }
  self.order += 1
  self.reports.push(Report::new())
  self.start_order()
}

///|
/// After losing: the same factory, full trust, and the same order from zero.
pub fn World::retry_order(self : World) -> Unit {
  guard self.status == Lost else { return }
  self.retries += 1
  self.trust = start_trust
  self.reports[self.order] = Report::new()
  self.start_order()
}

///|
fn World::start_order(self : World) -> Unit {
  self.delivered = 0
  self.flowing = -1
  self.arrivals.reset()
  self.left = self.current().seconds * 60
  self.status = Playing
}

///|
pub fn World::snapshot(self : World) -> String {
  let counts : Map[String, Int32] = Map([])
  for machine in self.machines {
    let name = machine.kind.name()
    counts[name] = counts.get(name).unwrap_or(0) + 1
  }
  let forecast = self.forecast()
  let value : Json = {
    "status": match self.status {
      Playing => "playing"
      Between => "between"
      Won => "won"
      Lost => "lost"
    },
    "order": self.order + 1,
    "item": self.current().item.name(),
    "delivered": self.delivered,
    "seconds_left": self.left / 60,
    "pace": forecast.pace,
    "money": self.money,
    "assets": self.assets(),
    "trust": self.trust,
    "demand": self.demand(),
    "supply": self.supply(),
    "belts": self.belts.length(),
    "machines": counts,
    "depot": [self.site.depot.0, self.site.depot.1],
    "miner": [self.site.first_miner.0, self.site.first_miner.1],
  }
  value.stringify()
}
