///|
#derive(Eq, Debug)
pub(all) enum Place {
  Bench(Int32)
  Board(Int32, Int32)
}

///|
pub struct Recruit {
  id : Int32
  kind : Kind
  mut stars : Int32
  mut place : Place
  /// Gold spent on every copy inside it.
  mut paid : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum Phase {
  Prepare
  Fight
  Report
  Cleared
  Fallen
}

///|
/// The parts of the next income, so it can be shown before the choice that
/// changes it.
#derive(Eq, Debug)
pub(all) struct Income {
  base : Int32
  /// For winning, or to recover after losing.
  outcome : Int32
  interest : Int32
  repay : Int32
}

///|
pub fn Income::total(self : Income) -> Int32 {
  self.base + self.outcome + self.interest - self.repay
}

///|
pub struct Campaign {
  priv shop_rng : @random.Rng
  priv enemies : Array[Lineup]
  mut phase : Phase
  mut round : Int32
  mut gold : Int32
  mut health : Int32
  /// Units that may stand on the board.
  mut slots : Int32
  /// Lost battles that may still be fought again.
  mut rematches : Int32
  units : Array[Recruit]
  shop : Array[Kind?]
  /// This round's income was partly taken early; the next one repays it.
  mut advanced : Bool
  mut losing : Int32
  mut battle : Battle?
  /// Health lost in the battle being reported.
  mut harm : Int32
  /// Health lost in each round, by round number - 1.
  losses : Array[Int32]
  priv mut next_id : Int32
}

///|
pub let start_health : Int32 = 20

///|
pub let max_slots : Int32 = 6

///|
pub let bench_size : Int32 = 8

///|
pub let shop_size : Int32 = 5

///|
let base_income : Int32 = 5

///|
let win_bonus : Int32 = 1

///|
/// Losing pays a little more than winning, and more again from the second loss
/// in a row, so one bad battle does not decide the next.
let loss_bonus : Int32 = 2

///|
/// Gold held when a battle starts earns 1 for each of these, up to the cap.
pub let interest_step : Int32 = 5

///|
pub let interest_cap : Int32 = 3

///|
pub let reroll_cost : Int32 = 1

///|
/// Gold moved from the next income into this round.
pub let advance_gold : Int32 = 3

///|
pub fn Campaign::new(seed : Int32) -> Campaign {
  let enemy_rng = @random.Rng::new(seed + 7919)
  let shop_rng = @random.Rng::new(seed)
  // The first shop is one that can form a front and a back.
  let first = [Blade, Blade, Shield, Archer, Spear]
  shop_rng.shuffle(first)
  {
    shop_rng,
    enemies: Array::makei(last_round, i => enemy_team(i + 1, enemy_rng)),
    phase: Prepare,
    round: 1,
    gold: 4,
    health: start_health,
    slots: 3,
    rematches: 2,
    units: [],
    shop: first.map(kind => Some(kind)),
    advanced: false,
    losing: 0,
    battle: None,
    harm: 0,
    losses: Array::make(last_round, 0),
    next_id: 0,
  }
}

///|
pub fn Campaign::enemy(self : Campaign) -> Lineup {
  self.enemies[self.round - 1]
}

///|
pub fn Campaign::open(self : Campaign, feature : Feature) -> Bool {
  feature.open(self.round)
}

///|
pub fn Campaign::at(self : Campaign, place : Place) -> Recruit? {
  self.units.iter().find_first(unit => unit.place == place)
}

///|
pub fn Campaign::fielded(self : Campaign) -> Array[Recruit] {
  self.units.filter(unit => unit.place is Board(_, _))
}

///|
/// Why a unit cannot go there, or "" when it can.
pub fn Campaign::move_problem(
  self : Campaign,
  unit : Recruit,
  place : Place,
) -> String {
  match place {
    Board(column, _) if column >= half => "右側は敵の陣地です"
    Board(_, _) if unit.place is Bench(_) &&
      self.at(place) is None &&
      self.fielded().length() >= self.slots =>
      "並べられるのは\{self.slots}体までです。入れ替えるなら、盤の兵に重ねてください"
    _ => ""
  }
}

///|
/// Move a unit, trading places with whoever stands there.
pub fn Campaign::move_unit(
  self : Campaign,
  unit : Recruit,
  place : Place,
) -> Bool {
  if self.phase != Prepare || self.move_problem(unit, place) != "" {
    return false
  }
  if self.at(place) is Some(other) {
    other.place = unit.place
  }
  unit.place = place
  true
}

///|
/// Income after this battle if `gold` is what is held when it starts.
pub fn Campaign::income(
  self : Campaign,
  won : Bool,
  gold : Int32,
  advanced~ : Bool = self.advanced,
) -> Income {
  {
    base: base_income,
    outcome: if won {
      win_bonus
    } else {
      loss_bonus + (self.losing > 0).to_int()
    },
    interest: if self.open(Interest) && !advanced {
      (gold / interest_step).min(interest_cap)
    } else {
      0
    },
    repay: if advanced {
      advance_gold
    } else {
      0
    },
  }
}

///|
/// Why the next income cannot be drawn on, or "" when it can. The last round
/// has no next income to repay from.
pub fn Campaign::advance_problem(self : Campaign) -> String {
  if self.advanced {
    "前借りは1戦に1回です"
  } else if self.round == last_round {
    "最後の戦いの前は前借りできません"
  } else {
    ""
  }
}

///|
/// Take part of the next income now. The sum over the run stays the same, but
/// this round earns no interest.
pub fn Campaign::advance(self : Campaign) -> Bool {
  if !self.open(Advance) || self.advance_problem() != "" {
    return false
  }
  self.advanced = true
  self.gold += advance_gold
  true
}

///|
pub fn Campaign::posts(self : Campaign) -> Array[Post] {
  self.units.filter_map(unit => {
    match unit.place {
      Board(column, row) =>
        Some({ kind: unit.kind, stars: unit.stars, column, row, })
      Bench(_) => None
    }
  })
}

///|
/// The battle this board would start, not yet begun.
pub fn Campaign::muster(self : Campaign) -> Battle {
  Battle::new(self.posts(), self.enemy().posts, round=self.round)
}

///|
/// Whether a battle can start. With nobody to field and nothing to buy, the
/// round can still be given up, so a run never gets stuck.
pub fn Campaign::can_fight(self : Campaign) -> Bool {
  self.fielded().length() > 0 ||
  (
    self.units.length() == 0 &&
    !Array::makei(shop_size, i => self.buy_problem(i))
    .iter()
    .any(problem => problem == "")
  )
}

///|
pub fn Campaign::fight(self : Campaign) -> Unit {
  if self.phase == Prepare {
    self.battle = Some(self.muster())
    self.phase = Fight
  }
}

///|
/// Health lost to a battle that leaves this many enemies standing.
pub fn harm_from(standing : Int32) -> Int32 {
  2 + standing
}

///|
/// Step the battle; when it ends, take the losses and turn to the report.
pub fn Campaign::step(self : Campaign) -> Unit {
  guard self.phase == Fight && self.battle is Some(battle) else { return }
  battle.step()
  guard battle.outcome is Some(outcome) else { return }
  self.phase = Report
  if outcome == Won {
    self.harm = 0
    return
  }
  self.harm = harm_from(battle.living(Theirs).length()).min(self.health)
  self.health -= self.harm
  self.losses[self.round - 1] += self.harm
}

///|
/// Take back a lost battle: same enemy, same shop, same gold, new positions.
pub fn Campaign::rematch(self : Campaign) -> Bool {
  if self.phase != Report || self.harm == 0 || self.rematches == 0 {
    return false
  }
  self.rematches -= 1
  self.health += self.harm
  self.losses[self.round - 1] -= self.harm
  self.harm = 0
  self.battle = None
  self.phase = Prepare
  true
}

///|
/// Leave the report: collect the income and meet the next enemy. A lost last
/// battle is fought again while health remains.
pub fn Campaign::proceed(self : Campaign) -> Unit {
  guard self.phase == Report else { return }
  let won = self.harm == 0
  self.battle = None
  if self.health == 0 {
    self.phase = Fallen
    return
  }
  if won && self.round == last_round {
    self.phase = Cleared
    return
  }
  self.gold += self.income(won, self.gold).total()
  self.advanced = false
  self.losing = if won { 0 } else { self.losing + 1 }
  self.round = (self.round + 1).min(last_round)
  self.phase = Prepare
  self.restock()
}

///|
pub fn Campaign::snapshot(self : Campaign) -> String {
  let units : Json = Json::array(
    self.units.map(unit => {
      let place : Json = match unit.place {
        Bench(i) => { "bench": i }
        Board(column, row) => { "column": column, "row": row }
      }
      let value : Json = {
        "kind": unit.kind.name(),
        "stars": unit.stars,
        "place": place,
      }
      value
    }),
  )
  let shop : Json = Json::array(
    self.shop.map(kind => {
      match kind {
        Some(kind) => Json::string(kind.name())
        None => Json::null()
      }
    }),
  )
  let battle : Json = match self.battle {
    Some(battle) =>
      {
        "tick": battle.tick,
        "ours": battle.living(Ours).length(),
        "theirs": battle.living(Theirs).length(),
        "ordered": battle.order is Some(_),
      }
    None => Json::null()
  }
  let value : Json = {
    "phase": match self.phase {
      Prepare => "prepare"
      Fight => "fight"
      Report => "report"
      Cleared => "cleared"
      Fallen => "fallen"
    },
    "round": self.round,
    "gold": self.gold,
    "health": self.health,
    "slots": self.slots,
    "rematches": self.rematches,
    "advanced": self.advanced,
    "units": units,
    "shop": shop,
    "battle": battle,
  }
  value.stringify()
}
