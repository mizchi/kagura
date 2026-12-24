///|
/// The cells at most this many steps away, diagonals counting one.
pub fn cells_near(center : Int32, steps : Int32) -> Array[Int32] {
  cells_where(cell => grid.chebyshev(center, cell) <= steps)
}

///|
fn cells_where(wanted : (Int32) -> Bool) -> Array[Int32] {
  Array::makei(grid.size(), cell => cell).filter(wanted)
}

///|
/// -1, 0 or 1: the direction from one coordinate to another.
fn toward(from : Int32, to : Int32) -> Int32 {
  (to - from).clamp(min=-1, max=1)
}

///|
/// Whether a fighter gets at a cell without another step.
fn Fighter::reaches(self : Fighter, cell : Int32) -> Bool {
  grid.chebyshev(self.cell, cell) <= self.kind.stats().range
}

///|
/// Steps first, then the straight distance, to rank fighters equally many
/// steps away.
fn apart(a : Fighter, b : Fighter) -> Int32 {
  let ((ax, ay), (bx, by)) = (grid.place(a.cell), grid.place(b.cell))
  let (dx, dy) = (ax - bx, ay - by)
  grid.chebyshev(a.cell, b.cell) * 1000 + dx * dx + dy * dy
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
  fighter.kind.stats().range == everywhere ||
  self.goals(fighter).iter().any(goal => fighter.reaches(goal.cell))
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
  let foes = self.living(fighter.side.other())
  match fighter.kind {
    Healer => {
      let hurt = self
        .living(fighter.side)
        .filter(ally => ally.hp < ally.max_hp && fighter.reaches(ally.cell))
      if least(hurt, ally => ally.hp * 1000 / ally.max_hp) is Some(ally) {
        return Some(ally)
      }
    }
    Crossbow => return least(foes, foe => 0 - foe.hp)
    Flame | Cannon => {
      // Where most are caught, then the nearest.
      let caught = (at : Fighter) => {
        foes.filter(foe => fighter.kind.covers(at.cell, foe.cell)).length()
      }
      return least(foes, foe => apart(fighter, foe) - caught(foe) * 100000)
    }
    Frost =>
      return least(foes, foe => {
        let threat = foe.attack * 600 / foe.kind.stats().period
        0 - (if foe.stunned > 0 { 0 } else { threat })
      })
    _ => ()
  }
  let near = foes.filter(foe => fighter.reaches(foe.cell))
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
/// Whether one blow of this kind aimed at a cell also lands on another.
pub fn Kind::covers(self : Kind, aim : Int32, cell : Int32) -> Bool {
  match self {
    Flame => grid.manhattan(aim, cell) <= 1
    Cannon => grid.place(aim).1 == grid.place(cell).1
    _ => aim == cell
  }
}

///|
/// Cells one blow of this kind covers when aimed at a cell.
pub fn Kind::blast(self : Kind, aim : Int32) -> Array[Int32] {
  cells_where(cell => self.covers(aim, cell))
}

///|
fn Battle::farthest(self : Battle, fighter : Fighter) -> Fighter? {
  least(self.living(fighter.side.other()), foe => 0 - apart(fighter, foe))
}

///|
fn Battle::occupied(self : Battle, cell : Int32) -> Bool {
  self.fighters.iter().any(other => other.alive() && other.cell == cell)
}

///|
/// Jump beside the enemy farthest away: behind it when that cell is free.
fn Battle::leap(self : Battle, fighter : Fighter) -> Unit {
  guard self.farthest(fighter) is Some(target) else { return }
  let behind = if fighter.side == Ours { 1 } else { -1 }
  let (target_x, target_y) = grid.place(target.cell)
  let mut best = -1
  let mut lowest = 0
  for cell in cells_where(cell => !self.occupied(cell)) {
    let (x, y) = grid.place(cell)
    let score = grid.chebyshev(cell, target.cell) * 100 +
      (y - target_y).abs() * 10 -
      (x - target_x) * behind
    if best < 0 || score < lowest {
      best = cell
      lowest = score
    }
  }
  if best >= 0 {
    fighter.walk_to(best, leap_ticks)
    fighter.leaping = true
    fighter.wait = 0
    fighter.target = target.id
    self.events.push(Leapt(fighter.id))
  }
}

///|
/// One step along the shortest free path to another cell that reaches a goal.
fn Battle::advance(self : Battle, fighter : Fighter) -> Unit {
  let goals = self.goals(fighter)
  let stats = fighter.kind.stats()
  let ahead = if fighter.side == Ours { 1 } else { -1 }
  let reach = grid.spread(
    fighter.cell,
    cell => if self.occupied(cell) { None } else { Some(1) },
    steps=[
      (ahead, 0),
      (ahead, -1),
      (ahead, 1),
      (0, -1),
      (0, 1),
      (-ahead, 0),
      (-ahead, -1),
      (-ahead, 1),
    ],
  )
  for cell in reach.order[1:] {
    if goals.iter().any(goal => grid.chebyshev(cell, goal.cell) <= stats.range) {
      fighter.walk_to(reach.path(cell)[0], stats.stride)
      return
    }
  }
}

///|
fn Battle::beside_banner(self : Battle, fighter : Fighter) -> Bool {
  self
  .living(fighter.side)
  .iter()
  .any(ally => {
    ally.alive() &&
    ally.kind == Banner &&
    grid.manhattan(ally.cell, fighter.cell) == 1
  })
}
