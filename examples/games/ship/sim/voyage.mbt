///|
#derive(Eq, Debug)
pub(all) enum Stage {
  /// Choosing the next place.
  Chart
  Fight
  /// Choosing one deal.
  Choose
  /// Reading what the deal brought.
  News
  Trade
  Arrived
  Sunk
}

///|
pub struct Voyage {
  ship : Ship
  mut coins : Int32
  map : Array[Array[Place]]
  /// Section we are in, or -1 before the first.
  mut column : Int32
  mut row : Int32
  mut stage : Stage
  mut battle : Battle?
  mut page : Page?
  /// Coins from the last battle won.
  mut earned : Int32
  /// What the last deal brought, for the news.
  mut news : Array[Gain]
  wares : Array[Ware]
  /// Hull lost to each cause over the voyage, in the order of `causes`.
  taken : Array[Int32]
  mut won : Int32
  mut fled : Int32
  priv rng : @random.Rng
}

///|
pub fn Voyage::new(seed : Int32) -> Voyage {
  let rng = @random.Rng::new(seed)
  {
    ship: Ship::new(),
    coins: 0,
    map: chart(rng),
    column: -1,
    row: 0,
    stage: Chart,
    battle: None,
    page: None,
    earned: 0,
    news: [],
    wares: [],
    taken: causes.map(_ => 0),
    won: 0,
    fled: 0,
    rng,
  }
}

///|
/// A voyage with only the harbor left, in the ship it began with. For starting
/// late.
pub fn Voyage::before_harbor(seed : Int32) -> Voyage {
  let voyage = { ..Voyage::new(seed), column: shield_column, }
  voyage.refit()
  voyage.column = columns - 2
  voyage
}

///|
/// Rows of the next column that can be chosen. Never empty before the harbor:
/// sailing on costs nothing.
pub fn Voyage::ways(self : Voyage) -> Array[Int32] {
  if self.column < 0 {
    [0]
  } else if self.column + 1 < columns {
    self.map[self.column][self.row].next
  } else {
    []
  }
}

///|
pub fn Voyage::place(self : Voyage) -> Place {
  self.map[self.column.max(0)][self.row]
}

///|
/// Sail to a place of the next column.
pub fn Voyage::sail(self : Voyage, row : Int32) -> Bool {
  if self.stage != Chart || !self.ways().contains(row) {
    return false
  }
  self.column += 1
  self.row = row
  self.refit()
  match self.place().kind {
    Sea(kind) => self.start_battle(kind, bounty=false)
    Bounty(kind) => self.start_battle(kind, bounty=true)
    Market => {
      self.stock()
      self.stage = Trade
    }
    place => {
      self.page = Some(self.visit(place))
      self.stage = Choose
    }
  }
  true
}

///|
/// Equipment that comes with the lesson of a section.
fn Voyage::refit(self : Voyage) -> Unit {
  if self.column == shield_column {
    self.ship.room(Shield).level = 3
    self.ship.reactor += 1
    self.ship.share_power()
  }
}

///|
fn Voyage::stock(self : Voyage) -> Unit {
  let guns = gun_kinds.copy()
  self.rng.shuffle(guns)
  self.wares.clear()
  self.wares.append([Planks, Boiler])
  let count = if self.shares_power() {
    self.wares.append([Extend(Shield), Extend(Engine), Extend(Workshop)])
    2
  } else {
    3
  }
  for i in 0..<count {
    self.wares.push(Cannon(guns[i]))
  }
}

///|
fn Voyage::start_battle(self : Voyage, kind : FoeKind, bounty~ : Bool) -> Unit {
  // Battles take their own numbers: how long one lasts must not change the
  // places that follow.
  let rng = @random.Rng::new(self.rng.below(1 << 20))
  self.battle = Some(Battle::new(self.ship, kind, bounty~, rng~))
  self.stage = Fight
}

///|
/// Coins for sinking this ship.
pub fn prize(kind : FoeKind, bounty : Bool) -> Int32 {
  let coins = kind.stats().coins
  if bounty {
    coins * 2
  } else {
    coins
  }
}

///|
/// Leave a finished battle. Does nothing while it goes on.
pub fn Voyage::settle(self : Voyage) -> Unit {
  guard self.battle is Some(battle) && battle.outcome != Fighting else {
    return
  }
  for i, amount in battle.taken {
    self.taken[i] += amount
  }
  match battle.outcome {
    Sunk => self.stage = Stage::Sunk
    Escaped => {
      self.fled += 1
      self.stage = Chart
    }
    _ => {
      self.won += 1
      if battle.foe.kind == Flagship {
        self.stage = Arrived
      } else {
        self.earned = prize(battle.foe.kind, battle.foe.bounty)
        self.coins += self.earned
        self.page = Some(self.spoils(battle))
        self.stage = Choose
      }
    }
  }
  if self.stage != Stage::Sunk {
    self.battle = None
  }
  self.ship.make_ready()
}

///|
/// Why this deal cannot be taken, or "" when it can.
pub fn Voyage::deal_problem(self : Voyage, deal : Deal) -> String {
  if self.coins < deal.price {
    "金貨が \{deal.price - self.coins} 枚足りません。"
  } else {
    ""
  }
}

///|
pub fn Voyage::choose(self : Voyage, index : Int32) -> Bool {
  guard self.stage == Choose && self.page is Some(page) else { return false }
  guard page.deals.get(index) is Some(deal) && self.deal_problem(deal) == "" else {
    return false
  }
  self.coins -= deal.price
  let mut roll = self.rng.below(100)
  let mut gains : Array[Gain] = []
  for chance in deal.chances {
    if roll >= 0 && roll < chance.percent {
      gains = chance.gains
    }
    roll -= chance.percent
  }
  self.stage = News
  self.news = gains
  for gain in gains {
    self.gain(gain)
  }
  true
}

///|
/// Go back to the chart from the news or the market.
pub fn Voyage::depart(self : Voyage) -> Bool {
  if self.stage is (News | Trade) {
    self.stage = Chart
    self.page = None
    true
  } else {
    false
  }
}

///|
pub fn Voyage::snapshot(self : Voyage) -> String {
  let guns : Json = ToJson::to_json(
    self.ship.guns.map(gun => @debug.to_string(gun.kind)),
  )
  let value : Json = {
    "stage": @debug.to_string(self.stage),
    "column": self.column,
    "row": self.row,
    "coins": self.coins,
    "hull": self.ship.hull,
    "reactor": self.ship.reactor,
    "guns": guns,
    "won": self.won,
    "fled": self.fled,
    "battle": match self.battle {
      Some(battle) => battle.to_json()
      None => Json::null()
    },
  }
  value.stringify()
}

///|
fn Battle::to_json(self : Battle) -> Json {
  let layers : Json = ToJson::to_json([
    self.ship.barrier.layers,
    self.foe.barrier.layers,
  ])
  {
    "foe": @debug.to_string(self.foe.kind),
    "bounty": self.foe.bounty,
    "foe_hull": self.foe.hull,
    "outcome": @debug.to_string(self.outcome),
    "clock": self.clock,
    "layers": layers,
    "fires": self.ship.rooms.iter().filter(room => room.fire > 0.0).count(),
    "leaks": self.ship.rooms.iter().filter(room => room.hole > 0.0).count(),
    "raiders": self.raiders.length(),
  }
}
