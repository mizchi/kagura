///|
/// What happened during the last steps, for sound and effects. The view drains
/// it; the rules never read it.
#derive(Debug)
pub(all) enum Event {
  Struck(Int32, Int32, Kind)
  Mended(Int32, Int32)
  Fell(Int32)
  Landed(Kind, Int32, Int32)
  Leapt(Int32)
  Ordered(Order, Int32, Int32)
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
pub let time_limit : Int32 = 60 * 60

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
  let gain = (bond : Bond) => {
    let mut amount = 0
    for i, other in bonds {
      if other == bond {
        amount = bond.amount(levels[i])
      }
    }
    amount
  }
  let fighters : Array[Fighter] = []
  let drill = drill(round)
  let enlist = (side : Side, post : Post) => {
    let (hp, attack, armor) = match side {
      Ours => (gain(Mountain), gain(Shot), gain(Steel))
      Theirs => (drill, drill, 0)
    }
    let max_hp = post.kind.hp(post.stars) * (100 + hp) / 100
    fighters.push({
      id: fighters.length(),
      side,
      kind: post.kind,
      stars: post.stars,
      max_hp,
      hp: max_hp,
      attack: post.kind.attack(post.stars) * (100 + attack) / 100,
      armor: post.kind.stats().armor + armor,
      column: post.column,
      row: post.row,
      from_column: post.column,
      from_row: post.row,
      walking: 0,
      walk_ticks: 1,
      leaping: false,
      wait: 20,
      target: -1,
      charging: 0,
      aim_column: 0,
      aim_row: 0,
      stunned: 0,
      guarded: 0,
      swung_at: -100,
      hurt_at: -100,
      dealt: 0,
      taken: 0,
      healed: 0,
      fell_at: -1,
      slain_by: None,
    })
  }
  for post in ours {
    enlist(Ours, post)
  }
  for post in theirs {
    enlist(Theirs, post)
  }
  {
    fighters,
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
    ours: fighters.filter(fighter => fighter.side == Ours),
    theirs: fighters.filter(fighter => fighter.side == Theirs),
  }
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
          fighter.aim_column = target.column
          fighter.aim_row = target.row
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
  let at = if aimed {
    (fighter.aim_column, fighter.aim_row)
  } else {
    let target = self.fighters[target]
    (target.column, target.row)
  }
  let far = steps_between(fighter.column, fighter.row, at.0, at.1)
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
    column: at.0,
    row: at.1,
    born: self.tick,
    lands: self.tick + delay,
  })
}

///|
fn Battle::land(self : Battle, flight : Flight) -> Unit {
  let source = self.fighters[flight.source]
  let foes = self.living(flight.side.other())
  let mut caught = 0
  let strike = (fighter : Fighter, pierce : Bool) => {
    if fighter.alive() {
      caught += 1
      source.dealt += self.wound(fighter, source.attack, pierce, source.kind)
    }
  }
  match flight.kind {
    Healer if self.fighters[flight.target].side == flight.side => {
      let ally = self.fighters[flight.target]
      if ally.alive() {
        let gain = source.attack.min(ally.max_hp - ally.hp)
        ally.hp += gain
        source.healed += gain
        self.events.push(Mended(ally.id, gain))
      }
      return
    }
    Flame =>
      for foe in foes {
        if (foe.column - flight.column).abs() + (foe.row - flight.row).abs() <=
          1 {
          strike(foe, false)
        }
      }
    Cannon =>
      for foe in foes {
        if foe.row == flight.row {
          strike(foe, false)
        }
      }
    Hammer | Warlord => {
      let reach = source.kind.stats().range
      for foe in foes {
        if steps_between(foe.column, foe.row, source.column, source.row) <=
          reach {
          strike(foe, false)
        }
      }
    }
    Spear => {
      let target = self.fighters[flight.target]
      // The same cell further along the thrust.
      let behind_column = target.column + toward(source.column, target.column)
      let behind_row = target.row + toward(source.row, target.row)
      for foe in foes {
        if foe.id == target.id ||
          (foe.column == behind_column && foe.row == behind_row) {
          strike(foe, false)
        }
      }
    }
    kind => {
      let target = self.fighters[flight.target]
      strike(target, kind == Crossbow)
      if kind == Frost {
        self.stun(target, frost_stun)
      }
    }
  }
  self.events.push(Landed(flight.kind, flight.column, flight.row))
  if flight.side == Theirs {
    let widest = self.widest.get(flight.kind).unwrap_or(0)
    self.widest[flight.kind] = widest.max(caught)
  }
}

///|
fn Battle::stun(_self : Battle, fighter : Fighter, ticks : Int32) -> Unit {
  fighter.stunned = fighter.stunned.max(ticks)
  if fighter.charging > 0 {
    fighter.charging = 0
    fighter.wait = fighter.kind.stats().period / 2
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
  column : Int32,
  row : Int32,
) -> Array[Fighter] {
  let side : Side = match order {
    Bolt => Theirs
    Ward => Ours
  }
  self
  .living(side)
  .filter(fighter => {
    steps_between(fighter.column, fighter.row, column, row) <= 1
  })
}

///|
/// Give the one order of this battle. Refused when it would reach nobody.
pub fn Battle::command(
  self : Battle,
  order : Order,
  column : Int32,
  row : Int32,
) -> Bool {
  let reached = self.order_targets(order, column, row)
  if self.order is Some(_) || self.outcome is Some(_) || reached.length() == 0 {
    return false
  }
  self.order = Some(order)
  self.order_hits = reached.length()
  for fighter in reached {
    match order {
      Bolt => {
        self.stun(fighter, bolt_stun)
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
  self.events.push(Ordered(order, column, row))
  self.bury()
  true
}
