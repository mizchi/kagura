///|
/// The most promising thing to do now. The hint bar puts it into words, and the
/// tests play whole games by it, so the advice is known to be worth following.
#derive(Debug)
pub(all) enum Advice {
  /// Fight this one where the player stands.
  Fight(Monster)
  /// A heavy blow is coming: step here.
  Dodge(Int32)
  /// It has to come closer first.
  Hold
  /// Walk into this corridor cell; the number is the outlook there.
  Lane(Int32, Int32)
  /// Everyone awake is slower than the player.
  Outwalk(Int32)
  /// Stairs at this cell, this many steps away.
  Flee(Int32, Int32)
  UseStairs
  /// A recognised item in this slot helps.
  Use(Int32, Effect)
  /// Nothing known is left; this unknown item might help.
  Gamble(Int32)
  /// Nothing is around: find out what this is.
  Try(Int32)
  Rest
  Swap
  Explore
  /// The floor is seen; the vault is not.
  Vault(Int32)
  /// Stairs down, or the light.
  Onward(Int32)
}

///|
fn World::slot_of(self : World, effect : Effect) -> Int32? {
  if !self.knows(effect) {
    return None
  }
  for slot, stack in self.pack {
    if stack.effect == effect {
      return Some(slot)
    }
  }
  None
}

///|
/// The unknown stack with the most copies: the cheapest to learn from.
fn World::unknown_slot(self : World, wanted : (Effect) -> Bool) -> Int32? {
  let mut best : Int32? = None
  let mut most = 0
  for slot, stack in self.pack {
    if !self.knows(stack.effect) && wanted(stack.effect) && stack.count > most {
      best = Some(slot)
      most = stack.count
    }
  }
  best
}

///|
/// Holds a recognised item that ends any fight.
pub fn World::known_escape(self : World) -> Bool {
  self.pack
  .iter()
  .any(stack => stack.effect.is_escape() && self.knows(stack.effect))
}

///|
pub fn World::advice(self : World) -> Advice {
  let foes = self.foes()
  if foes.length() == 0 {
    return self.calm_advice()
  }
  if self.light_run(foes) is Some(light) {
    return Onward(light)
  }
  // A raised weapon comes first: one step makes it miss. Two brutes, or one
  // that runs, leave no turn to hit back, so a wound that can be borne is.
  let brutes = foes.filter(foe => foe.kind.is_brute())
  let pressed = brutes.length() > 1 || brutes.iter().any(foe => foe.pace() < 10)
  let now = self.threat(self.at)
  if !pressed || now * 2 > self.hp {
    for foe in foes {
      if foe.kind.is_brute() && foe.ready && gap(foe.at, self.at) <= 1 {
        if self.safer_step(foes) is Some(to) {
          return Dodge(to)
        }
      }
    }
  }
  if self.danger() is (Grave | Lethal) && self.way_out(foes) is Some(escape) {
    return escape
  }
  if foes.length() > 1 && self.lane_near(foes) is Some((at, hope)) {
    // Worth the walk only when it saves a real part of the fight.
    if hope > self.outlook() + self.max_hp / 8 {
      return Lane(at, hope)
    }
  }
  self.stand(foes)
}

///|
/// The light, when nobody can cut the player off from it.
fn World::light_run(self : World, foes : Array[Monster]) -> Int32? {
  let floor = self.floor()
  guard self.depth == depth_count && floor.vault is Some(room) else {
    return None
  }
  let light = room.center()
  guard self.steps_to(light) is Some(far) else { return None }
  if foes.iter().all(foe => gap(foe.at, light) * foe.pace() / 10 > far) {
    Some(light)
  } else {
    None
  }
}

///|
/// Hit whoever is in reach, weakest first; let the others come.
fn World::stand(self : World, foes : Array[Monster]) -> Advice {
  let mut best : Monster? = None
  for foe in foes {
    if self.reaches(foe) {
      let better = match best {
        Some(other) =>
          if foe.kind.is_brute() != other.kind.is_brute() {
            other.kind.is_brute()
          } else {
            foe.hp < other.hp
          }
        None => true
      }
      if better {
        best = Some(foe)
      }
    }
  }
  match best {
    Some(foe) => Fight(foe)
    // Archers do not come closer, so the player has to, unless others arrive
    // first anyway.
    None => if foes[0].kind == Archer { Fight(foes[0]) } else { Hold }
  }
}

///|
/// Neighbouring cell where the next turn hurts least, if it beats staying.
/// Among equals, toward a corridor when there are several enemies, otherwise
/// toward open ground.
fn World::safer_step(self : World, foes : Array[Monster]) -> Int32? {
  let floor = self.floor()
  let lane = if foes.length() > 1 { self.lane_near(foes) } else { None }
  let mut best : Int32? = None
  let mut least = self.threat(self.at)
  let mut room = -1
  for step in steps {
    let to = self.at + step
    if !floor.walkable(to) || floor.monster_at(to) is Some(_) {
      continue
    }
    let threat = self.threat(to)
    let open = match lane {
      Some((at, _)) => 40 - gap(to, at)
      None => floor.openness(to)
    }
    if threat < least || (threat == least && best is Some(_) && open > room) {
      best = Some(to)
      least = threat
      room = open
    }
  }
  best
}

///|
/// The corridor cell to back into, and what the fight looks like from there.
pub fn World::lane_near(self : World, foes : Array[Monster]) -> (Int32, Int32)? {
  let floor = self.floor()
  if floor.openness(self.at) <= 2 {
    return None
  }
  let reach = floor.distances(self.at, at => {
    floor.known[at] && floor.monster_at(at) is None
  })
  let mut best : Int32? = None
  let mut nearest = 7
  for at, far in reach {
    if far > 0 &&
      far < nearest &&
      floor.openness(at) <= 2 &&
      // Not past anyone: they must not get there first.
      foes.iter().all(foe => gap(foe.at, at) > far) {
      best = Some(at)
      nearest = far
    }
  }
  guard best is Some(at) else { return None }
  let hope = self.outlook_of(foes, lane=true) - self.toll(foes, nearest)
  Some((at, hope))
}

///|
/// Wounds expected while walking this far with these enemies behind.
fn World::toll(self : World, foes : Array[Monster], far : Int32) -> Int32 {
  let mut sum = 0.0
  for foe in foes {
    if foe.kind == Archer || foe.pace() <= 5 {
      sum += self.side(foe).bite * far.to_double() * 0.7
    }
  }
  sum.ceil().to_int()
}

///|
/// Ways out of a losing fight, best first.
fn World::way_out(self : World, foes : Array[Monster]) -> Advice? {
  let floor = self.floor()
  let lethal = self.danger() == Lethal
  let low = self.hp * 2 < self.max_hp
  if foes.iter().all(foe => foe.pace() > 10) && self.away_from(foes) is Some(to) {
    return Some(Outwalk(to))
  }
  if self.lane_near(foes) is Some((at, hope)) &&
    hope > 0 &&
    hope > self.outlook() + 2 &&
    !lethal {
    return Some(Lane(at, hope))
  }
  if self.slot_of(Fire) is Some(slot) {
    let near = foes.filter(foe => gap(foe.at, self.at) <= fire_radius)
    if near.length() >= 2 ||
      near
      .iter()
      .any(foe => foe.hp + foe.kind.stats().armor <= self.fire_damage()) {
      return Some(Use(slot, Fire))
    }
  }
  if low && self.slot_of(Heal) is Some(slot) {
    return Some(Use(slot, Heal))
  }
  for effect in [Fear, Teleport] {
    if self.slot_of(effect) is Some(slot) {
      return Some(Use(slot, effect))
    }
  }
  if !low && self.slot_of(Might) is Some(slot) && self.might == 0 {
    return Some(Use(slot, Might))
  }
  if self.slot_of(Haste) is Some(slot) && self.haste == 0 {
    return Some(Use(slot, Haste))
  }
  if self.stairs_out(foes) is Some((at, far)) {
    return Some(if far == 0 { UseStairs } else { Flee(at, far) })
  }
  if floor.openness(self.at) > 2 || self.outlook() <= 0 {
    if self.unknown_slot(_ => true) is Some(slot) {
      return Some(Gamble(slot))
    }
  }
  if self.slot_of(Heal) is Some(slot) && self.cure_amount() * 3 > self.max_hp {
    return Some(Use(slot, Heal))
  }
  None
}

///|
/// Nearest stairs that none of these enemies reaches first, and the way there.
fn World::open_stairs(self : World, foes : Array[Monster]) -> (Int32, Int32)? {
  let floor = self.floor()
  let reach = floor.distances(self.at, at => {
    floor.known[at] && floor.monster_at(at) is None
  })
  let mut best : (Int32, Int32)? = None
  for at in [floor.up, floor.down] {
    if at >= 0 &&
      reach[at] >= 0 &&
      foes
      .iter()
      .all(foe => {
        reach[at] == 0 || gap(foe.at, at) >= reach[at] || foe.kind == Archer
      }) {
      if best is None || (best is Some((_, far)) && reach[at] < far) {
        best = Some((at, reach[at]))
      }
    }
  }
  best
}

///|
/// Stairs that would leave at least part of this fight behind.
fn World::stairs_out(self : World, foes : Array[Monster]) -> (Int32, Int32)? {
  let best = self.open_stairs(foes)
  guard best is Some((_, far)) && far <= 14 else { return None }
  // Whoever is beside the player, or runs, arrives together with them.
  let followers = foes.filter(foe => {
    gap(foe.at, self.at) <= 1 || foe.pace() <= 5
  })
  let after = self.outlook_of(followers, lane=false) - self.toll(foes, far)
  if after > self.outlook() + 2 {
    best
  } else {
    None
  }
}

///|
/// A step that opens the distance.
fn World::away_from(self : World, foes : Array[Monster]) -> Int32? {
  let floor = self.floor()
  let from = floor.distances(foes[0].at, _ => true)
  let mut best : Int32? = None
  let mut far = from[self.at]
  for step in steps {
    let to = self.at + step
    if floor.walkable(to) && floor.monster_at(to) is None && from[to] > far {
      best = Some(to)
      far = from[to]
    }
  }
  best
}

///|
/// Rough worth of a weapon: its mean damage, and what its shape adds.
fn worth(weapon : Weapon) -> Double {
  let (low, high) = weapon.damage()
  let shape = match weapon.kind {
    Axe => 1.5
    Spear => 1.0
    _ => 0.0
  }
  (low + high).to_double() / 2.0 + shape
}

///|
fn World::calm_advice(self : World) -> Advice {
  let floor = self.floor()
  for monster in self.visible() {
    if monster.mood is Afraid(_) && self.reaches(monster) {
      return Fight(monster)
    }
  }
  if self.weapon_here() is Some(weapon) && worth(weapon) > worth(self.weapon) {
    return Swap
  }
  let chasers = floor.monsters.filter(monster => monster.mood is Hunt(_))
  if self.light_run(chasers) is Some(light) {
    return Onward(light)
  }
  if self.hunted() {
    return self.await_chasers(chasers)
  }
  let hurt = self.hp * 10 < self.max_hp * 7 || self.poison > 0
  if self.visible().length() == 0 {
    // A potion may be the cure, so it is not wasted on a small wound. A scroll
    // may call everyone, so it waits for full health; and a single one may be
    // the only way out later, so it is read when there is another.
    if self.hp * 10 <= self.max_hp * 8 &&
      self.hp * 2 >= self.max_hp &&
      self.poison == 0 &&
      self.unknown_slot(effect => effect.is_potion()) is Some(slot) {
      return Try(slot)
    }
    if self.hp * 10 >= self.max_hp * 9 &&
      self.unknown_slot(effect => !effect.is_potion()) is Some(slot) &&
      (self.pack[slot].count > 1 || self.known_escape()) {
      return Try(slot)
    }
  }
  if hurt && self.torch > 0 {
    return Rest
  }
  let sleeper = self
    .visible()
    .iter()
    .find_first(monster => {
      monster.mood is Asleep && self.steps_to(monster.at) is Some(_)
    })
  if sleeper is Some(monster) &&
    self.outlook_of(self.visible(), lane=false) * 3 > self.hp {
    // The first hit counts twice, and it cannot wake behind the player later.
    return Fight(monster)
  }
  let quiet = floor.distances(self.at, self.trodden(quiet=true))
  // With little oil left, more rooms cost more than they bring.
  let spare = self.torch > 150 ||
    (self.depth == depth_count && self.vault_door() is None)
  if self.goal(quiet) is Some(_) && spare {
    return Explore
  }
  if self.depth < depth_count {
    if self.vault_door() is Some(door) && self.torch > 150 {
      return Vault(door)
    }
    if self.steps_to(floor.down) is Some(_) {
      return Onward(floor.down)
    }
    return Explore
  }
  match self.vault_door() {
    Some(door) => Onward(door)
    None => Explore
  }
}

///|
/// Whoever follows will be here in a moment. Meet it on this ground, unless
/// that fight would be the last.
fn World::await_chasers(self : World, chasers : Array[Monster]) -> Advice {
  let lane = self.floor().openness(self.at) <= 2
  if self.outlook_of(chasers, lane~) > 0 || self.hp * 3 >= self.max_hp {
    return Hold
  }
  if self.slot_of(Heal) is Some(slot) {
    return Use(slot, Heal)
  }
  if self.open_stairs(chasers) is Some((at, far)) {
    return if far == 0 { UseStairs } else { Flee(at, far) }
  }
  match self.unknown_slot(effect => effect.is_potion()) {
    Some(slot) => Gamble(slot)
    None => Hold
  }
}

///|
/// Known door of the closed room, while nobody has looked inside.
pub fn World::vault_door(self : World) -> Int32? {
  let floor = self.floor()
  guard floor.vault is Some(room) else { return None }
  if floor.cells[self.at] == VaultDoor || room.contains(self.at) {
    return None
  }
  if floor.known[cell_at(room.x, room.y)] &&
    floor.known[cell_at(room.x + room.w - 1, room.y + room.h - 1)] {
    return None
  }
  for at, cell in floor.cells {
    if cell == VaultDoor && floor.known[at] {
      return Some(at)
    }
  }
  None
}
