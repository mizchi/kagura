///|
/// Where a unit can go this turn.
pub struct Reach {
  /// Cheapest walks past friends and around enemies. Where a walk may end is
  /// for `can_stop` to say.
  walk : @grid2d.Reach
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
  [self.walk.start, ..self.walk.path(to)]
}

///|
/// Friends may be walked through but not stopped on; enemies block the way.
pub fn World::reach(self : World, unit : Troop) -> Reach {
  let stats = unit.kind.stats()
  let hostile = Array::make(self.grid.size(), false)
  for other in self.units {
    if other.side != unit.side {
      hostile[other.cell] = true
    }
  }
  let walk = self.grid.spread(unit.cell, budget=stats.pace, cell => {
    if hostile[cell] {
      None
    } else {
      self.terrain[cell].steps(stats.foot)
    }
  })
  let stops = Array::make(self.grid.size(), false)
  let cells = [unit.cell]
  stops[unit.cell] = true
  for cell, standing in self.ground {
    if standing < 0 && walk.contains(cell) {
      stops[cell] = true
      cells.push(cell)
    }
  }
  { walk, stops, cells, }
}

///|
/// Cells this unit could strike on its next turn, as units stand now.
pub fn World::threat(self : World, unit : Troop) -> Array[Bool] {
  let stats = unit.kind.stats()
  if stats.near > 1 {
    return Array::makei(self.grid.size(), cell => {
      stats.strikes(self.grid.manhattan(unit.cell, cell))
    })
  }
  let marks = Array::make(self.grid.size(), false)
  for cell in self.reach(unit).cells {
    self.grid.each_beside(cell, side => marks[side] = true)
  }
  marks
}

///|
/// Walking distances between all cells with nobody in the way, on foot and on
/// wheels. They never change during a battle.
priv struct Walks {
  foot : Array[Array[Int32]]
  wheels : Array[Array[Int32]]
}

///|
/// The distance of a cell nobody can get to: more than any walk there is.
let blocked : Int32 = 99

///|
fn Walks::new(grid : @grid2d.Grid, terrain : Array[Terrain]) -> Walks {
  fn table(foot : Bool) {
    Array::makei(grid.size(), start => {
      grid.spread(start, cell => terrain[cell].steps(foot)).cost.map(steps => {
        if steps < 0 {
          blocked
        } else {
          steps
        }
      })
    })
  }

  { foot: table(true), wheels: table(false), }
}

///|
/// Steps from `start` to `goal`, ignoring units.
fn Walks::far(self : Walks, foot : Bool, start : Int32, goal : Int32) -> Int32 {
  (if foot { self.foot } else { self.wheels })[start][goal]
}
