///|
pub struct Troop {
  id : Int32
  side : Side
  kind : UnitKind
  mut cell : Int32
  mut hp : Int32
  /// Has acted this turn.
  mut done : Bool
}

///|
/// What happened, for the view to replay in order. It drains them; the rules
/// never read them. Units are named by id because a fallen one is gone.
#derive(Debug)
pub(all) enum Event {
  /// Cells walked, the starting one included.
  Moved(Int32, Array[Int32])
  /// Attacker, target, damage, whether it is the return strike.
  Struck(Int32, Int32, Int32, Bool)
  Fell(Int32)
  /// Unit, cell, work left.
  Claimed(Int32, Int32, Int32)
  Taken(Int32, Int32, Side)
  Built(Int32, UnitKind, Int32, Side)
  /// A turn starts: side, income.
  Began(Side, Int32)
  /// Unit and the strength it is back to.
  Repaired(Int32, Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum Reason {
  BaseTaken
  Wiped
  /// Time ran out; more houses, or failing that more strength, wins.
  Houses
  Strength
}

///|
/// Running totals of one side, for the result screen.
pub struct Tally {
  mut built : Int32
  mut lost : Int32
  mut taken : Int32
  mut dealt : Int32
}

///|
pub(all) enum Order {
  Wait
  Attack(Troop)
  Capture
}

///|
pub(all) struct Forecast {
  dealt : Int32
  /// What the return strike takes; 0 when there is none.
  taken : Int32
  kills : Bool
}

///|
pub struct World {
  stage : Stage
  width : Int32
  height : Int32
  terrain : Array[Terrain]
  owners : Array[Side?]
  /// Capture work left per building.
  claims : Array[Int32]
  units : Array[Troop]
  funds : Array[Int32]
  first : Side
  mut turn : Side
  /// From 1; both sides play once per round.
  mut round : Int32
  mut winner : (Side, Reason)?
  tallies : Array[Tally]
  events : Array[Event]
  /// Unit standing on each cell, or -1. Kept beside `units` because movement
  /// asks for it on every step.
  priv ground : Array[Int32]
  priv walks : Walks
  priv rng : @random.Rng
  priv mut next_id : Int32
}

///|
/// `bonus` gives the side moving second its extra infantry. `aid` is how many
/// more the player gets, offered after a loss.
pub fn World::new(
  stage : Stage,
  first~ : Side = Blue,
  bonus~ : Bool = true,
  aid~ : Int32 = 0,
  seed~ : Int32 = 1,
) -> World {
  let width = stage.rows[0].length()
  let height = stage.rows.length()
  let terrain : Array[Terrain] = []
  let owners : Array[Side?] = []
  for row in stage.rows {
    for symbol in row {
      let (ground, owner) = parse(symbol)
      terrain.push(ground)
      owners.push(owner)
    }
  }
  let world = {
    stage,
    width,
    height,
    terrain,
    owners,
    claims: Array::make(width * height, full_claim),
    units: [],
    funds: [stage.funds, stage.funds],
    first,
    turn: first,
    round: 1,
    winner: None,
    tallies: Array::makei(2, _ => { built: 0, lost: 0, taken: 0, dealt: 0, }),
    events: [],
    ground: Array::make(width * height, -1),
    walks: Walks::new(terrain, width, height),
    rng: @random.Rng::new(seed),
    next_id: 0,
  }
  for unit in stage.blue {
    world.place(Blue, unit.0, world.cell_at(unit.1, unit.2)) |> ignore
  }
  for unit in stage.red {
    world.place(Red, unit.0, world.cell_at(unit.1, unit.2)) |> ignore
  }
  if bonus && stage.extra is Some((blue, red)) {
    let (x, y) = if first == Blue { red } else { blue }
    world.place(first.other(), Infantry, world.cell_at(x, y)) |> ignore
  }
  for _ in 0..<aid {
    world.reinforce()
  }
  world.begin_turn()
  world
}

///|
/// One more infantry for the player on the free open ground nearest the base.
fn World::reinforce(self : World) -> Unit {
  let home = self.base(Blue)
  let mut best = -1
  for cell, ground in self.terrain {
    if ground == Plain &&
      self.ground[cell] < 0 &&
      (best < 0 || self.distance(cell, home) < self.distance(best, home)) {
      best = cell
    }
  }
  if best >= 0 {
    self.place(Blue, Infantry, best) |> ignore
  }
}

///|
/// Where this side's base is.
pub fn World::base(self : World, side : Side) -> Int32 {
  for cell, ground in self.terrain {
    if ground == Base && self.owners[cell] == Some(side) {
      return cell
    }
  }
  0
}

///|
pub fn World::cell_at(self : World, x : Int32, y : Int32) -> Int32 {
  y * self.width + x
}

///|
/// Column and row.
pub fn World::spot(self : World, cell : Int32) -> (Int32, Int32) {
  (cell % self.width, cell / self.width)
}

///|
pub fn World::distance(self : World, a : Int32, b : Int32) -> Int32 {
  let ((ax, ay), (bx, by)) = (self.spot(a), self.spot(b))
  (ax - bx).abs() + (ay - by).abs()
}

///|
fn World::place(
  self : World,
  side : Side,
  kind : UnitKind,
  cell : Int32,
) -> Troop {
  let unit = { id: self.next_id, side, kind, cell, hp: full_hp, done: false, }
  self.next_id += 1
  self.units.push(unit)
  self.ground[cell] = unit.id
  unit
}

///|
pub fn World::unit(self : World, id : Int32) -> Troop? {
  self.units.iter().find_first(unit => unit.id == id)
}

///|
pub fn World::unit_at(self : World, cell : Int32) -> Troop? {
  if self.ground[cell] < 0 {
    None
  } else {
    self.unit(self.ground[cell])
  }
}

///|
pub fn World::army(self : World, side : Side) -> Array[Troop] {
  self.units.filter(unit => unit.side == side)
}

///|
/// Houses pay, and they decide a battle that runs out of time.
pub fn World::houses(self : World, side : Side) -> Int32 {
  let mut count = 0
  for cell, ground in self.terrain {
    if ground == House && self.owners[cell] == Some(side) {
      count += 1
    }
  }
  count
}

///|
/// Price of the army at its current strength.
pub fn World::strength(self : World, side : Side) -> Int32 {
  let mut sum = 0
  for unit in self.units {
    if unit.side == side {
      sum += unit.kind.stats().cost * unit.hp / full_hp
    }
  }
  sum
}

///|
/// Turns the side to move still has, this one included.
pub fn World::turns_left(self : World) -> Int32 {
  self.stage.limit - self.round + 1
}

///|
/// Why the battle would go to this side if it were called off now.
fn World::judge(self : World) -> (Side, Reason) {
  let (blue, red) = (self.houses(Blue), self.houses(Red))
  if blue != red {
    return (if blue > red { Blue } else { Red }, Houses)
  }
  // A dead heat is not a win for the player.
  (if self.strength(Blue) > self.strength(Red) { Blue } else { Red }, Strength)
}

///|
pub fn World::cover(self : World, cell : Int32) -> Int32 {
  self.terrain[cell].cover()
}

///|
/// What an attack would do, exactly. `from` is where the attacker will stand.
pub fn World::forecast(
  self : World,
  attacker : Troop,
  from : Int32,
  target : Troop,
) -> Forecast {
  let dealt = strike(
    attacker.kind,
    attacker.hp,
    target.kind,
    self.cover(target.cell),
  ).min(target.hp)
  let left = target.hp - dealt
  let reach = target.kind.stats()
  let gap = self.distance(from, target.cell)
  // Cannons are set up for distance; nobody answers them and they answer nobody.
  let answers = left > 0 && gap == 1 && reach.near == 1
  let taken = if answers {
    strike(target.kind, left, attacker.kind, self.cover(from)).min(attacker.hp)
  } else {
    0
  }
  { dealt, taken, kills: left == 0, }
}

///|
/// Enemies this unit could strike from `from`. A cannon that moved cannot fire.
pub fn World::targets(self : World, unit : Troop, from : Int32) -> Array[Troop] {
  let stats = unit.kind.stats()
  if stats.near > 1 && from != unit.cell {
    return []
  }
  self.units.filter(other => {
    let gap = self.distance(from, other.cell)
    other.side != unit.side && gap >= stats.near && gap <= stats.far
  })
}

///|
pub fn World::can_capture(self : World, unit : Troop, cell : Int32) -> Bool {
  unit.kind.stats().foot &&
  self.terrain[cell].building() &&
  self.owners[cell] != Some(unit.side)
}

///|
/// Move a unit and carry out its order. The view and the computer both come
/// through here; false means the order was not allowed and nothing changed.
pub fn World::act(
  self : World,
  unit : Troop,
  to : Int32,
  order : Order,
) -> Bool {
  guard self.winner is None && unit.side == self.turn && !unit.done else {
    return false
  }
  let reach = self.reach(unit)
  guard reach.can_stop(to) else { return false }
  let allowed = match order {
    Wait => true
    Attack(target) =>
      self.targets(unit, to).iter().any(other => other.id == target.id)
    Capture => self.can_capture(unit, to)
  }
  guard allowed else { return false }
  if to != unit.cell {
    self.events.push(Moved(unit.id, reach.path(to)))
    // Leaving a building gives up the work done on it.
    self.claims[unit.cell] = full_claim
    self.ground[unit.cell] = -1
    self.ground[to] = unit.id
    unit.cell = to
  }
  unit.done = true
  match order {
    Wait => ()
    Attack(target) => self.fight(unit, target)
    Capture => self.capture(unit)
  }
  true
}

///|
fn World::fight(self : World, unit : Troop, target : Troop) -> Unit {
  let forecast = self.forecast(unit, unit.cell, target)
  self.hit(unit, target, forecast.dealt, false)
  if forecast.taken > 0 {
    self.hit(target, unit, forecast.taken, true)
  }
  for side in [Side::Blue, Red] {
    if self.winner is None && self.army(side).length() == 0 {
      self.winner = Some((side.other(), Wiped))
    }
  }
}

///|
fn World::hit(
  self : World,
  unit : Troop,
  target : Troop,
  damage : Int32,
  answer : Bool,
) -> Unit {
  target.hp -= damage
  self.tallies[unit.side.index()].dealt += damage
  self.events.push(Struck(unit.id, target.id, damage, answer))
  if target.hp <= 0 {
    self.events.push(Fell(target.id))
    self.tallies[target.side.index()].lost += 1
    self.claims[target.cell] = full_claim
    self.ground[target.cell] = -1
    self.units.retain(other => other.id != target.id)
  }
}

///|
fn World::capture(self : World, unit : Troop) -> Unit {
  let cell = unit.cell
  let left = (self.claims[cell] - unit.hp).max(0)
  self.claims[cell] = left
  self.events.push(Claimed(unit.id, cell, left))
  if left == 0 {
    self.claims[cell] = full_claim
    self.owners[cell] = Some(unit.side)
    self.tallies[unit.side.index()].taken += 1
    self.events.push(Taken(unit.id, cell, unit.side))
    if self.terrain[cell] == Base {
      self.winner = Some((unit.side, BaseTaken))
    }
  }
}

///|
/// Why this cannot be built here, or "" when it can.
pub fn World::build_problem(
  self : World,
  kind : UnitKind,
  cell : Int32,
) -> String {
  if self.terrain[cell] != Factory || self.owners[cell] != Some(self.turn) {
    "部隊は、自分の工場で作ります。"
  } else if self.ground[cell] >= 0 {
    "工場の上に部隊がいます。先に動かしてください。"
  } else if !self.stage.market.contains(kind) {
    "この地図では作れません。"
  } else if self.funds[self.turn.index()] < kind.stats().cost {
    "資金が足りません。家を占領すると、毎ターンの収入が増えます。"
  } else {
    ""
  }
}

///|
/// A new unit comes out ready for the next turn, not this one.
pub fn World::build(self : World, kind : UnitKind, cell : Int32) -> Bool {
  if self.winner is Some(_) || self.build_problem(kind, cell) != "" {
    return false
  }
  self.funds[self.turn.index()] -= kind.stats().cost
  let unit = self.place(self.turn, kind, cell)
  unit.done = true
  self.tallies[self.turn.index()].built += 1
  self.events.push(Built(unit.id, kind, cell, self.turn))
  true
}

///|
pub fn World::gold(self : World, side : Side) -> Int32 {
  self.funds[side.index()]
}

///|
pub fn World::tally(self : World, side : Side) -> Tally {
  self.tallies[side.index()]
}

///|
pub fn World::end_turn(self : World) -> Unit {
  guard self.winner is None else { return }
  self.turn = self.turn.other()
  if self.turn == self.first {
    if self.round == self.stage.limit {
      self.winner = Some(self.judge())
      return
    }
    self.round += 1
  }
  self.begin_turn()
}

///|
fn World::begin_turn(self : World) -> Unit {
  let gain = if self.stage.market.length() == 0 {
    0
  } else {
    self.houses(self.turn) * income
  }
  self.funds[self.turn.index()] += gain
  self.events.push(Began(self.turn, gain))
  for unit in self.units {
    if unit.side == self.turn {
      unit.done = false
      if self.owners[unit.cell] == Some(unit.side) && unit.hp < full_hp {
        unit.hp = (unit.hp + repair).min(full_hp)
        self.events.push(Repaired(unit.id, unit.hp))
      }
    }
  }
}

///|
pub fn World::snapshot(self : World) -> Json {
  let units : Array[Json] = self.units.map(unit => {
    let (x, y) = self.spot(unit.cell)
    let value : Json = {
      "side": unit.side.name(),
      "kind": match unit.kind {
        Infantry => "infantry"
        Rocketeer => "rocketeer"
        Tank => "tank"
        Cannon => "cannon"
      },
      "x": x,
      "y": y,
      "hp": unit.hp,
      "done": unit.done,
    }
    value
  })
  {
    "turn": self.turn.name(),
    "round": self.round,
    "limit": self.stage.limit,
    "funds": self.gold(Blue),
    "houses": [self.houses(Blue), self.houses(Red)],
    "winner": match self.winner {
      Some((side, _)) => side.name()
      None => ""
    },
    "units": Json::array(units),
  }
}

///|
fn Side::name(self : Side) -> String {
  match self {
    Blue => "blue"
    Red => "red"
  }
}
