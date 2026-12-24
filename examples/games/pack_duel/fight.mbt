///|
/// Steps before the first big attack at which the lesson stops the clock.
let lesson_at : Int32 = 24

///|
/// Fast forward drops to normal speed this long before a big attack.
let slow_at : Int32 = 110

///|
fn PackDuel::start_fight(self : PackDuel) -> Unit {
  self.let_go()
  let duel = self.run.fight()
  self.screen.show(Fight)
  self.ended = 0
  self.lesson = false
  self.notice.clear()
  self.fx.pop(480.0, 150.0, "第\{self.run.round}戦", @kit.gold, size=3.0)
  duel.events.clear()
  @kit.play(Start)
}

///|
/// Steps the rules take on this frame.
fn PackDuel::pace(self : PackDuel, duel : @sim.Duel) -> Int32 {
  if !self.fast {
    return 1
  }
  match duel.threat() {
    Some((left, _)) if left < slow_at && duel.mine.braces > 0 => 1
    _ => 3
  }
}

///|
fn PackDuel::step_fight(self : PackDuel, frame : @kit.Frame) -> Unit {
  guard self.run.duel is Some(duel) else { return }
  if frame.click == "speed" {
    self.fast = !self.fast
    @kit.play(Tick)
  }
  if frame.click == "brace" && duel.brace() {
    self.parried_before = duel.mine.parried
    self.lesson = false
    @kit.play(Place, pitch=1.6)
  }
  if duel.winner is Some(_) {
    self.ended += 1
    if self.ended > 60 {
      self.run.settle()
      self.screen.show(Report)
      self.notice.clear()
      @kit.play(if duel.winner is Some(Mine) { LevelUp } else { Lose })
    }
    return
  }
  if self.lesson {
    return
  }
  for _ in 0..<self.pace(duel) {
    let braced = duel.mine.braced
    duel.step()
    if braced > 0 &&
      duel.mine.braced == 0 &&
      duel.mine.parried == self.parried_before {
      self.notice.say(
        "構えが早すぎました。大技の印が緑の枠に入ってから押します。",
      )
    }
    if self.run.round == 1 &&
      duel.mine.parried + duel.mine.smashed == 0 &&
      duel.mine.braced == 0 &&
      duel.threat() is Some((left, _)) &&
      left == lesson_at {
      self.lesson = true
      break
    }
  }
  self.react(duel)
}

///|
/// Turn what happened in the rules into sound and effects.
fn PackDuel::react(self : PackDuel, duel : @sim.Duel) -> Unit {
  // One sound a step is enough for all the hits in it.
  let mut loud = false
  for event in duel.events {
    if event is Hit(side, _, _, _) && !loud {
      loud = true
      @kit.play(Shoot, pitch=if side == Mine { 1.2 } else { 0.7 })
    }
    self.show_event(duel, event)
  }
  duel.events.clear()
}

///|
fn PackDuel::show_event(
  self : PackDuel,
  duel : @sim.Duel,
  event : @sim.Event,
) -> Unit {
  match event {
    Hit(side, index, cost, absorbed) => {
      let color = if side == Mine { @kit.gold } else { @kit.bad }
      self.shoot(duel, side, index, color)
      if cost >= 6 {
        let (x, y) = portrait(side.other())
        self.fx.pop(
          x + (index % 3 - 1).to_double() * 26.0,
          y - 30.0,
          cost.to_string(),
          if absorbed {
            @kit.sky
          } else {
            @kit.ink
          },
          size=if cost >= 40 { 2.0 } else { 1.0 },
        )
      }
    }
    Guarded(side, index, gained) =>
      self.show_gain(duel, side, index, gained, @kit.sky)
    Healed(side, index, gained) =>
      self.show_gain(duel, side, index, gained, @kit.good)
    Poisoned(side, index, _) =>
      self.shoot(duel, side, index, effect_color(Venom))
    VenomTick(side, amount) => {
      let (x, y) = portrait(side)
      self.fx.pop(x, y + 20.0, "毒 \{amount}", effect_color(Venom))
    }
    Parried(index) => self.show_parry(duel, index)
    Smashed(_) => self.show_smash(duel)
    Tired(_) =>
      if self.notice.text() == "" {
        self.notice.say(
          "20秒を過ぎました。疲れで両方の体力が減り、だんだん大きくなります。",
        )
      }
  }
}

///|
/// A line from a tool to the other side.
fn PackDuel::shoot(
  self : PackDuel,
  duel : @sim.Duel,
  side : @sim.Side,
  index : Int32,
  color : Int32,
) -> Unit {
  let from = slot_center(duel, side, index)
  self.shots.add({ from, to: portrait(side.other()), color, })
}

///|
fn PackDuel::show_gain(
  self : PackDuel,
  duel : @sim.Duel,
  side : @sim.Side,
  index : Int32,
  gained : Int32,
  color : Int32,
) -> Unit {
  if gained > 0 {
    let (x, y) = slot_center(duel, side, index)
    self.fx.pop(x, y - 10.0, "+\{gained}", color)
  }
}

///|
fn PackDuel::show_parry(
  self : PackDuel,
  duel : @sim.Duel,
  index : Int32,
) -> Unit {
  let (x, y) = slot_center(duel, Theirs, index)
  let (px, py) = portrait(Mine)
  self.fx.burst(px + 30.0, py, @kit.gold, count=26, speed=4.0)
  self.fx.burst(x, y, @kit.sky, count=12)
  self.fx.pop(px, py - 60.0, "止めた!", @kit.gold, size=2.0)
  self.fx.shake(5.0)
  self.notice.say(
    "大技を止めました。相手の道具は少しの間止まります。",
  )
  @kit.play(LevelUp)
}

///|
fn PackDuel::show_smash(self : PackDuel, duel : @sim.Duel) -> Unit {
  let (x, y) = portrait(Mine)
  self.fx.burst(x, y, @kit.bad, count=26, speed=4.0)
  self.fx.shake(12.0)
  if duel.mine.braces > 0 {
    self.notice.say(
      "大技を受けました。印が左端に着く前に「構える」と止められます。残り\{duel.mine.braces}回です。",
    )
  }
  @kit.play(Hurt)
}

///|
fn PackDuel::leave_report(self : PackDuel, frame : @kit.Frame) -> Unit {
  match self.run.phase {
    Champion | Beaten => {
      self.screen.show(Over)
      @kit.play(if self.run.phase == Champion { Win } else { Lose })
    }
    _ => {
      self.run.next_shop()
      self.screen.show(Shop)
      self.hover = ""
      self.rest = Some((frame.x, frame.y))
      self.changed()
      self.fx.clear()
      self.shots.clear()
      @kit.play(Coin)
    }
  }
}
