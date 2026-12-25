///|
pub struct Stack {
  effect : Effect
  mut count : Int32
}

///|
pub struct World {
  knowledge : Knowledge
  floors : Array[Floor]
  mut depth : Int32
  mut at : Int32
  mut hp : Int32
  mut max_hp : Int32
  mut level : Int32
  mut xp : Int32
  /// Levels gained and not yet spent on a perk.
  mut perks : Int32
  mut strength : Int32
  mut breath : Int32
  mut armor : Int32
  mut weapon : Weapon
  pack : Array[Stack]
  /// Effects recognised in this attempt.
  named : Array[Bool]
  /// Which bottle or seal each effect wears this time.
  looks : Array[Int32]
  /// Turns the torch still burns. It heals nobody once it is out.
  mut torch : Int32
  mut turn : Int32
  /// Actions so far. Hasted ones count too, though two of them make one turn.
  mut acts : Int32
  mut haste : Int32
  mut might : Int32
  mut poison : Int32
  mut status : Status
  mut cause : Cause
  events : Array[Event]
  /// Cells lit now.
  mut lit : Array[Bool]
  /// Kinds met in this attempt.
  met : Array[MonsterKind]
  /// Turn on which the current danger began, or -1.
  mut alarm_since : Int32
  priv rng : @random.Rng
  priv seed : Int32
  /// Time left over from hasted actions, below one turn.
  priv mut clock : Int32
}

///|
let start_hp : Int32 = 26

///|
pub let start_torch : Int32 = 400

///|
/// Oil waiting at the foot of every new stair. Staying longer never earns any.
pub let stair_oil : Int32 = 300

///|
let max_torch : Int32 = 900

///|
/// Turns between two wounds from the cold, once the torch is out.
let cold_period : Int32 = 8

///|
pub fn World::new(
  seed : Int32,
  knowledge~ : Knowledge = Knowledge::new(),
) -> World {
  let rng = @random.Rng::new(seed)
  let potions = [0, 1, 2, 3, 4]
  let scrolls = [0, 1, 2, 3, 4]
  rng.shuffle(potions)
  rng.shuffle(scrolls)
  let floor = build(rng, 1)
  knowledge.attempts += 1
  knowledge.deepest = knowledge.deepest.max(1)
  let world : World = {
    knowledge,
    floors: [floor],
    depth: 1,
    at: floor.start,
    hp: start_hp,
    max_hp: start_hp,
    level: 1,
    xp: 0,
    perks: 0,
    strength: 0,
    breath: 0,
    armor: 0,
    weapon: { kind: Dagger, plus: 0, },
    pack: [],
    named: Array::make(effects.length(), false),
    looks: [..potions, ..scrolls],
    torch: start_torch,
    turn: 0,
    acts: 0,
    haste: 0,
    might: 0,
    poison: 0,
    status: Playing,
    cause: Nobody,
    events: [],
    lit: [],
    met: [],
    alarm_since: -1,
    rng,
    seed,
    clock: 0,
  }
  world.look()
  world
}

///|
pub fn World::floor(self : World) -> Floor {
  self.floors[self.depth - 1]
}

///|
fn index_of(effect : Effect) -> Int32 {
  effects.search(effect).unwrap()
}

///|
/// Whether the player can name this effect in this attempt.
pub fn World::knows(self : World, effect : Effect) -> Bool {
  self.named[index_of(effect)]
}

///|
/// The bottle color or seal, 0 to 4, that hides this effect.
pub fn World::look_of(self : World, effect : Effect) -> Int32 {
  self.looks[index_of(effect)]
}

///|
fn World::sight(self : World) -> Int32 {
  if self.torch > 0 {
    sight
  } else {
    dark_sight
  }
}

///|
/// Refresh the lit cells, what they reveal, and who has been met.
fn World::look(self : World) -> Unit {
  let floor = self.floor()
  self.lit = floor.view(self.at, self.sight())
  for at, lit in self.lit {
    if lit {
      floor.known[at] = true
    }
  }
  for loot in floor.loot {
    if self.lit[loot.at] {
      loot.marked = true
    }
  }
  for monster in floor.monsters {
    if self.lit[monster.at] {
      monster.marked = true
      if !self.met.contains(monster.kind) {
        self.met.push(monster.kind)
        self.knowledge.record(monster.kind).met += 1
      }
    }
  }
}

///|
pub fn World::visible(self : World) -> Array[Monster] {
  self.floor().monsters.filter(monster => self.lit[monster.at])
}

///|
/// The enemy the player sees at this cell.
pub fn World::visible_at(self : World, at : Int32) -> Monster? {
  if self.lit[at] {
    self.floor().monster_at(at)
  } else {
    None
  }
}

///|
/// Enemies in view that are fighting, or about to notice, nearest first.
pub fn World::foes(self : World) -> Array[Monster] {
  let foes = self
    .visible()
    .filter(monster => monster.mood is (Hunt(_) | Roam(_)))
  foes.sort_by((a, b) => gap(a.at, self.at) - gap(b.at, self.at))
  foes
}

///|
/// Someone is after the player, in view or just around the corner.
pub fn World::hunted(self : World) -> Bool {
  self.floor().monsters.iter().any(monster => monster.mood is Hunt(_))
}

///|
/// Turns between two recovered hit points.
pub fn World::recovery(self : World) -> Int32 {
  4 - self.breath
}

///|
/// Let time pass for everyone after the player acted.
fn World::spend(self : World) -> Unit {
  let time = if self.haste > 0 { 5 } else { 10 }
  self.acts += 1
  self.look()
  self.enemies_act(time)
  self.clock += time
  if self.clock >= 10 {
    self.clock -= 10
    self.upkeep()
  }
  self.look()
  if self.danger() is (Grave | Lethal) {
    if self.alarm_since < 0 {
      self.alarm_since = self.turn
    }
  } else if !self.hunted() {
    self.alarm_since = -1
  }
}

///|
/// Once per full turn: torch, wounds, and wearing off.
fn World::upkeep(self : World) -> Unit {
  if self.status != Playing {
    return
  }
  self.turn += 1
  if self.haste > 0 {
    self.haste -= 1
  }
  if self.might > 0 {
    self.might -= 1
  }
  if self.torch > 0 {
    self.torch -= 1
    if self.torch == 0 {
      self.events.push(TorchOut)
    }
  } else if self.turn % cold_period == 0 {
    self.hp -= 1
    self.events.push(Chilled)
    if self.hp <= 0 {
      self.die(Cold)
      return
    }
  }
  if self.poison > 0 {
    self.poison -= 1
    // Poison weakens but does not kill: nobody should fall after the fight.
    if self.hp > 1 {
      self.hp -= 1
    }
  } else if self.torch > 0 &&
    self.hp < self.max_hp &&
    self.turn % self.recovery() == 0 &&
    !self.hunted() {
    self.hp += 1
  }
}

///|
/// An attempt that has come to the last floor and stands next to the light, with
/// the way there known and nobody around. For starting late.
pub fn World::beside_light(seed : Int32) -> World {
  let world = World::new(seed)
  while world.floors.length() < depth_count {
    world.floors.push(build(world.rng, world.floors.length() + 1))
  }
  world.depth = depth_count
  let floor = world.floor()
  floor.monsters.clear()
  guard! floor.cells.search(Light) is Some(light)
  let reach = floor.distances(light, _ => true)
  for at, away in reach {
    if away == 1 {
      world.at = at
    }
    if away >= 0 {
      for step in steps {
        floor.known[at + step] = true
      }
    }
  }
  world.look()
  world
}

///|
/// Step onto a neighbouring cell. Enemies in the way are not attacked here.
pub fn World::walk(self : World, to : Int32) -> Bool {
  let floor = self.floor()
  if self.status != Playing ||
    !steps.contains(to - self.at) ||
    !floor.walkable(to) ||
    floor.monster_at(to) is Some(_) {
    return false
  }
  self.at = to
  if floor.cells[to] == Light {
    self.status = Won
    self.knowledge.wins += 1
    return true
  }
  self.pick_up()
  if floor.cells[to] == VaultDoor && self.depth == depth_count {
    // The last door is heard: the light is never taken from a sleeper.
    for monster in floor.monsters {
      if monster.kind == Guardian && monster.mood is Asleep {
        self.rouse(monster, 60)
      }
    }
  }
  self.spend()
  true
}

///|
/// Let one turn pass on purpose.
pub fn World::wait(self : World) -> Bool {
  if self.status != Playing {
    return false
  }
  self.spend()
  true
}

///|
fn World::pick_up(self : World) -> Unit {
  let floor = self.floor()
  guard floor.loot_at(self.at) is Some(loot) else { return }
  match loot.item {
    Dose(effect) => {
      match self.pack.iter().find_first(stack => stack.effect == effect) {
        Some(stack) => stack.count += 1
        None => self.pack.push({ effect, count: 1, })
      }
      self.events.push(Found(loot.item))
    }
    Plate => {
      self.armor += 1
      self.events.push(Armored)
    }
    Arm(_) => {
      if !loot.passed {
        self.events.push(Found(loot.item))
      }
      loot.passed = true
      return
    }
  }
  floor.loot.retain(other => other.at != self.at)
}

///|
/// Weapon lying under the player.
pub fn World::weapon_here(self : World) -> Weapon? {
  match self.floor().loot_at(self.at) {
    Some({ item: Arm(weapon), .. }) => Some(weapon)
    _ => None
  }
}

///|
/// Take the weapon underfoot and leave the old one in its place.
pub fn World::swap_weapon(self : World) -> Bool {
  guard self.status == Playing && self.weapon_here() is Some(weapon) else {
    return false
  }
  let floor = self.floor()
  floor.loot.retain(other => other.at != self.at)
  floor.loot.push({
    at: self.at,
    item: Arm(self.weapon),
    marked: true,
    passed: true,
  })
  self.weapon = weapon
  self.spend()
  true
}

///|
/// Take the stairs underfoot. Awake enemies beside the player come along.
pub fn World::take_stairs(self : World) -> Bool {
  let here = self.floor()
  let to = match here.cells[self.at] {
    Down => self.depth + 1
    Up => self.depth - 1
    _ => return false
  }
  if self.status != Playing {
    return false
  }
  let followers = here.monsters.filter(monster => {
    monster.mood is Hunt(_) && gap(monster.at, self.at) == 1
  })
  here.monsters.retain(monster => {
    !followers.iter().any(other => other.id == monster.id)
  })
  for monster in here.monsters {
    if monster.mood is (Hunt(_) | Afraid(_)) {
      self.shake_off(monster)
    }
  }
  let first = to > self.floors.length()
  if first {
    self.floors.push(build(self.rng, to))
    self.torch = (self.torch + stair_oil).min(max_torch)
    self.knowledge.deepest = self.knowledge.deepest.max(to)
  }
  let arriving_down = to > self.depth
  self.depth = to
  let floor = self.floor()
  self.at = if arriving_down { floor.up } else { floor.down }
  // Someone may be standing on the stairs we come out of.
  if floor.monster_at(self.at) is Some(monster) {
    monster.at = self.free_beside(self.at)
  }
  self.events.push(Arrived(to, first))
  for monster in followers {
    monster.at = self.free_beside(self.at)
    monster.ready = false
    monster.energy = -10
    floor.monsters.push(monster)
    self.events.push(Followed(monster.kind))
  }
  self.spend()
  true
}

///|
/// A free cell as close to `at` as possible.
fn World::free_beside(self : World, at : Int32) -> Int32 {
  let floor = self.floor()
  let reach = floor.distances(at, _ => true)
  nearest(reach, cell => floor.monster_at(cell) is None).unwrap_or(at)
}

///|
/// The state a test or an outside observer needs.
pub fn World::state(self : World) -> Map[String, Json] {
  let (x, y) = grid.place(self.at)
  {
    "status": match self.status {
      Playing => "playing"
      Won => "won"
      Lost => "lost"
    },
    "seed": self.seed,
    "depth": self.depth,
    "turn": self.turn,
    "x": x,
    "y": y,
    "hp": self.hp,
    "max_hp": self.max_hp,
    "level": self.level,
    "torch": self.torch,
    "pack": self.pack.fold(init=0, (sum, stack) => sum + stack.count),
    "visible": self.visible().length(),
    "hunted": self.hunted(),
  }
}
