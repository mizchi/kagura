///|
pub fn Campaign::copies(self : Campaign, kind : Kind, stars : Int32) -> Int32 {
  self.units.filter(unit => unit.kind == kind && unit.stars == stars).length()
}

///|
fn Campaign::free_bench(self : Campaign) -> Int32? {
  for i in 0..<bench_size {
    if self.at(Bench(i)) is None {
      return Some(i)
    }
  }
  None
}

///|
/// Why this offer cannot be bought, or "" when it can.
pub fn Campaign::buy_problem(self : Campaign, index : Int32) -> String {
  guard self.phase == Prepare && self.shop[index] is Some(kind) else {
    return "売り切れです"
  }
  if self.gold < kind.stats().cost {
    "金が足りません"
  } else if self.free_bench() is None && self.copies(kind, 1) < 2 {
    "控えがいっぱいです。並べるか、売ってください"
  } else {
    ""
  }
}

///|
/// Whether anything in the shop can be bought.
pub fn Campaign::can_buy(self : Campaign) -> Bool {
  for i in 0..<shop_size {
    if self.buy_problem(i) == "" {
      return true
    }
  }
  false
}

///|
/// Buy an offer. Returns the unit it became, which has more stars when it was
/// the third copy.
pub fn Campaign::buy(self : Campaign, index : Int32) -> Recruit? {
  guard self.buy_problem(index) == "" && self.shop[index] is Some(kind) else {
    return None
  }
  let cost = kind.stats().cost
  self.gold -= cost
  self.shop[index] = None
  // A full bench is fine for a third copy: it merges away at once.
  let unit = {
    id: self.next_id,
    kind,
    stars: 1,
    place: Bench(self.free_bench().unwrap_or(-1)),
    paid: cost,
  }
  self.next_id += 1
  self.units.push(unit)
  Some(self.merge(unit))
}

///|
fn Campaign::merge(self : Campaign, unit : Recruit) -> Recruit {
  if unit.stars == max_stars {
    return unit
  }
  let same = self.units.filter(other => {
    other.kind == unit.kind && other.stars == unit.stars
  })
  if same.length() < 3 {
    return unit
  }
  // The one on the board keeps its place.
  let kept = same
    .iter()
    .find_first(other => other.place is Board(_, _))
    .unwrap_or(same[0])
  for other in same {
    if other.id != kept.id {
      kept.paid += other.paid
    }
  }
  self.units.retain(other => {
    other.id == kept.id || !same.iter().any(spent => spent.id == other.id)
  })
  kept.stars += 1
  self.merge(kept)
}

///|
pub fn Recruit::refund(self : Recruit) -> Int32 {
  (self.paid + 1) / 2
}

///|
pub fn Campaign::sell(self : Campaign, unit : Recruit) -> Unit {
  self.gold += unit.refund()
  self.units.retain(other => other.id != unit.id)
}

///|
/// Weights of the 1, 2 and 3 gold recruits in a round's shop.
fn shop_odds(round : Int32) -> Array[Int32] {
  if round <= 2 {
    [100, 0, 0]
  } else if round <= 5 {
    [65, 35, 0]
  } else if round <= 8 {
    [45, 40, 15]
  } else {
    [30, 40, 30]
  }
}

///|
fn Campaign::restock(self : Campaign) -> Unit {
  let weights = recruits.map(kind => {
    shop_odds(self.round)[kind.stats().cost - 1]
  })
  for i in 0..<shop_size {
    self.shop[i] = Some(recruits[self.shop_rng.weighted(weights)])
  }
}

///|
pub fn Campaign::reroll(self : Campaign) -> Bool {
  if !self.open(Reroll) || self.gold < reroll_cost {
    return false
  }
  self.gold -= reroll_cost
  self.restock()
  true
}

///|
/// Price of the next board slot, or None at the limit.
pub fn Campaign::slot_cost(self : Campaign) -> Int32? {
  if self.slots < max_slots {
    Some(4 + (self.slots - 3) * 2)
  } else {
    None
  }
}

///|
pub fn Campaign::add_slot(self : Campaign) -> Bool {
  guard self.open(Slots) && self.slot_cost() is Some(cost) && self.gold >= cost else {
    return false
  }
  self.gold -= cost
  self.slots += 1
  true
}
