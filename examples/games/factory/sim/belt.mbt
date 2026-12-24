///|
/// One thing riding a belt.
pub struct Cargo {
  item : Item
  /// Side of the cell it came in by.
  from : Int32
  /// Side it will leave by; -1 while a fork has not decided.
  mut out : Int32
  /// 0 at the entry edge, 0.5 at the center, 1 at the exit edge.
  mut at : Double
}

///|
pub struct Belt {
  x : Int32
  y : Int32
  /// Bit d is set when items may leave in direction d. Two or more bits make the
  /// cell a fork.
  mut outs : Int32
  /// Two straight lines pass over each other here.
  mut cross : Bool
  /// Front first.
  cargo : Array[Cargo]
  /// Direction a fork tries first next time.
  mut turn : Int32
  priv mut last_from : Int32
  /// When each side was last kept waiting, so that merging lines take turns.
  priv refused : Array[Int32]
  priv flow : Meter
}

///|
/// Cells a belt moves its load per step.
let belt_speed : Double = 1.0 / 40.0

///|
/// Closest two items on a belt may get, in cells.
let gap : Double = 0.75

///|
/// Items per minute a full belt carries.
pub let belt_pace : Int32 = 120

///|
fn Belt::new(x : Int32, y : Int32, direction : Int32) -> Belt {
  {
    x,
    y,
    outs: 1 << direction,
    cross: false,
    cargo: [],
    turn: 0,
    last_from: -1,
    refused: [-9, -9, -9, -9],
    flow: Meter::new(16),
  }
}

///|
pub fn Belt::leads(self : Belt, direction : Int32) -> Bool {
  !self.cross && ((self.outs >> direction) & 1) == 1
}

///|
pub fn Belt::is_fork(self : Belt) -> Bool {
  !self.cross && (self.outs & (self.outs - 1)) != 0
}

///|
/// The directions items may leave in; none for a crossing.
pub fn Belt::ways(self : Belt) -> Array[Int32] {
  [0, 1, 2, 3].filter(direction => self.leads(direction))
}

///|
/// The only way out, or -1 for forks and crossings.
pub fn Belt::direction(self : Belt) -> Int32 {
  if self.cross {
    return -1
  }
  match self.outs {
    1 => 0
    2 => 1
    4 => 2
    8 => 3
    _ => -1
  }
}

///|
pub fn Belt::pace(self : Belt) -> Double {
  self.flow.per_minute()
}

///|
fn Belt::shares_lane(self : Belt, cargo : Cargo, from : Int32) -> Bool {
  !self.cross || cargo.from == from
}

///|
/// How far the last item of the lane entered from this side has come.
fn Belt::tail(self : Belt, from : Int32) -> Double {
  let mut tail = 9.0
  for cargo in self.cargo {
    if self.shares_lane(cargo, from) {
      tail = tail.min(cargo.at)
    }
  }
  tail
}

///|
/// Whether something leaving `(x, y)` in this direction could ever go in.
pub fn World::links(
  self : World,
  x : Int32,
  y : Int32,
  direction : Int32,
) -> Bool {
  match self.beside(x, y, direction) {
    Line(belt) => !belt.leads(opposite(direction))
    Works(machine) => machine.kind != Miner
    Depot => true
    Free => false
  }
}

///|
/// Whether the neighbor in this direction would take `item` right now.
fn World::accepts(
  self : World,
  x : Int32,
  y : Int32,
  direction : Int32,
  item : Item,
) -> Bool {
  let from = opposite(direction)
  match self.beside(x, y, direction) {
    Line(belt) => !belt.leads(from) && belt.tail(from) >= gap
    Works(machine) => machine.has_room(item)
    Depot => true
    Free => false
  }
}

///|
/// Whether the neighbor in this direction is a machine that can never use
/// `item`.
fn World::refuses(
  self : World,
  x : Int32,
  y : Int32,
  direction : Int32,
  item : Item,
) -> Bool {
  self.beside(x, y, direction) is Works(machine) &&
  !machine.inputs().contains(item)
}

///|
/// Hand `item` to the neighbor in this direction. False when it has to wait.
fn World::offer(
  self : World,
  x : Int32,
  y : Int32,
  direction : Int32,
  item : Item,
) -> Bool {
  let from = opposite(direction)
  let accepted = self.accepts(x, y, direction, item)
  match self.beside(x, y, direction) {
    Line(belt) => {
      // Whoever went last lets the other side go first.
      let rival = belt.last_from == from &&
        !belt.cross &&
        [0, 1, 2, 3]
        .iter()
        .any(side => side != from && belt.refused[side] >= self.clock - 1)
      if !accepted || rival {
        belt.refused[from] = self.clock
        return false
      }
      belt.last_from = from
      let out = if belt.cross { direction } else { belt.direction() }
      belt.cargo.push({ item, from, out, at: 0.0, })
    }
    Works(machine) if self.refuses(x, y, direction, item) =>
      return self.pass_through(machine, item)
    Works(machine) if accepted => machine.stock[item.index()] += 1
    Depot => self.deliver(item)
    _ => return false
  }
  true
}

///|
/// Let something out of a machine that has no use for it. Ore that slipped past
/// before the furnace stood, or plates reaching a second furnace, would
/// otherwise plug the line for good.
fn World::pass_through(self : World, machine : Machine, item : Item) -> Bool {
  if machine.kind != Generator {
    if machine.out.length() >= out_limit {
      return false
    }
    machine.out.push(item)
  }
  self.stray = Some({ item, machine, clock: self.clock, })
  true
}

///|
fn World::choose_out(self : World, belt : Belt, cargo : Cargo) -> Int32 {
  let ways = belt.ways().filter(way => way != cargo.from)
  for i in 0..<4 {
    let direction = (belt.turn + i) % 4
    if ways.contains(direction) &&
      self.accepts(belt.x, belt.y, direction, cargo.item) {
      belt.turn = direction + 1
      return direction
    }
  }
  if ways.length() > 0 &&
    ways.iter().all(way => self.refuses(belt.x, belt.y, way, cargo.item)) {
    ways[0]
  } else {
    -1
  }
}

///|
fn World::move_belt(self : World, belt : Belt) -> Unit {
  let mut index = 0
  while index < belt.cargo.length() {
    let cargo = belt.cargo[index]
    let mut limit = 1.0
    for ahead in 0..<index {
      if belt.shares_lane(belt.cargo[ahead], cargo.from) {
        limit = limit.min(belt.cargo[ahead].at - gap)
      }
    }
    if cargo.out < 0 && cargo.at + belt_speed >= 0.5 {
      cargo.out = self.choose_out(belt, cargo)
    }
    if cargo.out < 0 || !self.links(belt.x, belt.y, cargo.out) {
      limit = limit.min(0.5)
    } else if self.beside(belt.x, belt.y, cargo.out) is Line(next) {
      limit = limit.min(1.0 + next.tail(opposite(cargo.out)) - gap)
    }
    if cargo.at < limit {
      cargo.at = (cargo.at + belt_speed).min(limit)
    }
    if cargo.at >= 1.0 && self.offer(belt.x, belt.y, cargo.out, cargo.item) {
      belt.cargo.remove(index) |> ignore
      belt.flow.add(1.0)
      continue
    }
    // Held up on one arm of a fork: try the others, or a full machine on this
    // side could starve the one on the other side for good.
    if index == 0 && belt.is_fork() && cargo.out >= 0 && cargo.at >= limit {
      let other = self.choose_out(belt, cargo)
      if other >= 0 && other != cargo.out {
        cargo.out = other
        cargo.at = 0.5
      }
    }
    index += 1
  }
}

///|
/// Point the belt's load at its new ways out.
fn Belt::reroute(self : Belt) -> Unit {
  for cargo in self.cargo {
    if !self.cross && !(cargo.out >= 0 && self.leads(cargo.out)) {
      cargo.out = self.direction()
      cargo.at = cargo.at.min(0.5)
    }
  }
}
