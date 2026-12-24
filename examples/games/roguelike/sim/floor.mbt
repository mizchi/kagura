///|
pub let columns : Int32 = 40

///|
pub let rows : Int32 = 24

///|
#derive(Eq, Debug)
pub(all) enum Cell {
  Rock
  Pillar
  Ground
  Door
  /// Closes a room with a stronger enemy and better loot. Never on the way.
  VaultDoor
  Up
  Down
  Light
}

///|
/// Cells are numbered row by row. The outer ring is always rock, so stepping
/// from any walkable cell stays inside.
pub fn cell_at(x : Int32, y : Int32) -> Int32 {
  y * columns + x
}

///|
/// The eight steps, straight ones first.
pub let steps : Array[Int32] = [
  -columns,
  1,
  columns,
  -1,
  -columns - 1,
  -columns + 1,
  columns + 1,
  columns - 1,
]

///|
/// Moves needed between two cells with nothing in the way.
pub fn gap(a : Int32, b : Int32) -> Int32 {
  (a % columns - b % columns).abs().max((a / columns - b / columns).abs())
}

///|
/// Squared radius of the torch light. Enemies see exactly as far.
let sight : Int32 = 45

///|
let dark_sight : Int32 = 5

///|
#derive(Eq, Debug)
pub(all) struct Room {
  x : Int32
  y : Int32
  w : Int32
  h : Int32
}

///|
pub fn Room::contains(self : Room, at : Int32) -> Bool {
  let (x, y) = (at % columns, at / columns)
  x >= self.x && x < self.x + self.w && y >= self.y && y < self.y + self.h
}

///|
fn Room::center(self : Room) -> Int32 {
  cell_at(self.x + self.w / 2, self.y + self.h / 2)
}

///|
pub struct Loot {
  at : Int32
  item : Item
  /// The player has seen it.
  mut marked : Bool
  /// Left on purpose, so exploring does not return to it.
  mut passed : Bool
}

///|
pub struct Floor {
  depth : Int32
  cells : Array[Cell]
  /// Seen at least once.
  known : Array[Bool]
  monsters : Array[Monster]
  loot : Array[Loot]
  rooms : Array[Room]
  /// The closed room, which holds the light on the last floor.
  vault : Room?
  start : Int32
  up : Int32
  down : Int32
}

///|
pub fn Floor::walkable(self : Floor, at : Int32) -> Bool {
  !(self.cells[at] is (Rock | Pillar))
}

///|
fn Floor::blocks_view(self : Floor, at : Int32) -> Bool {
  self.cells[at] is (Rock | Pillar | Door | VaultDoor)
}

///|
/// Ways an enemy could stand next to someone here: 8 in the open, 2 in a
/// corridor.
pub fn Floor::openness(self : Floor, at : Int32) -> Int32 {
  let mut count = 0
  for step in steps {
    if self.walkable(at + step) {
      count += 1
    }
  }
  count
}

///|
pub fn Floor::monster_at(self : Floor, at : Int32) -> Monster? {
  for monster in self.monsters {
    if monster.at == at {
      return Some(monster)
    }
  }
  None
}

///|
pub fn Floor::loot_at(self : Floor, at : Int32) -> Loot? {
  for loot in self.loot {
    if loot.at == at {
      return Some(loot)
    }
  }
  None
}

///|
/// Steps from `from` to every cell reachable through `open`; -1 elsewhere.
pub fn Floor::distances(
  self : Floor,
  from : Int32,
  open : (Int32) -> Bool,
) -> Array[Int32] {
  let reach = Array::make(self.cells.length(), -1)
  let queue = [from]
  reach[from] = 0
  let mut next = 0
  while next < queue.length() {
    let at = queue[next]
    next += 1
    for step in steps {
      let to = at + step
      if reach[to] < 0 && self.walkable(to) && open(to) {
        reach[to] = reach[at] + 1
        queue.push(to)
      }
    }
  }
  reach
}

///|
/// First step of a shortest way described by `reach`, walked back from `to`.
fn first_step(reach : Array[Int32], to : Int32) -> Int32 {
  let mut at = to
  while reach[at] > 1 {
    for step in steps {
      if reach[at + step] == reach[at] - 1 {
        at = at + step
        break
      }
    }
  }
  at
}

///|
/// Visit the cells between two others, in order, while `go` allows it.
/// Returns whether the far end was reached.
fn Floor::trace(from : Int32, to : Int32, go : (Int32) -> Bool) -> Bool {
  let (x0, y0) = (from % columns, from / columns)
  let (x1, y1) = (to % columns, to / columns)
  let (dx, dy) = ((x1 - x0).abs(), (y1 - y0).abs())
  let (sx, sy) = (if x1 > x0 { 1 } else { -1 }, if y1 > y0 { 1 } else { -1 })
  let mut error = dx - dy
  let mut x = x0
  let mut y = y0
  while x != x1 || y != y1 {
    if (x != x0 || y != y0) && !go(cell_at(x, y)) {
      return false
    }
    let twice = error * 2
    if twice > -dy {
      error -= dy
      x += sx
    }
    if twice < dx {
      error += dx
      y += sy
    }
  }
  true
}

///|
fn Floor::clear_line(self : Floor, from : Int32, to : Int32) -> Bool {
  Floor::trace(from, to, at => !self.blocks_view(at))
}

///|
/// Light the cells a view passes through, so that whoever is seen can also be
/// walked to.
fn Floor::light_between(
  self : Floor,
  from : Int32,
  to : Int32,
  lit : Array[Bool],
) -> Unit {
  let (from, to) = if self.clear_line(from, to) {
    (from, to)
  } else {
    (to, from)
  }
  Floor::trace(from, to, at => {
    lit[at] = true
    true
  })
  |> ignore
}

///|
/// Whether two cells see each other. Symmetric, so an enemy that can shoot the
/// player is always one the player can see.
pub fn Floor::sees(
  self : Floor,
  a : Int32,
  b : Int32,
  reach~ : Int32 = sight,
) -> Bool {
  let (dx, dy) = (a % columns - b % columns, a / columns - b / columns)
  dx * dx + dy * dy <= reach && (self.clear_line(a, b) || self.clear_line(b, a))
}

///|
/// Cells in view from `at`, and the walls around them.
fn Floor::view(self : Floor, at : Int32, reach : Int32) -> Array[Bool] {
  let lit = Array::make(self.cells.length(), false)
  let (cx, cy) = (at % columns, at / columns)
  for y in (cy - 6).max(1)..<(cy + 7).min(rows - 1) {
    for x in (cx - 6).max(1)..<(cx + 7).min(columns - 1) {
      let cell = cell_at(x, y)
      if self.walkable(cell) && self.sees(at, cell, reach~) {
        lit[cell] = true
        self.light_between(at, cell, lit)
        if !self.blocks_view(cell) {
          for step in steps {
            if self.blocks_view(cell + step) {
              lit[cell + step] = true
            }
          }
        }
      }
    }
  }
  lit
}
