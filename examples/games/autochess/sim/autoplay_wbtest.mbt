///|
/// How an automatic player plays. Each field is a habit a person might have.
priv struct Policy {
  /// Buys nothing else.
  only : Kind?
  /// Archers in front, shields behind.
  backwards : Bool
  orders : Bool
  /// Picks the team for its bonds, not only for its strength.
  bonds : Bool
  /// Gold kept back once interest is open.
  save : Int32
  slots : Bool
  rerolls : Bool
  /// Positions tried against the shown enemy before each fight.
  tries : Int32
  rematch : Bool
}

///|
let sensible : Policy = {
  only: None,
  backwards: false,
  orders: true,
  bonds: true,
  save: 10,
  slots: true,
  rerolls: true,
  tries: 0,
  rematch: true,
}

///|
/// Rough worth of one unit, for choosing whom to field.
fn worth(kind : Kind, stars : Int32) -> Double {
  let stats = kind.stats()
  let reach = match kind {
    Flame | Cannon | Hammer => 1.8
    Spear => 1.3
    Frost | Banner => 2.4
    _ => 1.0
  }
  let hits = kind.attack(stars).to_double() *
    reach /
    (stats.period + stats.charge).to_double()
  (hits * kind.hp(stars).to_double()).sqrt()
}

///|
fn team_worth(units : Array[Recruit], bonds_count : Bool) -> Double {
  let base = units.fold(init=0.0, (sum, unit) => {
    sum + worth(unit.kind, unit.stars)
  })
  if !bonds_count {
    return base
  }
  let levels = bond_levels(units.map(unit => unit.kind))
  let mut scale = 1.0
  for level in levels {
    scale += [0.0, 0.08, 0.17][level]
  }
  base * scale
}

///|
/// The strongest team of at most `size` units.
fn best_team(
  units : Array[Recruit],
  size : Int32,
  bonds_count : Bool,
) -> Array[Recruit] {
  let mut best : Array[Recruit] = []
  let mut top = -1.0
  let chosen : Array[Recruit] = []
  let size = size.min(units.length())
  letrec search = (from : Int32) => {
    if chosen.length() == size {
      let value = team_worth(chosen, bonds_count)
      if value > top {
        top = value
        best = chosen.copy()
      }
      return
    }
    for i in from..<units.length() {
      chosen.push(units[i])
      search(i + 1)
      chosen.pop() |> ignore
    }
  }
  search(0)
  best
}

///|
let front_cells : Array[(Int32, Int32)] = [
  (3, 1),
  (3, 2),
  (3, 0),
  (3, 3),
  (2, 1),
  (2, 2),
]

///|
/// Diagonal to each other, so fire never spreads between them.
let back_cells : Array[(Int32, Int32)] = [
  (0, 0),
  (1, 3),
  (1, 1),
  (0, 2),
  (0, 3),
  (1, 0),
]

///|
fn Campaign::arrange(
  self : Campaign,
  policy : Policy,
  rng : @random.Rng,
) -> Unit {
  let team = best_team(self.units, self.slots, policy.bonds)
  let mut bench = 0
  for unit in self.units {
    unit.place = Bench(100 + bench)
    bench += 1
  }
  let mut front = 0
  let mut back = 0
  let sorted = team.copy()
  sorted.sort_by((a, b) => b.kind.hp(b.stars) - a.kind.hp(a.stars))
  for unit in sorted {
    let behind = unit.kind.is_ranged() != policy.backwards
    let (column, row) = if behind {
      back += 1
      back_cells[back - 1]
    } else {
      front += 1
      front_cells[front - 1]
    }
    unit.place = Board(column, row)
  }
  let mut slot = 0
  for unit in self.units {
    if unit.place is Bench(_) {
      unit.place = Bench(slot)
      slot += 1
    }
  }
  if policy.tries > 0 {
    self.rearrange(policy.tries, rng)
  }
}

///|
/// How well a battle without orders would end: enemy strength removed, less
/// ours lost.
fn Campaign::rehearse(self : Campaign) -> Int32 {
  let battle = self.muster()
  while battle.outcome is None {
    battle.step()
  }
  battle.strength(Ours) - battle.strength(Theirs)
}

///|
/// Keep the best of several random swaps of position.
fn Campaign::rearrange(
  self : Campaign,
  tries : Int32,
  rng : @random.Rng,
) -> Unit {
  let mut best = self.rehearse()
  for _ in 0..<tries {
    if best > 0 {
      return
    }
    let team = self.fielded()
    let unit = team[rng.below(team.length())]
    let from = unit.place
    let to : Place = Board(rng.below(half), rng.below(rows))
    self.move_unit(unit, to) |> ignore
    let value = self.rehearse()
    if value >= best {
      best = value
    } else {
      self.move_unit(unit, from) |> ignore
    }
  }
}

///|
fn Campaign::shopping(self : Campaign, policy : Policy) -> Unit {
  let mut rerolls = 0
  while true {
    let reserve = if self.open(Interest) && self.round < 10 {
      policy.save
    } else {
      0
    }
    if policy.slots &&
      self.open(Slots) &&
      self.slot_cost() is Some(cost) &&
      self.gold >= cost &&
      self.units.length() >= self.slots {
      self.add_slot() |> ignore
    }
    let mut bought = false
    // Third copies first, then second copies, then whatever fills the board.
    for want in [2, 1, 0] {
      for i in 0..<shop_size {
        guard self.shop[i] is Some(kind) else { continue }
        if policy.only is Some(only) && only != kind {
          continue
        }
        let have = self.copies(kind, 1)
        let short = self.units.length() < self.slots
        if have == want &&
          (
            want == 2 ||
            short ||
            (
              self.gold - kind.stats().cost >= reserve &&
              (want == 1 || self.units.length() < self.slots + 3)
            )
          ) &&
          self.buy(i) is Some(_) {
          bought = true
        }
      }
    }
    if bought {
      continue
    }
    if policy.rerolls &&
      self.open(Reroll) &&
      self.gold > reserve + 2 &&
      rerolls < 12 {
      rerolls += 1
      // Weakest spare makes room.
      if self.units.length() > self.slots + 5 {
        let spare = least_worth(self.units)
        self.sell(spare)
      }
      self.reroll() |> ignore
      continue
    }
    break
  }
}

///|
fn least_worth(units : Array[Recruit]) -> Recruit {
  let mut worst = units[0]
  for unit in units {
    if worth(unit.kind, unit.stars) < worth(worst.kind, worst.stars) {
      worst = unit
    }
  }
  worst
}

///|
/// Aim the bolt where it catches most, sooner when it would break a charge.
fn Battle::autocommand(self : Battle, ward : Bool) -> Unit {
  if self.order is Some(_) || self.tick < 90 || self.tick % 10 != 0 {
    return
  }
  let mut best = (0, 0, 0)
  for row in 0..<rows {
    for column in 0..<columns {
      let mut value = 0
      for fighter in self.order_targets(Bolt, column, row) {
        value += 2 + (fighter.charging > 0).to_int()
      }
      if value > best.2 {
        best = (column, row, value)
      }
    }
  }
  if ward {
    for row in 0..<rows {
      for column in 0..<columns {
        let reached = self.order_targets(Ward, column, row)
        let missing = reached.fold(init=0, (sum, ally) => {
          sum +
          (ally.max_hp - ally.hp).min(ally.max_hp * self.ward_percent / 100)
        })
        if reached.length() >= 3 && missing > self.bolt_damage * 3 {
          self.command(Ward, column, row) |> ignore
          return
        }
      }
    }
  }
  if best.2 >= 6 || (self.tick > 360 && best.2 > 0) {
    self.command(Bolt, best.0, best.1) |> ignore
  }
}

///|
/// Watch the battle through, giving the order when it looks worth it.
fn Campaign::watch(self : Campaign, policy : Policy) -> Unit {
  self.fight()
  while self.phase == Fight {
    if policy.orders && self.open(Orders) {
      self.battle.unwrap().autocommand(self.open(Ward))
    }
    self.step()
  }
}

///|
/// Play a whole run. Every loop here is bounded by the run ending, so a test
/// that returns also shows that nobody gets stuck.
fn autoplay(seed : Int32, policy : Policy) -> Campaign {
  let campaign = Campaign::new(seed)
  let rng = @random.Rng::new(seed + 31)
  while !(campaign.phase is (Cleared | Fallen)) {
    campaign.shopping(policy)
    campaign.arrange(policy, rng)
    campaign.watch(policy)
    if policy.rematch && campaign.rematch() {
      // Look for a better formation, as the report suggests.
      campaign.rearrange(12, rng)
      campaign.watch(policy)
    }
    campaign.proceed()
  }
  campaign
}

///|
/// Runs cleared out of the first `seeds`.
fn clears(policy : Policy, seeds : Int32) -> Int32 {
  let mut cleared = 0
  for seed in 1..<=seeds {
    cleared += (autoplay(seed, policy).phase == Cleared).to_int()
  }
  cleared
}

///|
test "a sensible player clears most runs" {
  assert_true(clears(sensible, 20) >= 13)
}

///|
test "one kind alone, or the starting slots alone, never clears" {
  for kind in [Kind::Archer, Shield, Blade, Spear] {
    assert_eq((kind, clears({ ..sensible, only: Some(kind), }, 5)), (kind, 0))
  }
  assert_eq(clears({ ..sensible, slots: false, }, 8), 0)
}

///|
test "each rule is worth using" {
  let plain = clears(sensible, 24)
  let habits = {
    "no orders": { ..sensible, orders: false, },
    "no bonds": { ..sensible, bonds: false, },
    "archers in front": { ..sensible, backwards: true, },
    "nothing saved": { ..sensible, save: 0, },
  }
  for name, habit in habits {
    let count = clears(habit, 24)
    assert_true(count < plain, msg="\{name}: \{count} of 24, sensible \{plain}")
  }
}

///|
/// Losses of sensible runs, and how many the same units win from other cells.
fn second_chances(seeds : Int32) -> (Int32, Int32) {
  let mut lost = 0
  let mut turned = 0
  for seed in 1..<=seeds {
    let campaign = Campaign::new(seed)
    let rng = @random.Rng::new(seed + 31)
    while !(campaign.phase is (Cleared | Fallen)) {
      campaign.shopping(sensible)
      campaign.arrange(sensible, rng)
      campaign.watch(sensible)
      if campaign.harm > 0 {
        lost += 1
        campaign.rematches = 1
        campaign.rematch() |> ignore
        campaign.rearrange(30, rng)
        campaign.watch(sensible)
        turned += (campaign.harm == 0).to_int()
      }
      campaign.proceed()
    }
  }
  (lost, turned)
}

///|
test "standing elsewhere turns many lost battles" {
  let (lost, turned) = second_chances(20)
  assert_true(lost >= 8)
  assert_true(turned * 3 >= lost)
}

///|
test "a run that never fields anyone falls instead of going on" {
  let campaign = Campaign::new(1)
  let mut battles = 0
  while !(campaign.phase is (Cleared | Fallen)) {
    campaign.watch(sensible)
    battles += 1
    assert_eq(campaign.clues(), [Nobody])
    campaign.proceed()
  }
  assert_true(campaign.phase == Fallen)
  assert_true(battles <= 6)
}
