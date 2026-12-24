///|
#derive(Eq, Debug)
pub(all) enum Side {
  Mine
  Theirs
}

///|
pub fn Side::other(self : Side) -> Side {
  match self {
    Mine => Theirs
    Theirs => Mine
  }
}

///|
/// What happened in the last steps, for sound, effects and numbers. `Int32`s
/// are the index of the tool in `Fighter.slots`, then the amount.
#derive(Debug)
pub(all) enum Event {
  /// `side` hit the other. The flag says the shield took all of it.
  Hit(Side, Int32, Int32, Bool)
  Guarded(Side, Int32, Int32)
  Healed(Side, Int32, Int32)
  Poisoned(Side, Int32, Int32)
  /// A big attack met a brace, and its owner stumbles.
  Parried(Int32)
  /// A big attack got through.
  Smashed(Int32)
  VenomTick(Side, Int32)
  Tired(Int32)
}

///|
/// A tool in the fight and what it has done so far.
pub struct Slot {
  piece : Piece
  power : Power
  /// Helpers of this tool: slot index and what each use owes them.
  priv helpers : Array[(Int32, Int32)]
  mut progress : Int32
  mut uses : Int32
  mut dealt : Int32
  mut guarded : Int32
  mut healed : Int32
  /// For helpers: what they added to their neighbors' uses.
  mut helped : Int32
}

///|
pub struct Fighter {
  max_hp : Int32
  mut hp : Int32
  mut shield : Int32
  /// Taken off every hit, down to 1.
  armor : Int32
  mut braces : Int32
  /// Ticks left of the current brace.
  mut braced : Int32
  /// Ticks its tools stay stopped.
  mut stopped : Int32
  slots : Array[Slot]
  /// Venom due in the next three seconds.
  priv venom : Array[Int32]
  mut venom_taken : Int32
  mut parried : Int32
  mut smashed : Int32
  /// Health and shield lost to big attacks.
  mut smash_taken : Int32
}

///|
pub struct Duel {
  mine : Fighter
  theirs : Fighter
  mut clock : Int32
  mut winner : Side?
  events : Array[Event]
}

///|
pub let venom_seconds : Int32 = 3

///|
/// How long a brace holds. Also the window in which it stops a big attack.
pub let brace_ticks : Int32 = 45

///|
pub let base_braces : Int32 = 2

///|
/// How long a rival stumbles after a parry.
pub let stumble_ticks : Int32 = 90

///|
/// From here both sides tire, faster every second, so every fight ends.
pub let tired_from : Int32 = 20 * 60

///|
fn Fighter::new(bag : Bag, max_hp : Int32, braces : Int32) -> Fighter {
  let links = bag.links()
  let slots = bag.pieces.map(piece => {
    let power = piece.power(links)
    let helpers : Array[(Int32, Int32)] = []
    for link in links {
      if link.to == piece.id {
        let index = bag.pieces
          .search_by(other => other.id == link.from)
          .unwrap()
        let owed = match link.effect {
          Venom => link.amount * venom_seconds
          Speed => 0
          _ => link.amount
        }
        helpers.push((index, owed))
      }
    }
    {
      piece,
      power,
      helpers,
      progress: 0,
      uses: 0,
      dealt: 0,
      guarded: 0,
      healed: 0,
      helped: 0,
    }
  })
  {
    max_hp,
    hp: max_hp,
    shield: 0,
    armor: bag.total(Mail),
    braces: braces + bag.total(Charm),
    braced: 0,
    stopped: 0,
    slots,
    venom: Array::make(venom_seconds, 0),
    venom_taken: 0,
    parried: 0,
    smashed: 0,
    smash_taken: 0,
  }
}

///|
/// Only the player braces.
pub fn Duel::new(
  mine : Bag,
  my_hp : Int32,
  theirs : Bag,
  their_hp : Int32,
) -> Duel {
  {
    mine: Fighter::new(mine, my_hp, base_braces),
    theirs: Fighter::new(theirs, their_hp, 0),
    clock: 0,
    winner: None,
    events: [],
  }
}

///|
pub fn Duel::fighter(self : Duel, side : Side) -> Fighter {
  match side {
    Mine => self.mine
    Theirs => self.theirs
  }
}

///|
/// Raise the arms for `brace_ticks`. False when there is nothing left to spend.
pub fn Duel::brace(self : Duel) -> Bool {
  let me = self.mine
  if self.winner is Some(_) || me.braces <= 0 || me.braced > 0 {
    return false
  }
  me.braces -= 1
  me.braced = brace_ticks
  true
}

///|
/// Ticks until the rival's next big attack, and the slot it comes from.
pub fn Duel::threat(self : Duel) -> (Int32, Int32)? {
  let mut nearest : (Int32, Int32)? = None
  for index, slot in self.theirs.slots {
    if slot.piece.kind.mighty() {
      let left = slot.power.period - slot.progress + self.theirs.stopped
      match nearest {
        Some((other, _)) if other <= left => ()
        _ => nearest = Some((left, index))
      }
    }
  }
  nearest
}

///|
/// Take a hit through shield and armor. Returns what it cost, shield included.
fn Fighter::hurt(self : Fighter, damage : Int32, pierce~ : Bool) -> Int32 {
  let damage = (damage - self.armor).max(1)
  let stopped = if pierce { 0 } else { damage.min(self.shield) }
  self.shield -= stopped
  self.hp -= damage - stopped
  damage
}

///|
/// One use of a tool: against the other side first, then for its own.
fn Duel::use_slot(self : Duel, side : Side, index : Int32) -> Unit {
  let me = self.fighter(side)
  let foe = self.fighter(side.other())
  let slot = me.slots[index]
  let power = slot.power
  let mighty = slot.piece.kind.mighty()
  if foe.braced > 0 && power.harms() {
    if mighty {
      foe.parried += 1
      me.stopped = stumble_ticks
      self.events.push(Parried(index))
    }
    return
  }
  if mighty {
    foe.smashed += 1
    self.events.push(Smashed(index))
  }
  self.attack(side, index)
  if power.shield > 0 {
    // Shields past half of the health would make fights endless.
    let gained = power.shield.min(me.max_hp / 2 - me.shield).max(0)
    me.shield += gained
    slot.guarded += gained
    self.events.push(Guarded(side, index, gained))
    if power.thorn > 0 {
      self.strike(side, index, power.thorn, pierce=false) |> ignore
    }
  }
  if power.heal > 0 {
    let gained = power.heal.min(me.max_hp - me.hp).max(0)
    me.hp += gained
    slot.healed += gained
    self.events.push(Healed(side, index, gained))
  }
  for helper in slot.helpers {
    me.slots[helper.0].helped += helper.1
  }
}

///|
/// The damage, venom and snare of a tool.
fn Duel::attack(self : Duel, side : Side, index : Int32) -> Unit {
  let foe = self.fighter(side.other())
  let { piece, power, .. } = self.fighter(side).slots[index]
  let mut cost = 0
  if power.damage > 0 {
    cost += self.strike(side, index, power.damage, pierce=piece.kind == Spear)
  }
  if power.venom > 0 {
    for second in 0..<venom_seconds {
      foe.venom[second] += power.venom
    }
    cost += power.venom * venom_seconds
    self.events.push(Poisoned(side, index, power.venom))
  }
  if piece.kind.mighty() {
    foe.smash_taken += cost
  }
  if power.snare > 0 {
    foe.stopped = foe.stopped.max(power.snare)
  }
}

///|
/// Hit the other side, and return what it cost them.
fn Duel::strike(
  self : Duel,
  side : Side,
  index : Int32,
  damage : Int32,
  pierce~ : Bool,
) -> Int32 {
  let foe = self.fighter(side.other())
  let before = foe.hp
  let cost = foe.hurt(damage, pierce~)
  self.fighter(side).slots[index].dealt += cost
  self.events.push(Hit(side, index, cost, foe.hp == before))
  cost
}

///|
fn Duel::act(self : Duel, side : Side) -> Unit {
  let me = self.fighter(side)
  if me.stopped > 0 {
    me.stopped -= 1
    return
  }
  for index, slot in me.slots {
    if slot.power.period > 0 {
      slot.progress += 1
      if slot.progress >= slot.power.period {
        slot.progress = 0
        slot.uses += 1
        self.use_slot(side, index)
      }
    }
  }
}

///|
/// Once a second: venom, then tiredness. Neither shield nor brace helps.
fn Duel::second(self : Duel) -> Unit {
  for side in [Mine, Theirs] {
    let fighter = self.fighter(side)
    let due = fighter.venom.remove(0)
    fighter.venom.push(0)
    if due > 0 {
      fighter.hp -= due
      fighter.venom_taken += due
      self.events.push(VenomTick(side, due))
    }
  }
  if self.clock > tired_from {
    let loss = (self.clock - tired_from) / 60 * 2
    self.mine.hp -= loss
    self.theirs.hp -= loss
    self.events.push(Tired(loss))
  }
}

///|
/// One tick. Both sides act before anyone falls; falling together is a win.
pub fn Duel::step(self : Duel) -> Unit {
  if self.winner is Some(_) {
    return
  }
  self.clock += 1
  self.act(Mine)
  self.act(Theirs)
  if self.mine.braced > 0 {
    self.mine.braced -= 1
  }
  if self.clock % 60 == 0 {
    self.second()
  }
  if self.theirs.hp <= 0 {
    self.winner = Some(Mine)
  } else if self.mine.hp <= 0 {
    self.winner = Some(Theirs)
  }
}

///|
/// Venom a fighter loses in the coming second.
pub fn Fighter::venom_due(self : Fighter) -> Int32 {
  self.venom[0]
}

///|
/// When each side would fall if the other could not. The earlier one is what a
/// real fight comes to.
pub struct Forecast {
  to_win : Int32
  to_lose : Int32
}

///|
pub fn Forecast::wins(self : Forecast) -> Bool {
  self.to_win <= self.to_lose
}

///|
let never : Int32 = 60 * 60

///|
/// `braced` spends every brace on the first big attacks, in time.
fn forecast(
  mine : Bag,
  my_hp : Int32,
  theirs : Bag,
  their_hp : Int32,
  braced~ : Bool,
) -> Forecast {
  let unlimited = 1000000
  fn length(my_hp : Int32, their_hp : Int32) -> Int32 {
    let duel = Duel::new(mine, my_hp, theirs, their_hp)
    while duel.winner is None && duel.clock < never {
      if braced && duel.threat() is Some((left, _)) && left < brace_ticks / 2 {
        duel.brace() |> ignore
      }
      duel.step()
    }
    duel.clock
  }

  { to_win: length(unlimited, their_hp), to_lose: length(my_hp, unlimited), }
}

///|
/// Shield raised so far by all its tools.
pub fn Fighter::shielded(self : Fighter) -> Int32 {
  self.slots.fold(init=0, (sum, slot) => sum + slot.guarded)
}
