///|
/// Where a unit can go this turn.
pub struct Reach {
  /// Steps spent to get to each cell, or `blocked`.
  cost : Array[Int32]
  priv from : Array[Int32]
  priv stops : Array[Bool]
  /// Cells it may end on, its own first.
  cells : Array[Int32]
}

///|
pub fn Reach::can_stop(self : Reach, cell : Int32) -> Bool {
  self.stops[cell]
}

///|
/// Cells from the unit to `to`, both included.
pub fn Reach::path(self : Reach, to : Int32) -> Array[Int32] {
  let path = [to]
  let mut at = to
  while self.from[at] >= 0 {
    at = self.from[at]
    path.push(at)
  }
  path.rev_in_place()
  path
}

///|
fn for_each_side(
  cell : Int32,
  width : Int32,
  size : Int32,
  visit : (Int32) -> Unit,
) -> Unit {
  let column = cell % width
  if column > 0 {
    visit(cell - 1)
  }
  if column < width - 1 {
    visit(cell + 1)
  }
  if cell >= width {
    visit(cell - width)
  }
  if cell + width < size {
    visit(cell + width)
  }
}

///|
/// Cheapest steps from `start`, up to `budget`. Entry costs are 1 or 2, so
/// growing one budget level at a time visits cells in order.
fn spread(
  start : Int32,
  budget : Int32,
  width : Int32,
  size : Int32,
  entry : (Int32) -> Int32,
) -> (Array[Int32], Array[Int32]) {
  let cost = Array::make(size, blocked)
  let from = Array::make(size, -1)
  cost[start] = 0
  let levels : Array[Array[Int32]] = [[start]]
  let mut level = 0
  while level < levels.length() {
    for cell in levels[level] {
      if cost[cell] == level {
        for_each_side(cell, width, size, next => {
          let total = level + entry(next)
          if total <= budget && total < cost[next] {
            cost[next] = total
            from[next] = cell
            while levels.length() <= total {
              levels.push([])
            }
            levels[total].push(next)
          }
        })
      }
    }
    level += 1
  }
  (cost, from)
}

///|
/// Friends may be walked through but not stopped on; enemies block the way.
pub fn World::reach(self : World, unit : Troop) -> Reach {
  let stats = unit.kind.stats()
  let hostile = Array::make(self.terrain.length(), false)
  for other in self.units {
    if other.side != unit.side {
      hostile[other.cell] = true
    }
  }
  let entries = self.walks.entries(stats.foot)
  let (cost, from) = spread(
    unit.cell,
    stats.pace,
    self.width,
    self.terrain.length(),
    cell => if hostile[cell] { blocked } else { entries[cell] },
  )
  let stops = Array::make(cost.length(), false)
  let cells = [unit.cell]
  stops[unit.cell] = true
  for cell, spent in cost {
    if spent < blocked && self.ground[cell] < 0 {
      stops[cell] = true
      cells.push(cell)
    }
  }
  { cost, from, stops, cells, }
}

///|
/// Cells this unit could strike on its next turn, as units stand now.
pub fn World::threat(self : World, unit : Troop) -> Array[Bool] {
  let marks = Array::make(self.terrain.length(), false)
  let stats = unit.kind.stats()
  if stats.near > 1 {
    for cell in 0..<marks.length() {
      let gap = self.distance(unit.cell, cell)
      marks[cell] = gap >= stats.near && gap <= stats.far
    }
  } else {
    for cell in self.reach(unit).cells {
      for_each_side(cell, self.width, marks.length(), side => marks[side] = true)
    }
  }
  marks
}

///|
/// Walking distances between all cells with nobody in the way, on foot and on
/// wheels. They never change during a battle.
priv struct Walks {
  foot : Array[Int32]
  wheels : Array[Int32]
  foot_far : Array[Array[Int32]]
  wheels_far : Array[Array[Int32]]
}

///|
fn Walks::new(terrain : Array[Terrain], width : Int32, height : Int32) -> Walks {
  let size = width * height
  let foot = terrain.map(ground => ground.steps(true).unwrap_or(blocked))
  let wheels = terrain.map(ground => ground.steps(false).unwrap_or(blocked))
  fn table(entries : Array[Int32]) {
    Array::makei(size, start => {
      spread(start, blocked - 1, width, size, cell => entries[cell]).0
    })
  }

  { foot, wheels, foot_far: table(foot), wheels_far: table(wheels), }
}

///|
fn Walks::entries(self : Walks, foot : Bool) -> Array[Int32] {
  if foot {
    self.foot
  } else {
    self.wheels
  }
}

///|
/// Steps from `start` to `goal`, ignoring units.
fn Walks::far(self : Walks, foot : Bool, start : Int32, goal : Int32) -> Int32 {
  if foot {
    self.foot_far[start][goal]
  } else {
    self.wheels_far[start][goal]
  }
}
