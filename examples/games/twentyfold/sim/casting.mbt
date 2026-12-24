///|
/// The number a saving throw against this caster has to reach.
fn Battle::difficulty(self : Battle, caster : Fighter) -> Int32 {
  10 +
  caster.nature().tier +
  caster.stars +
  (if self.banner(caster.side).has(hex_ring) { 4 } else { 0 })
}

///|
fn Fighter::resolve(self : Fighter) -> Int32 {
  self.nature().tier + self.stars + (if self.quirk(Boss) { 3 } else { 0 })
}

///|
fn Battle::saving_throw(
  self : Battle,
  target : Fighter,
  caster : Fighter,
) -> Roll {
  roll_d20(
    self.rng,
    target.resolve() + self.banner(target.side).amount(Bard),
    self.difficulty(caster),
  )
}

///|
/// Let the finished spell go.
fn Battle::cast(self : Battle, caster : Fighter) -> Unit {
  let spell = caster.nature().spell
  let mut dealt = 0
  let foes = self.living(caster.side.other()).length()
  for part in spell.acts {
    for _ in 0..<part.times {
      if caster.alive() {
        dealt += self.perform(caster, spell, part)
      }
    }
  }
  if spell.drain > 0 && dealt > 0 && caster.alive() {
    self.mend(caster, dealt * spell.drain / 100)
  }
  if caster.holds(echo_scroll) {
    caster.focus += caster.nature().focus * 40 / 100
  }
  if spell.again && self.living(caster.side.other()).length() < foes {
    caster.focus = caster.nature().focus
  }
}

///|
fn Battle::perform(
  self : Battle,
  caster : Fighter,
  spell : Spell,
  part : Act,
) -> Int32 {
  guard self.aim_at(caster, part.aim) is Some(aim) else { return 0 }
  if part.effects.contains(Leap) &&
    self.free_near(aim.cell, caster.cell) is Some(cell) {
    if distance(caster.cell, aim.cell) > 1 {
      self.move_to(caster, cell, 14, leap=true)
    }
    caster.target = aim.id
  }
  let targets = self.reached(caster, part, aim)
  if part.effects
    .iter()
    .any(effect => effect is (Harm(_) | Pierce(_) | Crush(_))) {
    match part.area {
      Burst(radius) => self.events.push(Blast(aim.cell, radius, spell.school))
      Line(reach) => {
        let through = line(caster.cell, aim.cell, reach)
        if through.last() is Some(last) {
          self.events.push(Beam(caster.id, last, spell.school))
        }
      }
      _ =>
        for target in targets {
          self.events.push(Beam(caster.id, target.cell, spell.school))
        }
    }
  }
  let mut dealt = 0
  for target in targets {
    for effect in part.effects {
      dealt += self.apply(caster, target, effect, spell.school)
    }
  }
  // Summons come once, not once per target.
  for effect in part.effects {
    if effect is Summon(kind, count) {
      self.summon(caster, kind, count)
    }
  }
  dealt
}

///|
fn Battle::aim_at(self : Battle, caster : Fighter, aim : Aim) -> Fighter? {
  let foes = self.living(caster.side.other())
  let least = (list : Array[Fighter], rank : (Fighter) -> Int32) => {
    let mut best : Fighter? = None
    for one in list {
      if best is Some(other) && rank(other) <= rank(one) {
        continue
      }
      best = Some(one)
    }
    best
  }
  match aim {
    Me | EveryAlly => Some(caster)
    Foe => {
      let held = self.fighters[caster.target]
      if held.alive() {
        Some(held)
      } else {
        self.nearest_foe(caster, caster.cell, columns + rows)
      }
    }
    WeakestFoe => least(foes, one => one.hp + one.shield)
    StrongestFoe => least(foes, one => 0 - one.max_hp)
    FarthestFoe => self.farthest_foe(caster)
    RandomFoe | EveryFoe =>
      if foes.length() == 0 {
        None
      } else {
        Some(self.rng.pick(foes))
      }
    WeakestAlly =>
      least(self.living(caster.side), one => one.hp * 1000 / one.max_hp)
  }
}

///|
fn Battle::reached(
  self : Battle,
  caster : Fighter,
  part : Act,
  aim : Fighter,
) -> Array[Fighter] {
  match part.aim {
    EveryAlly => return self.living(caster.side)
    EveryFoe => return self.living(caster.side.other())
    _ => ()
  }
  // Around the caster: harm reaches foes, help reaches friends.
  let side = if part.aim == Me && part.effects.iter().any(Effect::hostile) {
    caster.side.other()
  } else {
    aim.side
  }
  let there = self.living(side)
  match part.area {
    One => [aim]
    Burst(radius) => there.filter(one => distance(one.cell, aim.cell) <= radius)
    Line(reach) => {
      let through = line(caster.cell, aim.cell, reach)
      there.filter(one => through.contains(one.cell))
    }
    Fan(count) => {
      let others = there.filter(one => one.id != aim.id)
      others.sort_by((a, b) => {
        distance(a.cell, aim.cell) - distance(b.cell, aim.cell)
      })
      [aim, ..others.iter().take(count - 1)]
    }
  }
}

///|
fn Effect::hostile(self : Effect) -> Bool {
  match self {
    Harm(_) | Pierce(_) | Crush(_) | Stun(_) | Blind(_) | Taunt(_) => true
    _ => false
  }
}

///|
/// One effect on one target. Returns the harm done.
fn Battle::apply(
  self : Battle,
  caster : Fighter,
  target : Fighter,
  effect : Effect,
  school : School,
) -> Int32 {
  if !target.alive() {
    return 0
  }
  let force = (dice : Dice, extra : Int32) => {
    dice.roll(self.rng) *
    damage_at(caster.stars) /
    100 *
    (100 + caster.power + extra) /
    100 *
    caster.strength /
    100
  }
  let saves = () => {
    let roll = self.saving_throw(target, caster)
    if roll.success {
      self.events.push(Resisted(target.id))
    }
    roll.success
  }
  match effect {
    Harm(dice) => {
      let roll = self.saving_throw(target, caster)
      let amount = force(dice, 0)
      let amount = if roll.success { amount / 2 } else { amount }
      self.harm(caster, target, amount, school, saved=roll.success)
    }
    Pierce(dice) => self.harm(caster, target, force(dice, 0), school)
    Crush(percent) => {
      let percent = if target.quirk(Boss) { percent / 2 } else { percent }
      self.harm(caster, target, target.max_hp * percent / 100, school)
    }
    Mend(dice) => {
      self.mend(target, force(dice, caster.care))
      0
    }
    Shield(dice) => {
      let amount = force(dice, caster.care)
      target.shield += amount
      self.events.push(Shielded(target.id, amount))
      0
    }
    Stun(ticks) => {
      if !saves() {
        self.stun(target, ticks)
      }
      0
    }
    Blind(ticks) => {
      let ticks = target.hindered(ticks)
      if ticks > 0 && !saves() {
        target.blinded = target.blinded.max(ticks)
      }
      0
    }
    Taunt(ticks) => {
      let ticks = target.hindered(ticks)
      if ticks > 0 && !saves() {
        target.taunted = ticks
        target.taunter = caster.id
      }
      0
    }
    Haste(percent, ticks) => {
      target.haste = if target.hasted > 0 {
        target.haste.max(percent)
      } else {
        percent
      }
      target.hasted = target.hasted.max(ticks)
      0
    }
    Untouched(ticks) => {
      target.untouched = target.untouched.max(ticks)
      0
    }
    Leap | Summon(_, _) => 0
  }
}

///|
fn Battle::summon(
  self : Battle,
  caster : Fighter,
  kind : Int32,
  count : Int32,
) -> Unit {
  for _ in 0..<count {
    let called = self.living(caster.side).filter(one => one.summoned).length()
    if called >= most_summons {
      return
    }
    guard self.free_near(caster.cell, caster.cell) is Some(cell) else { return }
    let fighter = Fighter::new(
      self.fighters.length(),
      caster.side,
      { kind, stars: 1, cell, items: [], },
      self.banner(caster.side),
      summoned=true,
    )
    self.fighters.push(fighter)
    self.occupied[cell] = fighter.id
    self.events.push(Arrived(fighter.id))
  }
}
