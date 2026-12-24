///|
/// What happened during the last steps, for sound and effects. The view drains
/// it; the rules never read it.
#derive(Debug)
pub(all) enum Event {
  Struck(Int32, Int32, Kind)
  Mended(Int32, Int32)
  Fell(Int32)
  Landed(Kind, Int32)
  Leapt(Int32)
  Ordered(Order, Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum Outcome {
  Won
  Lost
}

///|
pub struct Battle {
  fighters : Array[Fighter]
  flights : Array[Flight]
  events : Array[Event]
  mut tick : Int32
  mut outcome : Outcome?
  mut timed_out : Bool
  /// The order given, if any, and how many it reached.
  mut order : Order?
  mut order_hits : Int32
  bolt_damage : Int32
  ward_percent : Int32
  /// Percent healed per second and percent of extra attack speed of our side.
  priv regrowth : Int32
  priv haste : Int32
  /// Most units one blow of a kind caught on our side.
  widest : Map[Kind, Int32]
  /// Who still stands on each side, kept so a step does not search for them.
  priv mut ours : Array[Fighter]
  priv mut theirs : Array[Fighter]
}

///|
/// A battle nobody has won by now is lost: the enemy holds the field.
let time_limit : Int32 = 60 * 60

///|
/// Nobody walks before the jumpers leave, so they go for whoever the board
/// showed as farthest.
let leap_at : Int32 = 14

///|
let leap_ticks : Int32 = 26

///|
let bolt_stun : Int32 = 90

///|
let ward_ticks : Int32 = 210

///|
let frost_stun : Int32 = 100

///|
/// Percent of the usual wait beside a banner.
let banner_pace : Int32 = 70

///|
pub fn Battle::new(
  ours : Array[Post],
  theirs : Array[Post],
  round~ : Int32,
) -> Battle {
  let levels = if Feature::Bonds.open(round) {
    bond_levels(ours.map(post => post.kind))
  } else {
    bonds.map(_ => 0)
  }
  let gain = (bond : Bond) => bond.amount(levels[bonds.search(bond).unwrap()])
  let drill = drill(round)
  let ours = ours.mapi((i, post) => {
    Fighter::new(
      i,
      Ours,
      post,
      hp=gain(Mountain),
      attack=gain(Shot),
      armor=gain(Steel),
    )
  })
  let theirs = theirs.mapi((i, post) => {
    let id = ours.length() + i
    Fighter::new(id, Theirs, post, hp=drill, attack=drill, armor=0)
  })
  {
    fighters: [..ours, ..theirs],
    flights: [],
    events: [],
    tick: 0,
    outcome: None,
    timed_out: false,
    order: None,
    order_hits: 0,
    bolt_damage: (70 + round * 14) * (100 + gain(Spell)) / 100,
    ward_percent: 30 * (100 + gain(Spell)) / 100,
    regrowth: gain(Forest),
    haste: gain(Harbor),
    widest: Map([]),
    ours,
    theirs,
  }
}

///|
/// Everyone who started on one side, the fallen included.
pub fn Battle::team(self : Battle, side : Side) -> Array[Fighter] {
  self.fighters.filter(fighter => fighter.side == side)
}

///|
pub fn Battle::living(self : Battle, side : Side) -> Array[Fighter] {
  match side {
    Ours => self.ours
    Theirs => self.theirs
  }
}

///|
/// Record who fell, after blows have landed.
fn Battle::bury(self : Battle) -> Unit {
  let mut fell = false
  for fighter in self.fighters {
    if fighter.hp <= 0 && fighter.fell_at < 0 {
      fighter.fell_at = self.tick
      self.events.push(Fell(fighter.id))
      fell = true
    }
  }
  if fell {
    self.ours = self.ours.filter(Fighter::alive)
    self.theirs = self.theirs.filter(Fighter::alive)
  }
}

///|
/// Hit points left on one side.
pub fn Battle::strength(self : Battle, side : Side) -> Int32 {
  self.living(side).fold(init=0, (sum, fighter) => sum + fighter.hp)
}

///|
/// Hit points one side started with.
pub fn Battle::full_strength(self : Battle, side : Side) -> Int32 {
  self.team(side).fold(init=0, (sum, fighter) => sum + fighter.max_hp)
}

///|
pub fn Battle::step(self : Battle) -> Unit {
  if self.outcome is Some(_) {
    return
  }
  self.tick += 1
  if self.tick % 60 == 0 && self.regrowth > 0 {
    for fighter in self.living(Ours) {
      let gain = (fighter.max_hp * self.regrowth / 100).max(1)
      fighter.hp = (fighter.hp + gain).min(fighter.max_hp)
    }
  }
  for fighter in self.fighters {
    if fighter.alive() {
      self.act(fighter)
    }
  }
  // Everything landing on one tick lands together, so neither side is favored
  // by being listed first.
  let landing = self.flights.filter(flight => flight.lands <= self.tick)
  self.flights.retain(flight => flight.lands > self.tick)
  for flight in landing {
    self.land(flight)
  }
  self.bury()
  if self.living(Theirs).length() == 0 {
    // A last exchange that kills both teams does not hold the field.
    self.outcome = Some(if self.living(Ours).length() > 0 { Won } else { Lost })
  } else if self.living(Ours).length() == 0 {
    self.outcome = Some(Lost)
  } else if self.tick >= time_limit {
    self.timed_out = true
    self.outcome = Some(Lost)
  }
}

///|
fn Battle::act(self : Battle, fighter : Fighter) -> Unit {
  if fighter.guarded > 0 {
    fighter.guarded -= 1
  }
  if fighter.stunned > 0 {
    fighter.stunned -= 1
    return
  }
  if fighter.walking > 0 {
    fighter.walking -= 1
    if fighter.walking == 0 {
      fighter.leaping = false
    }
    return
  }
  if fighter.kind == Shadow && self.tick == leap_at {
    self.leap(fighter)
    return
  }
  if fighter.charging > 0 {
    fighter.charging -= 1
    if fighter.charging == 0 {
      self.loose(fighter, fighter.id)
    }
    return
  }
  if fighter.wait > 0 {
    fighter.wait -= 1
    if fighter.wait > 0 && self.stands(fighter) {
      return
    }
  }
  match self.choose(fighter) {
    Some(target) =>
      if fighter.wait == 0 {
        fighter.target = target.id
        let charge = fighter.kind.stats().charge
        if charge > 0 {
          fighter.charging = charge
          fighter.aim = target.cell
        } else {
          self.loose(fighter, target.id)
        }
      }
    None => if self.tick > leap_at { self.advance(fighter) }
  }
}

///|
/// Send the blow off and start waiting for the next one.
fn Battle::loose(self : Battle, fighter : Fighter, target : Int32) -> Unit {
  let stats = fighter.kind.stats()
  let pace = if self.beside_banner(fighter) { banner_pace } else { 100 }
  let haste = if fighter.side == Ours { self.haste } else { 0 }
  fighter.wait = (stats.period * pace / (100 + haste)).max(1)
  fighter.swung_at = self.tick
  let aimed = stats.charge > 0
  let cell = if aimed { fighter.aim } else { self.fighters[target].cell }
  let far = grid.chebyshev(fighter.cell, cell)
  let delay = match fighter.kind {
    Archer | Banner | Healer => 5 + far * 3
    Crossbow => 3 + far
    Flame => 10 + far * 2
    Cannon | Frost | Warlord => 2
    _ => 6
  }
  self.flights.push({
    kind: fighter.kind,
    source: fighter.id,
    side: fighter.side,
    target: if aimed && fighter.kind == Frost {
      fighter.target
    } else {
      target
    },
    from: fighter.position(),
    cell,
    born: self.tick,
    lands: self.tick + delay,
  })
}

///|
fn Battle::land(self : Battle, flight : Flight) -> Unit {
  let source = self.fighters[flight.source]
  let target = self.fighters[flight.target]
  if flight.kind == Healer && target.side == flight.side {
    self.mend(source, target)
    return
  }
  let mut caught = 0
  for fighter in self.under(flight, source, target) {
    if fighter.alive() {
      caught += 1
      let pierce = source.kind == Crossbow
      source.dealt += self.wound(fighter, source.attack, pierce, source.kind)
    }
  }
  if flight.kind == Frost {
    target.stun(frost_stun)
  }
  self.events.push(Landed(flight.kind, flight.cell))
  if flight.side == Theirs {
    let widest = self.widest.get(flight.kind).unwrap_or(0)
    self.widest[flight.kind] = widest.max(caught)
  }
}

///|
/// Whom a blow lands on.
fn Battle::under(
  self : Battle,
  flight : Flight,
  source : Fighter,
  target : Fighter,
) -> Array[Fighter] {
  let foes = self.living(flight.side.other())
  match flight.kind {
    Flame | Cannon =>
      foes.filter(foe => flight.kind.covers(flight.cell, foe.cell))
    Hammer | Warlord => foes.filter(foe => source.reaches(foe.cell))
    Spear => {
      // The next cell along the thrust, which may lie off the board.
      let ((x, y), (to_x, to_y)) = (
        grid.place(source.cell),
        grid.place(target.cell),
      )
      let behind = (to_x + toward(x, to_x), to_y + toward(y, to_y))
      foes.filter(foe => foe.id == target.id || grid.place(foe.cell) == behind)
    }
    _ => [target]
  }
}

///|
fn Battle::mend(self : Battle, healer : Fighter, ally : Fighter) -> Unit {
  if ally.alive() {
    let gain = healer.attack.min(ally.max_hp - ally.hp)
    ally.hp += gain
    healer.healed += gain
    self.events.push(Mended(ally.id, gain))
  }
}

///|
/// Take hit points and return how many. Blows on the fallen count for nothing.
fn Battle::wound(
  self : Battle,
  fighter : Fighter,
  damage : Int32,
  pierce : Bool,
  kind : Kind,
) -> Int32 {
  let damage = if pierce { damage } else { damage - fighter.armor }
  let damage = if fighter.guarded > 0 { damage / 2 } else { damage }
  let dealt = damage.max(1).min(fighter.hp)
  if dealt <= 0 {
    return 0
  }
  fighter.hp -= dealt
  fighter.taken += dealt
  fighter.hurt_at = self.tick
  if fighter.hp == 0 {
    fighter.slain_by = Some(kind)
  }
  self.events.push(Struck(fighter.id, dealt, kind))
  dealt
}

///|
/// Fighters an order aimed here would reach.
pub fn Battle::order_targets(
  self : Battle,
  order : Order,
  cell : Int32,
) -> Array[Fighter] {
  let side : Side = match order {
    Bolt => Theirs
    Ward => Ours
  }
  self.living(side).filter(fighter => grid.chebyshev(fighter.cell, cell) <= 1)
}

///|
/// Give the one order of this battle. Refused when it would reach nobody.
pub fn Battle::command(self : Battle, order : Order, cell : Int32) -> Bool {
  let reached = self.order_targets(order, cell)
  if self.order is Some(_) || self.outcome is Some(_) || reached.length() == 0 {
    return false
  }
  self.order = Some(order)
  self.order_hits = reached.length()
  for fighter in reached {
    match order {
      Bolt => {
        fighter.stun(bolt_stun)
        self.wound(fighter, self.bolt_damage, true, Flame) |> ignore
      }
      Ward => {
        let gain = (fighter.max_hp * self.ward_percent / 100).min(
          fighter.max_hp - fighter.hp,
        )
        fighter.hp += gain
        fighter.guarded = ward_ticks
        self.events.push(Mended(fighter.id, gain))
      }
    }
  }
  self.events.push(Ordered(order, cell))
  self.bury()
  true
}
