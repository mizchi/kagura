///|
/// Why an automatic walk or rest ended, or could not begin.
#derive(Eq, Debug)
pub(all) enum Pause {
  /// The game ended.
  Over
  /// An awake enemy is in view.
  Foe(MonsterKind)
  /// Someone came into view.
  Newcomer(MonsterKind)
  Hurt
  /// A weapon lies here.
  Weapon
  /// Everything reachable has been seen.
  Explored
  /// What is left lies beside a sleeping enemy.
  Sleeper
  /// Arrived, or fully rested.
  Done
  NoWay
  NoTorch
}

///|
/// Do one step of something automatic, then say whether to stop.
fn World::watched(self : World, act : () -> Bool) -> Pause? {
  let before = self.visible().map(monster => monster.id)
  let hp = self.hp
  let poisoned = self.poison > 0
  if !act() {
    return Some(NoWay)
  }
  if self.status != Playing {
    return Some(Over)
  }
  for monster in self.visible() {
    if !before.contains(monster.id) {
      return Some(Newcomer(monster.kind))
    }
  }
  if self.foes().get(0) is Some(foe) {
    return Some(Foe(foe.kind))
  }
  if self.hp < hp && !poisoned {
    return Some(Hurt)
  }
  None
}

///|
/// Cells the player knows and an automatic walk may use. Sleepers get a wide
/// berth when `quiet`; the vault is entered only on purpose.
fn World::trodden(self : World, quiet~ : Bool) -> (Int32) -> Bool {
  let floor = self.floor()
  let inside = floor.cells[self.at] == VaultDoor ||
    (floor.vault is Some(room) && room.contains(self.at))
  let shut = Array::make(floor.cells.length(), false)
  for monster in floor.monsters {
    if monster.marked && monster.mood is Asleep {
      shut[monster.at] = true
      if quiet {
        for step in steps {
          shut[monster.at + step] = true
        }
      }
    }
  }
  at => floor.known[at] && !shut[at] && (inside || floor.cells[at] != VaultDoor)
}

///|
/// Nearest cell worth walking to: something to pick up, or the edge of the
/// known map.
fn World::goal(self : World, reach : Array[Int32]) -> Int32? {
  let floor = self.floor()
  let mut best : Int32? = None
  let mut nearest = 10000
  for at, far in reach {
    // Stairs, light and the way in are never stepped on by accident.
    if far <= 0 || far >= nearest || floor.cells[at] == Light {
      continue
    }
    let treasure = floor.loot_at(at) is Some(loot) &&
      loot.marked &&
      !loot.passed
    let edge = steps.iter().any(step => !floor.known[at + step])
    if treasure || edge {
      best = Some(at)
      nearest = far
    }
  }
  best
}

///|
/// Walk one step toward whatever is still unknown. It keeps clear of sleepers
/// unless told to be `bold`.
pub fn World::explore(self : World, bold~ : Bool = false) -> Pause? {
  if self.foes().get(0) is Some(foe) {
    return Some(Foe(foe.kind))
  }
  let floor = self.floor()
  let reach = floor.distances(self.at, self.trodden(quiet=!bold))
  match self.goal(reach) {
    Some(goal) => {
      let next = first_step(reach, goal)
      if floor.monster_at(next) is Some(monster) {
        // Only someone running away can still be in a corridor ahead.
        return Some(Foe(monster.kind))
      }
      let pause = self.watched(() => self.walk(next))
      if pause is None && self.at == goal && self.weapon_here() is Some(_) {
        return Some(Weapon)
      }
      pause
    }
    None => {
      let all = floor.distances(self.at, self.trodden(quiet=false))
      let behind = floor.monsters
        .iter()
        .any(monster => monster.marked && monster.mood is Asleep)
      Some(
        if self.goal(all) is Some(_) || (behind && floor.explored() < 100) {
          Sleeper
        } else {
          Explored
        },
      )
    }
  }
}

///|
/// Known way from the player to `to`, or None. Prefers not to brush past
/// sleepers.
fn World::way(self : World, to : Int32) -> Array[Int32]? {
  let floor = self.floor()
  if !floor.known[to] || !floor.walkable(to) {
    return None
  }
  for quiet in [true, false] {
    let open = self.trodden(quiet~)
    let vault_ok = floor.cells[to] == VaultDoor ||
      (floor.vault is Some(room) && room.contains(to))
    let reach = floor.distances(self.at, at => {
      open(at) ||
      at == to ||
      (vault_ok && floor.known[at] && floor.cells[at] == VaultDoor)
    })
    if reach[to] >= 0 {
      return Some(reach)
    }
  }
  None
}

///|
/// Known number of steps to a cell.
pub fn World::steps_to(self : World, to : Int32) -> Int32? {
  match self.way(to) {
    Some(reach) => Some(reach[to])
    None => None
  }
}

///|
/// Walk one step toward a chosen cell. An enemy in the way is not attacked.
pub fn World::travel(self : World, to : Int32) -> Pause? {
  if self.at == to {
    return Some(Done)
  }
  guard self.way(to) is Some(reach) else { return Some(NoWay) }
  let pause = self.watched(() => self.walk(first_step(reach, to)))
  if pause is None && self.at == to {
    Some(Done)
  } else {
    pause
  }
}

///|
/// Wait one turn, until fully recovered.
pub fn World::rest(self : World) -> Pause? {
  if self.foes().get(0) is Some(foe) {
    return Some(Foe(foe.kind))
  }
  if self.hp >= self.max_hp && self.poison == 0 {
    return Some(Done)
  }
  if self.torch == 0 {
    return Some(NoTorch)
  }
  self.watched(() => self.wait())
}

///|
/// Share of the floor seen so far, in percent.
pub fn Floor::explored(self : Floor) -> Int32 {
  let mut seen = 0
  let mut all = 0
  for at in 0..<self.cells.length() {
    if self.walkable(at) {
      all += 1
      if self.known[at] {
        seen += 1
      }
    }
  }
  seen * 100 / all
}
