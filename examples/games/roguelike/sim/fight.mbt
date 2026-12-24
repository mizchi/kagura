///|
/// Damage of one hit now, before armor.
pub fn World::attack_range(self : World) -> (Int32, Int32) {
  let (low, high) = self.weapon.damage()
  let extra = self.strength + (if self.might > 0 { might_bonus } else { 0 })
  (low + extra, high + extra)
}

///|
fn World::learn_trait(self : World, kind : MonsterKind) -> Unit {
  let record = self.knowledge.record(kind)
  if !record.trait_seen {
    record.trait_seen = true
    self.events.push(LearnedTrait(kind))
  }
}

///|
fn World::die(self : World, cause : Cause) -> Unit {
  self.hp = 0
  self.status = Lost
  self.cause = cause
  if cause is Killed(kind) {
    self.knowledge.record(kind).deaths += 1
  }
}

///|
/// Whether a weapon in hand reaches this enemy from where the player stands.
pub fn World::reaches(self : World, monster : Monster) -> Bool {
  let far = gap(self.at, monster.at)
  if far <= 1 {
    return true
  }
  if self.weapon.kind != Spear || far != 2 || !self.lit[monster.at] {
    return false
  }
  let step = (monster.at - self.at) / 2
  steps.contains(step) &&
  self.at + step * 2 == monster.at &&
  self.floor().walkable(self.at + step)
}

///|
/// Hit an enemy in reach. An axe also hits everyone else beside the player, a
/// spear also hits whoever stands in between or behind.
pub fn World::attack(self : World, target : Monster) -> Bool {
  if self.status != Playing || !self.reaches(target) {
    return false
  }
  let floor = self.floor()
  let struck = match self.weapon.kind {
    Axe => floor.monsters.filter(monster => gap(self.at, monster.at) == 1)
    Spear => {
      let step = (target.at - self.at) / gap(self.at, target.at)
      floor.monsters.filter(monster => {
        monster.at == self.at + step ||
        (monster.at == self.at + step * 2 && floor.walkable(self.at + step))
      })
    }
    _ => [target]
  }
  for monster in struck {
    self.strike(monster)
  }
  self.spend()
  true
}

///|
fn World::strike(self : World, monster : Monster) -> Unit {
  let (low, high) = self.attack_range()
  let mut damage = self.rng.range(low, high)
  if monster.mood is Asleep {
    damage *= 2
  }
  self.hurt(monster, damage)
  if monster.kind == Skeleton {
    self.learn_trait(Skeleton)
  }
  if monster.hp > 0 && !(monster.mood is Afraid(_)) {
    self.rouse(monster, 14)
  }
  self.clatter()
}

///|
/// Wound an enemy, and collect what it was worth when it falls.
fn World::hurt(self : World, monster : Monster, damage : Int32) -> Unit {
  let stats = monster.kind.stats()
  let dealt = (damage - stats.armor).max(1)
  let pace = monster.pace()
  monster.hp -= dealt
  self.events.push(Struck(monster.kind, monster.at, dealt, monster.hp <= 0))
  if monster.pace() < pace && monster.hp > 0 {
    self.events.push(Enraged(monster.at))
  }
  if monster.hp > 0 {
    return
  }
  self.floor().monsters.retain(other => other.id != monster.id)
  self.knowledge.record(monster.kind).killed += 1
  self.xp += stats.xp
  while self.xp >= level_cost(self.level) {
    self.xp -= level_cost(self.level)
    self.level += 1
    self.perks += 1
    self.events.push(Leveled(self.level))
  }
}

///|
pub fn World::choose(self : World, perk : Perk) -> Bool {
  if self.perks == 0 || (perk == Breath && self.breath >= 2) {
    return false
  }
  self.perks -= 1
  match perk {
    Vigor => {
      self.max_hp += vigor_gain
      self.hp += vigor_gain
    }
    Strength => self.strength += 1
    Breath => self.breath += 1
  }
  true
}
