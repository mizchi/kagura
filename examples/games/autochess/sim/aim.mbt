///|
/// Cells between two cells, diagonals counting one.
pub fn steps_between(
  a_column : Int32,
  a_row : Int32,
  b_column : Int32,
  b_row : Int32,
) -> Int32 {
  (a_column - b_column).abs().max((a_row - b_row).abs())
}

///|
/// -1, 0 or 1: the direction from one coordinate to another.
fn toward(from : Int32, to : Int32) -> Int32 {
  (to - from).max(-1).min(1)
}

///|
/// Squared distance, to rank fighters the same number of steps away.
fn apart(a : Fighter, b : Fighter) -> Int32 {
  let (dx, dy) = (a.column - b.column, a.row - b.row)
  steps_between(a.column, a.row, b.column, b.row) * 1000 + dx * dx + dy * dy
}

///|
/// The fighter with the smallest score. The earlier one wins a tie.
fn least(fighters : Array[Fighter], score : (Fighter) -> Int32) -> Fighter? {
  let mut best : Fighter? = None
  let mut lowest = 0
  for fighter in fighters {
    let value = score(fighter)
    if best is None || value < lowest {
      best = Some(fighter)
      lowest = value
    }
  }
  best
}

///|
/// Near enough to somebody to stay put while waiting for the next blow.
fn Battle::stands(self : Battle, fighter : Fighter) -> Bool {
  let range = fighter.kind.stats().range
  range == everywhere ||
  self
  .goals(fighter)
  .iter()
  .any(goal => {
    steps_between(fighter.column, fighter.row, goal.column, goal.row) <= range
  })
}

///|
/// Those a fighter wants within reach: enemies, or its own side for a healer
/// who still has someone to look after.
fn Battle::goals(self : Battle, fighter : Fighter) -> Array[Fighter] {
  if fighter.kind == Healer {
    let others = self.living(fighter.side).filter(ally => ally.kind != Healer)
    if others.length() > 0 {
      let hurt = others.filter(ally => ally.hp < ally.max_hp)
      return if hurt.length() > 0 { hurt } else { others }
    }
  }
  self.living(fighter.side.other())
}

///|
/// Whom a fighter would strike from where it stands, or None when it has to
/// walk first.
fn Battle::choose(self : Battle, fighter : Fighter) -> Fighter? {
  let stats = fighter.kind.stats()
  let foes = self.living(fighter.side.other())
  let within = (other : Fighter, range : Int32) => {
    steps_between(fighter.column, fighter.row, other.column, other.row) <= range
  }
  match fighter.kind {
    Healer => {
      let hurt = self
        .living(fighter.side)
        .filter(ally => ally.hp < ally.max_hp && within(ally, stats.range))
      if least(hurt, ally => ally.hp * 1000 / ally.max_hp) is Some(ally) {
        return Some(ally)
      }
    }
    Crossbow => return least(foes, foe => 0 - foe.hp)
    Flame => {
      // The most crowded spot, then the nearest.
      let crowd = (foe : Fighter) => {
        foes
        .filter(other => {
          (foe.column - other.column).abs() + (foe.row - other.row).abs() <= 1
        })
        .length()
      }
      return least(foes, foe => apart(fighter, foe) - crowd(foe) * 100000)
    }
    Cannon => {
      let line = (foe : Fighter) => {
        foes.filter(other => other.row == foe.row).length()
      }
      return least(foes, foe => apart(fighter, foe) - line(foe) * 100000)
    }
    Frost =>
      return least(foes, foe => {
        let threat = foe.attack * 600 / foe.kind.stats().period
        0 - (if foe.stunned > 0 { 0 } else { threat })
      })
    _ => ()
  }
  let near = foes.filter(foe => within(foe, stats.range))
  // Finish the one already being fought.
  if near.iter().find_first(foe => foe.id == fighter.target) is Some(foe) {
    return Some(foe)
  }
  least(near, foe => apart(fighter, foe))
}

///|
/// Whom a fighter goes for first from its starting cell. The view draws this
/// before the battle, so it asks the same rule the battle uses.
pub fn Battle::first_target(self : Battle, fighter : Fighter) -> Fighter? {
  let foes = self.living(fighter.side.other())
  if fighter.kind == Shadow {
    return self.farthest(fighter)
  }
  match self.choose(fighter) {
    Some(target) if target.side != fighter.side => Some(target)
    _ => least(foes, foe => apart(fighter, foe))
  }
}

///|
/// Cells one blow of this fighter covers when aimed at a cell.
pub fn Kind::blast(
  self : Kind,
  target_column : Int32,
  target_row : Int32,
) -> Array[(Int32, Int32)] {
  let cells : Array[(Int32, Int32)] = []
  for row in 0..<rows {
    for column in 0..<columns {
      let covered = match self {
        Flame => (column - target_column).abs() + (row - target_row).abs() <= 1
        Cannon => row == target_row
        _ => column == target_column && row == target_row
      }
      if covered {
        cells.push((column, row))
      }
    }
  }
  cells
}

///|
fn Battle::farthest(self : Battle, fighter : Fighter) -> Fighter? {
  least(self.living(fighter.side.other()), foe => 0 - apart(fighter, foe))
}

///|
fn Battle::occupied(self : Battle, column : Int32, row : Int32) -> Bool {
  self.fighters
  .iter()
  .any(other => other.alive() && other.column == column && other.row == row)
}

///|
fn inside(column : Int32, row : Int32) -> Bool {
  column >= 0 && column < columns && row >= 0 && row < rows
}

///|
fn Fighter::walk_to(
  self : Fighter,
  column : Int32,
  row : Int32,
  ticks : Int32,
) -> Unit {
  self.from_column = self.column
  self.from_row = self.row
  self.column = column
  self.row = row
  self.walking = ticks
  self.walk_ticks = ticks
}

///|
/// Jump beside the enemy farthest away: behind it when that cell is free.
fn Battle::leap(self : Battle, fighter : Fighter) -> Unit {
  guard self.farthest(fighter) is Some(target) else { return }
  let behind = if fighter.side == Ours { 1 } else { -1 }
  let mut best : (Int32, Int32)? = None
  let mut lowest = 0
  for row in 0..<rows {
    for column in 0..<columns {
      if !self.occupied(column, row) {
        let side = (column - target.column) * behind
        let score = steps_between(column, row, target.column, target.row) * 100 +
          (row - target.row).abs() * 10 -
          side
        if best is None || score < lowest {
          best = Some((column, row))
          lowest = score
        }
      }
    }
  }
  if best is Some((column, row)) {
    fighter.walk_to(column, row, leap_ticks)
    fighter.leaping = true
    fighter.wait = 0
    fighter.target = target.id
    self.events.push(Leapt(fighter.id))
  }
}

///|
/// One step along the shortest free path to a cell that reaches a goal.
fn Battle::advance(self : Battle, fighter : Fighter) -> Unit {
  let goals = self.goals(fighter)
  let range = fighter.kind.stats().range
  let ahead = if fighter.side == Ours { 1 } else { -1 }
  let directions = [
    (ahead, 0),
    (ahead, -1),
    (ahead, 1),
    (0, -1),
    (0, 1),
    (0 - ahead, 0),
    (0 - ahead, -1),
    (0 - ahead, 1),
  ]
  // First step of the path that reached each cell, or None.
  let first : Array[(Int32, Int32)?] = Array::make(columns * rows, None)
  let queue = [(fighter.column, fighter.row)]
  let mut next = 0
  while next < queue.length() {
    let (column, row) = queue[next]
    let start = next == 0
    next += 1
    if !start &&
      goals
      .iter()
      .any(goal => steps_between(column, row, goal.column, goal.row) <= range) {
      if first[row * columns + column] is Some((to_column, to_row)) {
        fighter.walk_to(to_column, to_row, fighter.kind.stats().stride)
      }
      return
    }
    for step in directions {
      let (to_column, to_row) = (column + step.0, row + step.1)
      if inside(to_column, to_row) &&
        first[to_row * columns + to_column] is None &&
        !self.occupied(to_column, to_row) {
        first[to_row * columns + to_column] = if start {
          Some((to_column, to_row))
        } else {
          first[row * columns + column]
        }
        queue.push((to_column, to_row))
      }
    }
  }
}

///|
fn Battle::beside_banner(self : Battle, fighter : Fighter) -> Bool {
  self.fighters
  .iter()
  .any(other => {
    other.alive() &&
    other.kind == Banner &&
    other.side == fighter.side &&
    other.id != fighter.id &&
    (other.column - fighter.column).abs() + (other.row - fighter.row).abs() == 1
  })
}
