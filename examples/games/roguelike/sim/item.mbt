///|
pub let might_bonus : Int32 = 4

///|
let might_turns : Int32 = 25

///|
let haste_turns : Int32 = 14

///|
let sleep_turns : Int32 = 4

///|
let poison_dose : Int32 = 7

///|
let fear_turns : Int32 = 12

///|
/// Reach of the fire scroll.
pub let fire_radius : Int32 = 3

///|
/// Hit points the cure would give back now.
pub fn World::cure_amount(self : World) -> Int32 {
  (self.max_hp * 7 / 10).min(self.max_hp - self.hp)
}

///|
pub fn World::fire_damage(self : World) -> Int32 {
  8 + self.depth * 3
}

///|
/// Drink or read the item in this slot. Its name is known from then on.
pub fn World::use_item(self : World, slot : Int32) -> Bool {
  guard self.status == Playing && self.pack.get(slot) is Some(stack) else {
    return false
  }
  let effect = stack.effect
  stack.count -= 1
  if stack.count == 0 {
    self.pack.remove(slot) |> ignore
  }
  let floor = self.floor()
  let fresh = !self.knows(effect)
  self.named[index_of(effect)] = true
  self.events.push(Drank(effect))
  if fresh {
    self.knowledge.outcomes[effect] = self.knowledge.seen(effect) + 1
    self.events.push(LearnedEffect(effect))
  }
  match effect {
    Heal => {
      let amount = self.cure_amount()
      self.hp += amount
      self.poison = 0
      self.events.push(Healed(amount))
    }
    Haste => self.haste = haste_turns
    Might => self.might = might_turns
    Sleep =>
      for _ in 1..<sleep_turns {
        if self.status == Playing {
          self.spend()
        }
      }
    Poison => self.poison = (self.poison + poison_dose).min(max_poison)
    Teleport => self.jump()
    Fear =>
      for monster in self.visible() {
        if !(monster.mood is Asleep) {
          monster.mood = Afraid(fear_turns)
          monster.ready = false
        }
      }
    Fire =>
      for monster in self.visible() {
        if gap(monster.at, self.at) <= fire_radius {
          self.events.push(Burned(monster.at))
          self.hurt(monster, self.fire_damage())
          if monster.hp > 0 {
            self.rouse(monster, patience)
          }
        }
      }
    Map =>
      for at in 0..<floor.cells.length() {
        if floor.walkable(at) {
          floor.known[at] = true
          for step in steps {
            floor.known[at + step] = true
          }
        }
      }
    Alarm =>
      for monster in floor.monsters {
        if floor.vault is Some(room) && room.contains(monster.at) {
          // The closed room keeps the noise out.
          continue
        }
        monster.mood = Hunt(60)
        self.events.push(Noticed(monster.kind, monster.at))
      }
  }
  if self.status == Playing {
    self.spend()
  }
  true
}

///|
/// Land somewhere far from here and from everyone awake, never in the vault.
fn World::jump(self : World) -> Unit {
  let floor = self.floor()
  let reach = floor.distances(self.at, _ => true)
  let mut spots : Array[Int32] = []
  let mut need = 16
  while spots.length() == 0 && need > 0 {
    for at, far in reach {
      if far >= need &&
        floor.cells[at] == Ground &&
        !(floor.vault is Some(room) && room.contains(at)) &&
        !floor.monsters.iter().any(monster => gap(monster.at, at) <= 5) {
        spots.push(at)
      }
    }
    need -= 4
  }
  if spots.length() == 0 {
    spots = [self.at]
  }
  let from = self.at
  self.at = self.rng.pick(spots)
  for monster in floor.monsters {
    if monster.mood is Hunt(_) {
      monster.mood = Roam(self.rng.pick(steps))
      monster.ready = false
    }
  }
  self.events.push(Jumped(from, self.at))
}
