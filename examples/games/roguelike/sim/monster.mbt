///|
#derive(Eq, Debug)
pub(all) enum Mood {
  Asleep
  /// Wandering this way, unaware of the player.
  Roam(Int32)
  /// After the player; gives up this many turns after losing sight.
  Hunt(Int32)
  /// Running away for this many turns.
  Afraid(Int32)
}

///|
#derive(Debug)
pub struct Monster {
  id : Int32
  kind : MonsterKind
  /// Members of one pack wake together.
  pack : Int32
  mut at : Int32
  mut hp : Int32
  mut energy : Int32
  mut mood : Mood
  /// Weapon raised, or arrow on the string: the next act is the blow.
  mut ready : Bool
  /// The player has seen it.
  mut marked : Bool
}

///|
/// Time it needs for one cell now. The guardian runs once it is badly beaten, so
/// the way of fighting that wore it down stops working.
fn Monster::pace(self : Monster) -> Int32 {
  let stats = self.kind.stats()
  if self.kind == Guardian && self.hp * 3 < stats.hp {
    5
  } else {
    stats.pace
  }
}

///|
/// Turns an enemy keeps following after it lost sight of the player.
let patience : Int32 = 9

///|
let poison_bite : Int32 = 4

///|
let max_poison : Int32 = 12

///|
fn World::rouse(self : World, monster : Monster, turns : Int32) -> Unit {
  let floor = self.floor()
  let mut pack = 0
  for other in floor.monsters {
    if other.pack == monster.pack && gap(other.at, monster.at) <= 7 {
      pack += 1
      if other.mood is (Asleep | Roam(_)) {
        // Noticing takes the enemy's turn, so nobody strikes unannounced.
        other.mood = Hunt(turns)
        other.energy = other.energy.min(0)
        self.events.push(Noticed(other.kind, other.at))
      }
    }
  }
  if pack > 1 && monster.kind == Goblin {
    self.learn_trait(Goblin)
  }
}

///|
/// Let an enemy forget the player and wander off.
fn World::shake_off(self : World, monster : Monster) -> Unit {
  monster.mood = Roam(self.rng.pick(steps))
  monster.ready = false
}

///|
/// Fighting is loud: sleepers nearby may wake.
fn World::clatter(self : World) -> Unit {
  for monster in self.floor().monsters {
    if monster.mood is Asleep &&
      gap(monster.at, self.at) <= 5 &&
      self.rng.percent(10) {
      self.rouse(monster, patience)
    }
  }
}

///|
fn World::enemies_act(self : World, time : Int32) -> Unit {
  let floor = self.floor()
  if floor.monsters.length() == 0 {
    return
  }
  let trail = if floor.monsters
    .iter()
    .any(monster => monster.mood is (Hunt(_) | Afraid(_))) {
    floor.distances(self.at, _ => true)
  } else {
    []
  }
  let order = floor.monsters.copy()
  order.sort_by((a, b) => gap(a.at, self.at) - gap(b.at, self.at))
  for monster in order {
    monster.energy += time
    while monster.energy > 0 && self.status == Playing {
      monster.energy -= self.monster_act(monster, trail)
    }
  }
}

///|
/// One act of one enemy. Returns the time it took.
fn World::monster_act(
  self : World,
  monster : Monster,
  trail : Array[Int32],
) -> Int32 {
  let floor = self.floor()
  let far = gap(monster.at, self.at)
  let sees = floor.sees(monster.at, self.at, reach=self.sight())
  match monster.mood {
    Asleep => {
      if sees && self.rng.percent(if far <= 2 { 12 } else { 3 }) {
        self.rouse(monster, patience)
      }
      10
    }
    Roam(heading) => {
      if sees {
        self.rouse(monster, patience)
        return 10
      }
      self.wander(monster, heading)
      monster.pace().max(10)
    }
    Afraid(turns) => {
      monster.ready = false
      monster.mood = if turns > 1 { Afraid(turns - 1) } else { Hunt(patience) }
      if trail.length() > 0 {
        self.shuffle_step(monster, trail, away=true) |> ignore
      }
      monster.pace()
    }
    Hunt(left) => {
      if sees {
        monster.mood = Hunt(left.max(patience))
      } else if left <= 1 {
        self.shake_off(monster)
        return 10
      } else {
        monster.mood = Hunt(left - 1)
      }
      if trail.length() == 0 {
        // It was roused after the trail was laid; it starts next turn.
        return 10
      }
      self.fight(monster, trail, far, sees)
    }
  }
}

///|
fn World::fight(
  self : World,
  monster : Monster,
  trail : Array[Int32],
  far : Int32,
  sees : Bool,
) -> Int32 {
  let kind = monster.kind
  if kind.is_brute() && (far <= 1 || monster.ready) {
    if monster.ready {
      monster.ready = false
      self.events.push(Slammed(monster.at, far <= 1))
      if far <= 1 {
        self.wound(monster)
      }
    } else {
      monster.ready = true
      self.learn_trait(kind)
      self.events.push(Raised(kind, monster.at))
    }
    return 10
  }
  if kind == Archer && sees {
    if monster.ready {
      monster.ready = false
      self.events.push(Shot(monster.at))
      self.wound(monster)
    } else {
      monster.ready = true
      self.learn_trait(Archer)
      self.events.push(Aimed(monster.at))
    }
    return 10
  }
  monster.ready = false
  if far <= 1 {
    if kind == Bat && self.rng.percent(50) {
      // Flutter off instead of biting twice in a row.
      self.wander(monster, self.rng.pick(steps))
      self.learn_trait(Bat)
      return monster.pace()
    }
    self.wound(monster)
    if kind == Spider && self.status == Playing {
      self.poison = (self.poison + poison_bite).min(max_poison)
      self.events.push(Poisoned)
      self.learn_trait(Spider)
    }
    return 10
  }
  if self.shuffle_step(monster, trail, away=false) &&
    kind == Hound &&
    self.lit[monster.at] {
    self.learn_trait(Hound)
  }
  monster.pace()
}

///|
fn World::wound(self : World, monster : Monster) -> Unit {
  let stats = monster.kind.stats()
  let damage = (self.rng.range(stats.low, stats.high) - self.armor).max(1)
  self.hp -= damage
  let record = self.knowledge.record(monster.kind)
  record.worst = record.worst.max(damage)
  self.events.push(Wounded(monster.kind, damage))
  if self.hp <= 0 {
    self.die(Killed(monster.kind))
  }
}

///|
/// Move one cell along the trail, toward the player or away. When the straight
/// way is taken, slide sideways to make room around the player.
fn World::shuffle_step(
  self : World,
  monster : Monster,
  trail : Array[Int32],
  away~ : Bool,
) -> Bool {
  let floor = self.floor()
  let mut best = -1
  let mut score = if away { trail[monster.at] } else { trail[monster.at] + 1 }
  for step in steps {
    let to = monster.at + step
    if trail[to] <= 0 || floor.monster_at(to) is Some(_) {
      continue
    }
    let better = if away { trail[to] > score } else { trail[to] < score }
    if better {
      best = to
      score = trail[to]
    }
  }
  if best < 0 {
    return false
  }
  monster.at = best
  true
}

///|
fn World::wander(self : World, monster : Monster, heading : Int32) -> Unit {
  let floor = self.floor()
  fn free(at : Int32) -> Bool {
    floor.walkable(at) &&
    floor.cells[at] != VaultDoor &&
    at != self.at &&
    floor.monster_at(at) is None
  }

  let mut step = heading
  if !free(monster.at + step) || self.rng.percent(12) {
    let ways = steps.filter(step => free(monster.at + step))
    if ways.length() == 0 {
      return
    }
    // Turning straight back is the last resort, or corridors trap them.
    let onward = ways.filter(step => step != -heading)
    step = self.rng.pick(if onward.length() > 0 { onward } else { ways })
  }
  monster.at += step
  if monster.mood is Roam(_) {
    monster.mood = Roam(step)
  }
}
