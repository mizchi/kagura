///|
pub(all) struct Brain {
  /// How much the damage it may take next turn weighs against what it gains.
  /// 0 charges at anything in reach.
  caution : Double
  /// Size of the random part of every score. Breaks ties when small and makes
  /// mistakes when large.
  wobble : Double
}

///|
/// Points lost per step still to walk to a goal.
let step_worth : Double = 13.0

///|
/// What a side knows while it picks one move. Rebuilt after every move, because
/// every move changes what is safe and what is in reach.
priv struct View {
  foes : Array[Troop]
  /// Cells each foe could strike next turn, in the order of `foes`.
  threats : Array[Array[Bool]]
  /// Building each unit on foot is heading for, by unit id.
  errands : Map[Int32, Int32]
  home : Int32
  enemy_home : Int32
  /// Caution once the balance of the armies is counted in: the side that is
  /// ahead presses on, so a won position does not turn into a stand-off.
  fear : Double
}

///|
/// Play one move for the side to move: the best order of any unit, or failing
/// that one purchase. False when there is nothing left but to end the turn.
///
/// Every order of every unit is tried on paper first, return strike and next
/// turn's danger included.
pub fn World::think(self : World, brain : Brain) -> Bool {
  guard self.winner is None else { return false }
  let ready = self.army(self.turn).filter(unit => !unit.done)
  if ready.length() == 0 {
    return self.shop()
  }
  let view = self.look(brain)
  let mut best = -1.0e9
  let mut chosen = (ready[0], ready[0].cell, Order::Wait)
  for unit in ready {
    let reach = self.reach(unit)
    let base = self.standing(view, unit, unit.cell, unit.hp, None)
    for cell in reach.cells {
      fn consider(order : Order, gain : Double) {
        let score = gain + self.rng.unit() * brain.wobble
        if score > best {
          best = score
          chosen = (unit, cell, order)
        }
      }

      let here = self.standing(view, unit, cell, unit.hp, None) - base
      consider(Wait, here)
      if self.can_capture(unit, cell) {
        consider(Capture, here + self.capture_worth(unit, cell))
      }
      for target in self.targets(unit, cell) {
        let forecast = self.forecast(unit, cell, target)
        let left = unit.hp - forecast.taken
        let after = if left > 0 {
          self.standing(
            view,
            unit,
            cell,
            left,
            Some((target, target.hp - forecast.dealt)),
          )
        } else {
          0.0
        }
        consider(
          Attack(target),
          after - base + self.attack_worth(view, unit, target, forecast),
        )
      }
    }
  }
  self.act(chosen.0, chosen.1, chosen.2)
}

///|
fn World::look(self : World, brain : Brain) -> View {
  let side = self.turn
  let odds = self.strength(side.other()).to_double() /
    self.strength(side).max(1).to_double()
  let foes = self.army(side.other())
  let home = self.base(side)
  {
    foes,
    threats: foes.map(foe => self.threat(foe)),
    errands: self.errands(side, home),
    home,
    enemy_home: self.base(side.other()),
    fear: brain.caution * (odds * odds).clamp(min=0.2, max=1.2),
  }
}

///|
/// Send each unit on foot to a different building, nearest pairs first. Of two
/// equally near, the one farther from home goes first: the other can wait.
fn World::errands(self : World, side : Side, home : Int32) -> Map[Int32, Int32] {
  let pairs : Array[(Double, Int32, Int32)] = []
  for unit in self.units {
    if unit.side == side && unit.kind.stats().foot {
      for cell, ground in self.terrain {
        if ground.building() && self.owners[cell] != Some(side) {
          let far = self.walks.far(true, unit.cell, cell).to_double()
          let remote = self.walks.far(true, home, cell).to_double() * 0.05
          let worth = remote +
            (match ground {
              Base => 4.0
              Factory => 1.5
              _ => 0.0
            })
          pairs.push((far - worth, unit.id, cell))
        }
      }
    }
  }
  pairs.sort_by((a, b) => a.0.compare(b.0))
  let errands : Map[Int32, Int32] = Map([])
  let claimed : Array[Int32] = []
  for pair in pairs {
    if !errands.contains(pair.1) && !claimed.contains(pair.2) {
      errands[pair.1] = pair.2
      // Any number may march on the enemy base.
      if self.terrain[pair.2] != Base {
        claimed.push(pair.2)
      }
    }
  }
  errands
}

///|
fn price(kind : UnitKind, hp : Int32) -> Double {
  kind.stats().cost.to_double() * hp.to_double() / full_hp.to_double()
}

///|
/// Worth of ending the turn here: closer to the errand, out of danger.
/// `struck` is a foe hit on the way, with the strength it is left with.
fn World::standing(
  self : World,
  view : View,
  unit : Troop,
  cell : Int32,
  hp : Int32,
  struck : (Troop, Int32)?,
) -> Double {
  let mut score = self.nearness(view, unit, cell)
  if view.fear > 0.0 {
    let cover = self.cover(cell)
    let mut harm = 0
    for i, foe in view.foes {
      if view.threats[i][cell] {
        let strength = match struck {
          Some((target, left)) if target.id == foe.id => left
          _ => foe.hp
        }
        if strength > 0 {
          harm += strike(foe.kind, strength, unit.kind, cover)
        }
      }
    }
    score -= view.fear * price(unit.kind, harm.min(hp))
    if harm >= hp {
      score -= view.fear * 0.3 * unit.kind.stats().cost.to_double()
    }
  }
  if self.owners[cell] == Some(unit.side) {
    if hp < full_hp {
      score += price(unit.kind, repair.min(full_hp - hp)) * 0.5
    }
    // Do not stand in the factory door.
    if self.terrain[cell] == Factory {
      score -= 60.0
    }
  }
  if cell == view.home && self.home_danger(view) <= 3 {
    score += 300.0
  }
  score
}

///|
/// Steps the nearest enemy able to capture needs to get to the base.
fn World::home_danger(self : World, view : View) -> Int32 {
  let mut nearest = blocked
  for foe in view.foes {
    if foe.kind.stats().foot {
      nearest = nearest.min(self.walks.far(true, foe.cell, view.home))
    }
  }
  nearest
}

///|
fn World::nearness(
  self : World,
  view : View,
  unit : Troop,
  cell : Int32,
) -> Double {
  let stats = unit.kind.stats()
  if stats.foot && view.errands.get(unit.id) is Some(goal) {
    return 0.0 -
      step_worth * self.walks.far(true, cell, goal).min(40).to_double()
  }
  let mut best = 0.0 -
    step_worth *
    self.walks.far(stats.foot, cell, view.enemy_home).min(40).to_double()
  for foe in view.foes {
    // Mountains cannot be driven onto, so measure those as the crow flies.
    let far = self.walks
      .far(stats.foot, cell, foe.cell)
      .min(self.grid.manhattan(cell, foe.cell) + 4)
    let short = (far - stats.far).max(0)
    let worth = unit.kind.power(foe.kind).to_double() * 6.0 -
      step_worth * short.to_double()
    if worth > best {
      best = worth
    }
  }
  best
}

///|
fn World::capture_worth(self : World, unit : Troop, cell : Int32) -> Double {
  let worth = match self.terrain[cell] {
    Base => 1500.0
    Factory => 420.0
    // Houses decide the count at the end.
    _ => if self.turns_left() <= 3 { 420.0 } else { 260.0 }
  }
  let left = self.claims[cell]
  if unit.hp >= left {
    worth * (if self.terrain[cell] == Base { 100.0 } else { 1.2 })
  } else {
    worth * unit.hp.to_double() / full_claim.to_double() +
    worth * (full_claim - left).to_double() / full_claim.to_double() * 0.5
  }
}

///|
fn World::attack_worth(
  self : World,
  view : View,
  unit : Troop,
  target : Troop,
  forecast : Forecast,
) -> Double {
  let mut score = price(target.kind, forecast.dealt) -
    price(unit.kind, forecast.taken) * 0.9
  if forecast.kills {
    score += target.kind.stats().cost.to_double() * 0.3
  }
  // Each point of strength taken off a capturer also undoes its work.
  let share = forecast.dealt.to_double() / full_hp.to_double()
  if self.claims[target.cell] < full_claim {
    score += if target.cell == view.home {
      3000.0 * share + (if forecast.kills { 5000.0 } else { 0.0 })
    } else {
      160.0 * share
    }
  }
  if target.kind.stats().foot &&
    self.walks.far(true, target.cell, view.home) <= 6 {
    score += 150.0 * share
  }
  score
}

///|
fn World::shop(self : World) -> Bool {
  for cell, ground in self.terrain {
    if ground == Factory &&
      self.owners[cell] == Some(self.turn) &&
      self.ground[cell] < 0 &&
      self.pick() is Some(kind) &&
      self.build(kind, cell) {
      return true
    }
  }
  false
}

///|
/// What to build next, or None to keep the gold: whatever does best against the
/// enemy's army for its price, slow units counting for less.
fn World::pick(self : World) -> UnitKind? {
  let gold = self.gold(self.turn)
  let market = self.stage.market
  let affordable = market.filter(kind => kind.stats().cost <= gold)
  if affordable.length() == 0 {
    return None
  }
  // Somebody has to walk to the buildings.
  let walkers = self
    .army(self.turn)
    .iter()
    .filter(unit => unit.kind.stats().foot)
    .count()
  if walkers == 0 {
    return Some(Infantry)
  }
  let foes = self.army(self.turn.other())
  let mut best : UnitKind? = None
  let mut top = -1.0e9
  for kind in market {
    let score = suits(kind, foes) + self.rng.unit() * 0.3
    if score > top {
      top = score
      best = Some(kind)
    }
  }
  guard best is Some(kind) else { return None }
  if affordable.contains(kind) {
    return best
  }
  if walkers < 3 {
    return Some(Infantry)
  }
  // Save up only when the right unit is a turn away and nothing in reach is
  // half as good.
  let second = affordable.fold(init=affordable[0], (best, kind) => {
    if suits(kind, foes) > suits(best, foes) {
      kind
    } else {
      best
    }
  })
  let soon = gold + self.houses(self.turn) * income
  if kind.stats().cost <= soon && suits(second, foes) * 2.0 < top {
    None
  } else {
    Some(second)
  }
}

///|
/// Average strike against this army less half of what it strikes back with,
/// discounted for slow units and for price.
fn suits(kind : UnitKind, foes : Array[Troop]) -> Double {
  let stats = kind.stats()
  let mut gives = 0.0
  let mut takes = 0.0
  let mut weight = 0.0
  for foe in foes {
    let worth = price(foe.kind, foe.hp)
    gives += worth * kind.power(foe.kind).to_double()
    takes += worth * foe.kind.power(kind).to_double()
    weight += worth
  }
  if weight == 0.0 {
    return 0.0
  }
  let mobility = 0.6 + 0.4 * (stats.pace.to_double() / 5.0).min(1.0)
  (gives - takes * 0.5) /
  weight *
  mobility /
  (stats.cost.to_double() / 200.0).sqrt()
}
