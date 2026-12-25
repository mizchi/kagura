///|
pub struct Tower {
  kind : TowerKind
  column : Int32
  row : Int32
  mut level : Int32
  mut wait : Int32
  /// Everything paid for it, for the refund.
  mut spent : Int32
}

///|
pub struct Enemy {
  id : Int32
  /// The wave it came with, so a loss is charged to the right one.
  wave : Int32
  kind : EnemyKind
  max_hp : Int32
  mut hp : Int32
  /// Cells walked along the road.
  mut walked : Double
  mut chilled : Int32
}

///|
/// What happened during the last steps, for sound and effects. The view drains
/// it; the rules never read it.
#derive(Debug)
pub(all) enum Event {
  Fired(TowerKind, (Double, Double), (Double, Double))
  Hurt((Double, Double), Int32)
  Killed((Double, Double), EnemyKind)
  Leaked(Int32)
  Called(Int32)
  /// The road is empty again: gold earned, relief granted.
  Cleared(Int32, Int32)
  Boulder((Double, Double))
}

///|
#derive(Eq, Debug)
pub(all) enum Status {
  Playing
  Won
  Lost
}

///|
/// How a wave with leaks is paid for.
#derive(Eq, Debug)
pub(all) enum Income {
  /// Kills only. One bad wave delays the next tower and tends to repeat.
  KillBounty
  /// Kills, plus a one-time discount on the next build or upgrade after a leak.
  ConstructionCredit
}

///|
priv struct Spawn {
  at : Int32
  wave : Int32
  kind : EnemyKind
  hp : Int32
}

///|
pub struct World {
  income : Income
  mut status : Status
  mut gold : Int32
  mut lives : Int32
  /// Covers a shortage of up to this much, once.
  mut relief : Int32
  /// Waves called so far; also the number of the current one.
  mut wave : Int32
  towers : Array[Tower]
  enemies : Array[Enemy]
  /// Enemy every tower prefers, or -1.
  mut focus : Int32
  mut boulders : Int32
  events : Array[Event]
  /// Lives lost in each wave, by wave number - 1.
  losses : Array[Int32]
  priv spawns : Array[Spawn]
  priv mut clock : Int32
  priv mut next_id : Int32
  /// Waves called since the road was last empty.
  priv mut unpaid : Int32
  priv mut leaked : Int32
}

///|
pub let start_lives : Int32 = 12

///|
pub let max_boulders : Int32 = 2

///|
/// Gold for emptying the road, per wave called.
let clear_reward : Int32 = 25

///|
/// Extra gold for calling a wave while enemies are still walking.
pub let early_bonus : Int32 = 15

///|
/// Largest shortage one relief can cover.
let relief_amount : Int32 = 30

///|
let boulder_radius : Double = 1.25

///|
pub fn World::new(income~ : Income = ConstructionCredit) -> World {
  {
    income,
    status: Playing,
    gold: 110,
    lives: start_lives,
    relief: 0,
    wave: 0,
    towers: [],
    enemies: [],
    focus: -1,
    boulders: 1,
    events: [],
    losses: [],
    spawns: [],
    clock: 0,
    next_id: 0,
    unpaid: 0,
    leaked: 0,
  }
}

///|
/// A fort that has come through the waves before this one, with gold to build
/// what it should have by then. For starting late.
pub fn World::before(wave : Int32) -> World {
  {
    ..World::new(),
    wave: wave - 1,
    gold: 4000,
    losses: Array::make(wave - 1, 0),
  }
}

///|
/// Enemies are walking or still to come.
pub fn World::fighting(self : World) -> Bool {
  self.enemies.length() > 0 || self.spawns.length() > 0
}

///|
/// Enemies of the called waves that have not entered yet.
pub fn World::waiting(self : World) -> Int32 {
  self.spawns.length()
}

///|
pub fn World::tower_at(self : World, column : Int32, row : Int32) -> Tower? {
  self.towers
  .iter()
  .find_first(tower => tower.column == column && tower.row == row)
}

///|
pub fn World::unlocked(self : World, kind : TowerKind) -> Bool {
  self.wave >= kind.unlocked_at()
}

///|
/// Relief is not gold: it only fills the last part of one price.
pub fn World::affords(self : World, cost : Int32) -> Bool {
  self.gold + self.relief >= cost
}

///|
fn World::pay(self : World, cost : Int32) -> Unit {
  if self.gold < cost {
    self.gold = 0
    self.relief = 0
  } else {
    self.gold -= cost
  }
}

///|
/// Why a tower cannot go here, or "" when it can.
pub fn World::build_problem(
  self : World,
  kind : TowerKind,
  column : Int32,
  row : Int32,
) -> String {
  if self.status != Playing || !grid.contains(column, row) {
    "ここには建てられません"
  } else if is_road(column, row) {
    "道の上には建てられません"
  } else if self.tower_at(column, row) is Some(_) {
    "もう塔があります"
  } else if !self.unlocked(kind) {
    "まだ建てられない塔です"
  } else if !self.affords(kind.stats(1).cost) {
    "ゴールドが足りません"
  } else {
    ""
  }
}

///|
pub fn World::build(
  self : World,
  kind : TowerKind,
  column : Int32,
  row : Int32,
) -> Bool {
  if self.build_problem(kind, column, row) != "" {
    return false
  }
  let cost = kind.stats(1).cost
  self.pay(cost)
  self.towers.push({ kind, column, row, level: 1, wait: 0, spent: cost, })
  true
}

///|
/// Price of the next level, or None at the top.
pub fn Tower::upgrade_cost(self : Tower) -> Int32? {
  if self.level < max_level {
    Some(self.kind.stats(self.level + 1).cost)
  } else {
    None
  }
}

///|
pub fn World::upgrade(self : World, tower : Tower) -> Bool {
  guard tower.upgrade_cost() is Some(cost) && self.affords(cost) else {
    return false
  }
  self.pay(cost)
  tower.level += 1
  tower.spent += cost
  true
}

///|
pub fn Tower::refund(self : Tower) -> Int32 {
  self.spent * 7 / 10
}

///|
pub fn World::sell(self : World, tower : Tower) -> Unit {
  self.gold += tower.refund()
  self.towers.retain(other => !physical_equal(other, tower))
}

///|
pub fn Tower::center(self : Tower) -> (Double, Double) {
  (self.column.to_double() + 0.5, self.row.to_double() + 0.5)
}

///|
pub fn Tower::stats(self : Tower) -> TowerStats {
  self.kind.stats(self.level)
}

///|
pub fn Enemy::position(self : Enemy) -> (Double, Double) {
  road_point(self.walked)
}

///|
/// The next wave may start when every enemy of this one has entered.
pub fn World::can_call(self : World) -> Bool {
  self.status == Playing &&
  self.wave < waves.length() &&
  self.spawns.length() == 0
}

///|
/// Start the next wave. Returns the bonus for not waiting.
pub fn World::call_wave(self : World) -> Int32 {
  if !self.can_call() {
    return 0
  }
  let bonus = if self.enemies.length() > 0 { early_bonus } else { 0 }
  self.gold += bonus
  self.wave += 1
  self.unpaid += 1
  self.losses.push(0)
  if self.wave > 1 {
    self.boulders = (self.boulders + 1).min(max_boulders)
  }
  for group in waves[self.wave - 1] {
    let hp = (group.kind.stats().hp.to_double() * toughness(self.wave)).to_int()
    for i in 0..<group.count {
      self.spawns.push({
        at: self.clock + group.delay + i * group.gap,
        wave: self.wave,
        kind: group.kind,
        hp,
      })
    }
  }
  self.spawns.sort_by((a, b) => a.at - b.at)
  self.events.push(Called(self.wave))
  bonus
}

///|
fn World::hurt(
  self : World,
  enemy : Enemy,
  damage : Int32,
  pierce~ : Bool,
) -> Unit {
  if enemy.hp <= 0 {
    return
  }
  let armor = if pierce { 0 } else { enemy.kind.stats().armor }
  let dealt = (damage - armor).max(1).min(enemy.hp)
  enemy.hp -= dealt
  self.events.push(Hurt(enemy.position(), dealt))
  if enemy.hp <= 0 {
    self.gold += enemy.kind.stats().bounty
    self.events.push(Killed(enemy.position(), enemy.kind))
  }
}

///|
/// Drop a boulder: it ignores armor and hits everyone around the point.
pub fn World::drop_boulder(self : World, x : Double, y : Double) -> Bool {
  if self.boulders <= 0 || self.status != Playing {
    return false
  }
  self.boulders -= 1
  self.events.push(Boulder((x, y)))
  let damage = (55.0 * toughness(self.wave.max(1))).to_int()
  for enemy in self.enemies {
    if distance(enemy.position(), (x, y)) <= boulder_radius {
      self.hurt(enemy, damage, pierce=true)
    }
  }
  true
}

///|
pub fn World::toggle_focus(self : World, enemy : Enemy) -> Unit {
  self.focus = if self.focus == enemy.id { -1 } else { enemy.id }
}

///|
/// Prefer the focused enemy, then the one closest to the castle.
fn World::target(self : World, tower : Tower) -> Enemy? {
  let range = tower.stats().range
  let mut best : Enemy? = None
  for enemy in self.enemies {
    if enemy.hp > 0 && distance(enemy.position(), tower.center()) <= range {
      if enemy.id == self.focus {
        return Some(enemy)
      }
      match best {
        Some(other) if other.walked >= enemy.walked => ()
        _ => best = Some(enemy)
      }
    }
  }
  best
}

///|
fn World::fire(self : World, tower : Tower) -> Unit {
  if tower.wait > 0 {
    tower.wait -= 1
    return
  }
  guard self.target(tower) is Some(target) else { return }
  let stats = tower.stats()
  tower.wait = stats.period
  let at = target.position()
  self.events.push(Fired(tower.kind, tower.center(), at))
  match tower.kind {
    Bow => self.hurt(target, stats.damage, pierce=false)
    Cannon =>
      for enemy in self.enemies {
        if distance(enemy.position(), at) <= splash {
          self.hurt(enemy, stats.damage, pierce=false)
        }
      }
    Frost =>
      for enemy in self.enemies {
        if distance(enemy.position(), tower.center()) <= stats.range {
          enemy.chilled = chill_ticks
          self.hurt(enemy, stats.damage, pierce=true)
        }
      }
  }
}

///|
pub fn World::step(self : World) -> Unit {
  if self.status != Playing || !self.fighting() {
    return
  }
  self.clock += 1
  self.enter()
  for enemy in self.enemies {
    enemy.walk()
  }
  for tower in self.towers {
    self.fire(tower)
  }
  self.leak()
  self.enemies.retain(enemy => enemy.hp > 0 && enemy.walked < road_length)
  if !self.enemies.iter().any(enemy => enemy.id == self.focus) {
    self.focus = -1
  }
  if self.lives == 0 {
    self.status = Lost
  } else if !self.fighting() {
    self.settle()
  }
}

///|
/// Put the enemies on the road whose time has come.
fn World::enter(self : World) -> Unit {
  while self.spawns.length() > 0 && self.spawns[0].at < self.clock {
    let spawn = self.spawns.remove(0)
    self.enemies.push({
      id: self.next_id,
      wave: spawn.wave,
      kind: spawn.kind,
      max_hp: spawn.hp,
      hp: spawn.hp,
      walked: 0.0,
      chilled: 0,
    })
    self.next_id += 1
  }
}

///|
fn Enemy::walk(self : Enemy) -> Unit {
  let pace = if self.chilled > 0 {
    self.chilled -= 1
    chill
  } else {
    1.0
  }
  self.walked += self.kind.stats().speed / 60.0 * pace
}

///|
/// Charge the castle for those who got there.
fn World::leak(self : World) -> Unit {
  for enemy in self.enemies {
    if enemy.hp > 0 && enemy.walked >= road_length {
      let harm = enemy.kind.stats().harm
      self.lives = (self.lives - harm).max(0)
      self.leaked += 1
      self.losses[enemy.wave - 1] += harm
      self.events.push(Leaked(harm))
    }
  }
}

///|
/// The road is empty: pay for the waves and decide about relief.
fn World::settle(self : World) -> Unit {
  let earned = clear_reward * self.unpaid
  self.gold += earned
  self.relief = if self.leaked > 0 && self.income == ConstructionCredit {
    relief_amount
  } else {
    0
  }
  self.events.push(Cleared(earned, self.relief))
  self.unpaid = 0
  self.leaked = 0
  if self.wave == waves.length() {
    self.status = Won
  }
}

///|
pub fn World::snapshot(self : World) -> String {
  let losses : Json = ToJson::to_json(self.losses)
  let value : Json = {
    "status": match self.status {
      Playing => "playing"
      Won => "won"
      Lost => "lost"
    },
    "wave": self.wave,
    "gold": self.gold,
    "relief": self.relief,
    "lives": self.lives,
    "boulders": self.boulders,
    "enemies": self.enemies.length(),
    "waiting": self.spawns.length(),
    "towers": self.towers.length(),
    "losses": losses,
  }
  value.stringify()
}
