///|
#derive(Eq, Debug)
pub(all) enum Outcome {
  Won
  Lost
}

///|
/// What happened during the last steps, for the view, the log and the sounds.
/// The rules never read it.
#derive(Debug)
pub(all) enum Event {
  /// An attack roll: who, against whom, the roll, and the damage done.
  Rolled(Int32, Int32, Roll, Int32)
  /// Any other harm: who, to whom, how much, of what, and whether a save
  /// halved it.
  Harmed(Int32, Int32, Int32, School, Bool)
  Mended(Int32, Int32)
  Shielded(Int32, Int32)
  Cast(Int32)
  /// A spell reaching from someone to a cell.
  Beam(Int32, Int32, School)
  Blast(Int32, Int32, School)
  Held(Int32)
  Resisted(Int32)
  Leapt(Int32)
  Rose(Int32)
  Arrived(Int32)
  Fell(Int32)
  Inspired(Side)
  Tiring
}

///|
/// A missile on its way. The attack is rolled when it lands.
pub struct Flight {
  source : Int32
  target : Int32
  school : School
  from : (Double, Double)
  born : Int32
  lands : Int32
}

///|
pub struct Battle {
  fighters : Array[Fighter]
  flights : Array[Flight]
  events : Array[Event]
  mut tick : Int32
  mut outcome : Outcome?
  mut timed_out : Bool
  priv ours : Banner
  priv theirs : Banner
  priv rng : @random.Rng
  /// Who stands on or walks to each cell, or -1.
  priv occupied : Array[Int32]
}

///|
/// From here on everyone tires, so a battle of healers ends too.
pub let tiring_at : Int32 = 45 * 60

///|
pub let time_limit : Int32 = 80 * 60

///|
/// Nobody walks before the leapers have left.
let leap_at : Int32 = 12

///|
let swing_ticks : Int32 = 10

///|
let cast_ticks : Int32 = 26

///|
let walk_ticks : Int32 = 24

///|
let most_summons : Int32 = 4

///|
/// A battle is decided by the two forces and the seed alone, so the same battle
/// can be shown again, or fought against another player's party.
pub fn Battle::new(ours : Force, theirs : Force, seed~ : Int32) -> Battle {
  let banner_ours = Banner::of(ours)
  let banner_theirs = Banner::of(theirs)
  let fighters : Array[Fighter] = []
  for post in ours.posts {
    fighters.push(Fighter::new(fighters.length(), Ours, post, banner_ours))
  }
  for post in theirs.posts {
    fighters.push(Fighter::new(fighters.length(), Theirs, post, banner_theirs))
  }
  let occupied = Array::make(cells, -1)
  for fighter in fighters {
    occupied[fighter.cell] = fighter.id
  }
  let battle = {
    fighters,
    flights: [],
    events: [],
    tick: 0,
    outcome: None,
    timed_out: false,
    ours: banner_ours,
    theirs: banner_theirs,
    rng: @random.Rng::new(seed),
    occupied,
  }
  battle.open()
  battle
}

///|
fn Battle::banner(self : Battle, side : Side) -> Banner {
  match side {
    Ours => self.ours
    Theirs => self.theirs
  }
}

///|
/// Shields, horns and hourglasses that work from the first moment.
fn Battle::open(self : Battle) -> Unit {
  for fighter in self.fighters {
    let banner = self.banner(fighter.side)
    let share = (percent : Int32) => fighter.max_hp * percent / 100
    if banner.has(golden_oil) {
      fighter.shield += share(15)
    }
    if banner.has(war_horn) {
      fighter.haste = 40
      fighter.hasted = 360
    }
    if self.banner(fighter.side.other()).has(hourglass) {
      fighter.stunned = fighter.hindered(120)
    }
    let mut cover = 0
    for other in self.fighters {
      if other.side == fighter.side && distance(other.cell, fighter.cell) <= 1 {
        if other.has(Paladin) {
          cover = cover.max(banner.amount(Paladin))
        }
        if other.holds(lion_shield) {
          cover = cover.max(20)
        }
      }
    }
    fighter.shield += share(cover)
  }
}

///|
pub fn Battle::living(self : Battle, side : Side) -> Array[Fighter] {
  self.fighters.filter(fighter => fighter.alive() && fighter.side == side)
}

///|
/// Hit points left on one side, in percent of what it began with.
pub fn Battle::strength(self : Battle, side : Side) -> Int32 {
  let mut left = 0
  let mut full = 0
  for fighter in self.fighters {
    if fighter.side == side && !fighter.summoned {
      left += fighter.hp.max(0)
      full += fighter.max_hp
    }
  }
  if full == 0 {
    0
  } else {
    left * 100 / full
  }
}

///|
/// Spend a moment of inspiration: the next attack of everyone on this side is
/// at an advantage.
pub fn Battle::inspire(self : Battle, side : Side) -> Unit {
  for fighter in self.living(side) {
    fighter.blessed = true
  }
  self.events.push(Inspired(side))
}

///|
pub fn Battle::step(self : Battle) -> Unit {
  if self.outcome is Some(_) {
    return
  }
  self.tick += 1
  if self.tick % 60 == 0 {
    self.each_second()
  }
  // Neither side is favored by being listed first.
  let count = self.fighters.length()
  for i in 0..<count {
    let index = if self.tick % 2 == 0 { i } else { count - 1 - i }
    let fighter = self.fighters[index]
    if fighter.alive() {
      self.act(fighter)
    }
  }
  if self.flights.length() > 0 {
    let landing = self.flights.filter(flight => flight.lands <= self.tick)
    self.flights.retain(flight => flight.lands > self.tick)
    for flight in landing {
      let source = self.fighters[flight.source]
      let target = self.fighters[flight.target]
      if target.alive() {
        self.strike(source, target)
      }
    }
  }
  self.judge()
}

///|
fn Battle::judge(self : Battle) -> Unit {
  let mut ours = false
  let mut theirs = false
  for fighter in self.fighters {
    if fighter.alive() {
      match fighter.side {
        Ours => ours = true
        Theirs => theirs = true
      }
    }
  }
  if !ours {
    self.outcome = Some(Lost)
  } else if !theirs {
    self.outcome = Some(Won)
  } else if self.tick >= time_limit {
    self.timed_out = true
    self.outcome = Some(Lost)
  }
}

///|
/// Run to the end. For tests and forecasts.
pub fn Battle::finish(self : Battle) -> Outcome {
  while self.outcome is None {
    self.step()
    self.events.clear()
  }
  self.outcome.unwrap()
}

///|
fn Battle::each_second(self : Battle) -> Unit {
  if self.tick == tiring_at {
    self.events.push(Tiring)
  }
  let worn = if self.tick >= tiring_at {
    3 + (self.tick - tiring_at) / 120
  } else {
    0
  }
  for fighter in self.fighters {
    if !fighter.alive() {
      continue
    }
    if fighter.regrowth > 0 && fighter.hp < fighter.max_hp && worn == 0 {
      let gain = (fighter.max_hp * fighter.regrowth / 100).max(1)
      fighter.hp = (fighter.hp + gain).min(fighter.max_hp)
      fighter.healed += gain
    }
    if worn > 0 {
      fighter.hp -= (fighter.max_hp * worn / 100).max(1)
      if fighter.hp <= 0 {
        fighter.hp = 0
        self.fall(fighter)
      }
    }
  }
}

///|
fn count_down(value : Int32) -> Int32 {
  if value > 0 {
    value - 1
  } else {
    0
  }
}

///|
fn Battle::act(self : Battle, fighter : Fighter) -> Unit {
  fighter.blinded = count_down(fighter.blinded)
  fighter.taunted = count_down(fighter.taunted)
  fighter.untouched = count_down(fighter.untouched)
  fighter.hasted = count_down(fighter.hasted)
  if fighter.walking > 0 {
    fighter.walking -= 1
    if fighter.walking == 0 {
      fighter.leaping = false
    }
    return
  }
  if fighter.stunned > 0 {
    fighter.stunned -= 1
    return
  }
  if self.tick == leap_at && (fighter.has(Rogue) || fighter.quirk(Prowler)) {
    self.leap_behind(fighter)
    return
  }
  if self.tick <= leap_at + 4 {
    return
  }
  if fighter.wait > 0 {
    let rage = self.banner(fighter.side).amount(Barbarian)
    fighter.wait -= fighter.speed(rage)
  }
  if fighter.casting > 0 {
    fighter.casting -= 1
    if fighter.casting == 0 {
      self.cast(fighter)
    }
    return
  }
  if fighter.swinging > 0 {
    fighter.swinging -= 1
    if fighter.swinging == 0 {
      self.release(fighter)
    }
    return
  }
  self.choose(fighter)
}

///|
/// Decide what to do now that nothing is under way: cast, attack, or walk.
fn Battle::choose(self : Battle, fighter : Fighter) -> Unit {
  let target = self.find_target(fighter)
  match target {
    Some(target) => {
      fighter.target = target.id
      if fighter.focus >= fighter.nature().focus {
        fighter.focus = 0
        fighter.casting = cast_ticks
        fighter.cast_at = self.tick
        self.events.push(Cast(fighter.id))
      } else if fighter.wait <= 0 {
        fighter.wait += fighter.nature().period * 100
        fighter.swinging = swing_ticks
        fighter.swung_at = self.tick
      }
    }
    None => self.walk(fighter)
  }
}

///|
/// Someone to attack from here: whoever taunts, the present target, or else
/// the nearest foe in reach.
fn Battle::find_target(self : Battle, fighter : Fighter) -> Fighter? {
  let reaches = (id : Int32) => {
    id >= 0 &&
    self.fighters[id].alive() &&
    distance(fighter.cell, self.fighters[id].cell) <= fighter.range
  }
  if fighter.taunted > 0 && self.fighters[fighter.taunter].alive() {
    return if reaches(fighter.taunter) {
      Some(self.fighters[fighter.taunter])
    } else {
      None
    }
  }
  if reaches(fighter.target) {
    return Some(self.fighters[fighter.target])
  }
  self.nearest_foe(fighter, fighter.cell, fighter.range)
}

///|
fn Battle::nearest_foe(
  self : Battle,
  fighter : Fighter,
  cell : Int32,
  reach : Int32,
) -> Fighter? {
  let mut best : Fighter? = None
  let mut closest = reach + 1
  for other in self.fighters {
    if other.side != fighter.side && other.alive() {
      let steps = distance(cell, other.cell)
      if steps < closest {
        closest = steps
        best = Some(other)
      }
    }
  }
  best
}

///|
/// Take one step toward the nearest free cell from which someone is in reach.
fn Battle::walk(self : Battle, fighter : Fighter) -> Unit {
  let quarry = if fighter.taunted > 0 && self.fighters[fighter.taunter].alive() {
    Some(self.fighters[fighter.taunter])
  } else {
    None
  }
  let good = (cell : Int32) => {
    match quarry {
      Some(foe) => distance(cell, foe.cell) <= fighter.range
      None => self.nearest_foe(fighter, cell, fighter.range) is Some(_)
    }
  }
  let first = Array::make(cells, -1)
  let queue : Array[Int32] = [fighter.cell]
  first[fighter.cell] = fighter.cell
  let mut head = 0
  while head < queue.length() {
    let cell = queue[head]
    head += 1
    for next in neighbors(cell) {
      if first[next] < 0 && self.occupied[next] < 0 {
        first[next] = if cell == fighter.cell { next } else { first[cell] }
        if good(next) {
          self.move_to(fighter, first[next], walk_ticks, leap=false)
          return
        }
        queue.push(next)
      }
    }
  }
}

///|
fn Battle::move_to(
  self : Battle,
  fighter : Fighter,
  cell : Int32,
  ticks : Int32,
  leap~ : Bool,
) -> Unit {
  self.occupied[fighter.cell] = -1
  self.occupied[cell] = fighter.id
  fighter.from = fighter.cell
  fighter.cell = cell
  fighter.walking = ticks
  fighter.walk_ticks = ticks
  fighter.leaping = leap
  if leap {
    self.events.push(Leapt(fighter.id))
  }
}

///|
/// Free cell nearest to another, or None on a full board.
fn Battle::free_near(self : Battle, cell : Int32, from : Int32) -> Int32? {
  let mut best : Int32? = None
  let mut least = 1000
  for other in 0..<cells {
    if self.occupied[other] < 0 {
      let cost = distance(cell, other) * 20 + distance(from, other)
      if cost < least {
        least = cost
        best = Some(other)
      }
    }
  }
  best
}

///|
/// Rogues open the battle behind the foe farthest from them.
fn Battle::leap_behind(self : Battle, fighter : Fighter) -> Unit {
  guard self.farthest_foe(fighter) is Some(foe) else { return }
  // Prefer the far side of the target.
  let (column, row) = place_of(foe.cell)
  let beyond = match fighter.side {
    Ours => (column + 1).min(columns - 1)
    Theirs => (column - 1).max(0)
  }
  let behind = cell_at(beyond, row)
  let landing = if self.occupied[behind] < 0 {
    Some(behind)
  } else {
    self.free_near(foe.cell, behind)
  }
  if landing is Some(cell) {
    fighter.target = foe.id
    self.move_to(fighter, cell, 26, leap=true)
  }
}

///|
fn Battle::farthest_foe(self : Battle, fighter : Fighter) -> Fighter? {
  let mut best : Fighter? = None
  let mut most = -1
  for other in self.fighters {
    if other.side != fighter.side && other.alive() {
      let steps = distance(fighter.cell, other.cell)
      if steps > most {
        most = steps
        best = Some(other)
      }
    }
  }
  best
}

///|
/// The swing is over: hit, or let the missile go.
fn Battle::release(self : Battle, fighter : Fighter) -> Unit {
  let target = self.fighters[fighter.target]
  if !target.alive() {
    return
  }
  if fighter.range <= 2 {
    self.strike(fighter, target)
  } else {
    self.shoot(fighter, target, 0)
    let twice = self.banner(fighter.side).amount(Ranger)
    if fighter.has(Ranger) && self.rng.percent(twice) {
      self.shoot(fighter, target, 9)
    }
  }
}

///|
fn Battle::shoot(
  self : Battle,
  fighter : Fighter,
  target : Fighter,
  delay : Int32,
) -> Unit {
  self.flights.push({
    source: fighter.id,
    target: target.id,
    school: fighter.nature().school,
    from: middle(fighter.cell),
    born: self.tick + delay,
    lands: self.tick + delay + 6 + distance(fighter.cell, target.cell) * 4,
  })
}

///|
/// Whether someone other than `fighter` on its side stands next to the target.
fn Battle::flanked(self : Battle, fighter : Fighter, target : Fighter) -> Bool {
  self.fighters
  .iter()
  .any(other => {
    other.id != fighter.id &&
    other.side == fighter.side &&
    other.alive() &&
    distance(other.cell, target.cell) == 1
  })
}

///|
/// How this attack would be rolled now.
pub fn Battle::edge(self : Battle, fighter : Fighter, target : Fighter) -> Edge {
  Edge::of(
    fighter.keen ||
    fighter.blessed ||
    (fighter.quirk(Pack) && self.flanked(fighter, target)),
    fighter.blinded > 0 || target.elusive,
  )
}

///|
fn Battle::attack_roll(
  self : Battle,
  fighter : Fighter,
  target : Fighter,
) -> Roll {
  let armor = target.armor()
  let edge = self.edge(fighter, target)
  fighter.blessed = false
  let roll = roll_d20(
    self.rng,
    fighter.hit,
    armor,
    edge~,
    critical_from=fighter.critical_from,
    lucky=if fighter.holds(lucky_coin) { 6 } else { 0 },
  )
  if roll.critical && self.banner(target.side).has(black_cat) {
    { ..roll, critical: false, }
  } else {
    roll
  }
}

///|
/// One attack: a d20 against armor, then the weapon's dice.
fn Battle::strike(self : Battle, fighter : Fighter, target : Fighter) -> Unit {
  let roll = self.attack_roll(fighter, target)
  fighter.focus += 10
  fighter.momentum = (fighter.momentum + 1).min(12)
  if !roll.success {
    self.events.push(Rolled(fighter.id, target.id, roll, 0))
    return
  }
  let times = if !roll.critical {
    1
  } else if fighter.holds(cleaver) {
    3
  } else {
    2
  }
  let percent = damage_at(fighter.stars) * fighter.strength / 100
  let mut amount = (
      fighter.nature().dice.roll(self.rng, times~) + fighter.might
    ) *
    percent /
    100
  if fighter.has(Rogue) && self.flanked(fighter, target) {
    let sneak = self.banner(fighter.side).amount(Rogue)
    amount = amount * (100 + sneak) / 100
  }
  if fighter.holds(sun_blade) && target.max_hp > fighter.max_hp {
    amount = amount * 140 / 100
  }
  let dealt = self.wound(fighter, target, amount, spell=false)
  self.events.push(Rolled(fighter.id, target.id, roll, dealt))
  if fighter.holds(flame_tongue) && target.alive() {
    let burn = d(1, 8).roll(self.rng) * percent / 100
    self.harm(fighter, target, burn, Fire) |> ignore
  }
  if fighter.holds(twisted_dagger) {
    target.sundered = (target.sundered + 1).min(6)
  }
  if fighter.holds(maul) && self.rng.percent(20) {
    self.stun(target, 60)
  }
  self.answer(fighter, target, dealt)
}

///|
/// What striking someone costs the striker.
fn Battle::answer(
  self : Battle,
  fighter : Fighter,
  target : Fighter,
  dealt : Int32,
) -> Unit {
  if !fighter.alive() {
    return
  }
  let near = distance(fighter.cell, target.cell) <= 1
  if near && target.holds(thorn_mail) {
    self.harm(target, fighter, dealt * 45 / 100, Nature) |> ignore
  }
  if near && target.quirk(Fiery) && fighter.alive() {
    self.harm(
      target,
      fighter,
      2 * damage_at(target.stars) * target.strength / 10000 + 1,
      Fire,
    )
    |> ignore
  }
  let rebuke = self.banner(target.side).amount(Fiendkin)
  if target.has(Fiendkin) && rebuke > 0 && fighter.alive() {
    self.harm(target, fighter, rebuke * damage_at(target.stars) / 100, Fire)
    |> ignore
  }
}

///|
/// Harm that needs no attack roll.
fn Battle::harm(
  self : Battle,
  source : Fighter,
  target : Fighter,
  amount : Int32,
  school : School,
  saved~ : Bool = false,
) -> Int32 {
  if amount <= 0 || !target.alive() {
    return 0
  }
  let dealt = self.wound(source, target, amount, spell=true)
  self.events.push(Harmed(source.id, target.id, dealt, school, saved))
  dealt
}

///|
/// Take hit points off someone, and everything that follows from it. Returns
/// what got through armor traits, shields included.
fn Battle::wound(
  self : Battle,
  source : Fighter,
  target : Fighter,
  amount : Int32,
  spell~ : Bool,
) -> Int32 {
  if target.untouched > 0 || !target.alive() {
    return 0
  }
  let mut amount = amount * (100 - target.ward) / 100
  if spell && target.holds(calm_amulet) {
    amount = amount / 2
  }
  let amount = amount.max(1)
  let absorbed = amount.min(target.shield)
  target.shield -= absorbed
  target.hp -= amount - absorbed
  target.hurt_at = self.tick
  target.taken += amount
  source.dealt += amount
  target.focus += (amount * 50 / target.max_hp).min(12)
  if source.alive() {
    let percent = source.thirst + (if spell { 0 } else { source.leech })
    self.restore(source, amount * percent / 100) |> ignore
  }
  if target.hp <= 0 {
    target.hp = 0
    self.fall(target)
  } else if !target.breathed &&
    target.has(Dragonkin) &&
    target.hp * 2 < target.max_hp {
    self.breathe(target)
  }
  amount
}

///|
/// Dragon-folk breathe fire on everyone near when they are half beaten.
fn Battle::breathe(self : Battle, fighter : Fighter) -> Unit {
  let force = self.banner(fighter.side).amount(Dragonkin)
  if force == 0 {
    return
  }
  fighter.breathed = true
  self.events.push(Blast(fighter.cell, 2, Fire))
  for other in self.living(fighter.side.other()) {
    if distance(fighter.cell, other.cell) <= 2 {
      self.harm(fighter, other, force * damage_at(fighter.stars) / 100, Fire)
      |> ignore
    }
  }
}

///|
/// Someone is out of hit points: up again, or gone.
fn Battle::fall(self : Battle, fighter : Fighter) -> Unit {
  let banner = self.banner(fighter.side)
  let percent = if fighter.rises > 0 {
    fighter.rises -= 1
    fighter.rise_percent
  } else if banner.feather && !fighter.summoned {
    banner.feather = false
    50
  } else {
    0
  }
  if percent > 0 {
    fighter.hp = (fighter.max_hp * percent / 100).max(1)
    fighter.untouched = 24
    self.events.push(Rose(fighter.id))
    return
  }
  fighter.fell_at = self.tick
  self.occupied[fighter.cell] = -1
  self.events.push(Fell(fighter.id))
}

///|
/// Heal, and return what was really gained.
fn Battle::restore(self : Battle, target : Fighter, amount : Int32) -> Int32 {
  // The tired heal no more, or healers would never lose.
  if amount <= 0 || !target.alive() || self.tick >= tiring_at {
    return 0
  }
  let gain = amount.min(target.max_hp - target.hp)
  target.hp += gain
  target.healed += gain
  gain
}

///|
/// Heal by a spell, which shows.
fn Battle::mend(self : Battle, target : Fighter, amount : Int32) -> Unit {
  let gain = self.restore(target, amount)
  if gain > 0 {
    self.events.push(Mended(target.id, gain))
  }
}

///|
fn Battle::stun(self : Battle, target : Fighter, ticks : Int32) -> Unit {
  let ticks = target.hindered(ticks)
  if !target.alive() || target.untouched > 0 || ticks == 0 {
    return
  }
  target.stunned = target.stunned.max(ticks)
  target.swinging = 0
  self.events.push(Held(target.id))
}
