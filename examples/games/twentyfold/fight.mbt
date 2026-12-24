///|
/// Frames between the last blow and the result.
let result_delay : Int32 = 50

///|
fn Twentyfold::step_fight(self : Twentyfold, frame : @kit.Frame) -> Unit {
  guard self.run is Some(run) && self.battle is Some(battle) else { return }
  match frame.click {
    "" => if frame.cancel { self.pin = Nobody }
    "speed" => {
      self.speed = match self.speed {
        1 => 2
        2 => 4
        _ => 1
      }
      @kit.play(Tick)
    }
    "inspire" => if run.inspire(battle) { self.react(battle) }
    "proceed" => {
      self.battle = None
      self.follow()
      @kit.play(Tick)
      return
    }
    id =>
      if @kit.spot_numbers(id, "fighter_") is [index] {
        self.pin = Fighter(index)
        @kit.play(Tick)
      }
  }
  if battle.outcome is None {
    for _ in 0..<self.speed {
      if battle.outcome is None {
        battle.step()
        self.react(battle)
      }
    }
    if battle.outcome is Some(outcome) {
      self.finish(run, battle, outcome)
    }
  } else {
    self.ended += 1
  }
}

///|
fn Twentyfold::finish(
  self : Twentyfold,
  run : @sim.Run,
  battle : @sim.Battle,
  outcome : @sim.Outcome,
) -> Unit {
  self.ended = 0
  run.conclude(battle)
  // The result is kept before the run is given up.
  if run.stage is Ended(won) {
    self.remember(run, won)
  }
  // Saved at once: closing the page does not undo a defeat.
  @kit.save(run_key, if run.stage is Ended(_) { "" } else { run.save() })
  if outcome == Won {
    @kit.play(Win)
  } else {
    self.fx.shake(8.0)
    @kit.play(Lose)
  }
}

///|
fn fighter_point(fighter : @sim.Fighter) -> (Double, Double) {
  let (x, y, hop) = fighter.position()
  let (x, y) = project(x, y)
  (x, y + 16.0 - hop * 70.0)
}

///|
/// Middle of the body, where numbers and missiles go.
fn fighter_middle(fighter : @sim.Fighter) -> (Double, Double) {
  let (x, y) = fighter_point(fighter)
  (x, y - figure_height(fighter.kind, figure_scale(fighter.kind)) * 0.45)
}

///|
/// Numbers take turns on the left and right, so quick blows stay readable.
fn Twentyfold::pop(
  self : Twentyfold,
  fighter : @sim.Fighter,
  text : String,
  color : Int32,
  size~ : Double = 1.0,
) -> Unit {
  let (x, y) = fighter_middle(fighter)
  self.pop_right = !self.pop_right
  let side = if self.pop_right { 18.0 } else { -18.0 }
  self.fx.pop(x + side, y - 20.0, text, color, size~, outline=true)
}

///|
fn Twentyfold::sound(
  self : Twentyfold,
  sound : @kit.Sound,
  pitch~ : Double = 1.0,
) -> Unit {
  // A melee would drone otherwise.
  if self.quiet == 0 {
    self.quiet = 6
    @kit.play(sound, pitch~)
  }
}

///|
/// Log what matters: at most as many lines as the panel shows are kept.
fn Twentyfold::write(
  self : Twentyfold,
  text : String,
  detail : String,
  color : Int32,
  die~ : Int32 = 0,
) -> Unit {
  self.log.push({ text, detail, color, die, })
  while self.log.length() > log_lines {
    self.log.remove(0) |> ignore
  }
}

///|
fn name_of(fighter : @sim.Fighter) -> String {
  @sim.roster[fighter.kind].name
}

///|
/// Turn what happened in the rules into numbers, sounds and log lines.
fn Twentyfold::react(self : Twentyfold, battle : @sim.Battle) -> Unit {
  let who = (id : Int32) => battle.fighters[id]
  for event in battle.events {
    match event {
      Rolled(source, target, roll, damage) =>
        self.show_roll(who(source), who(target), roll, damage)
      Harmed(_, target, amount, school, saved) => {
        let fighter = who(target)
        if amount >= 2 {
          let text = if saved { "\{amount} 半減" } else { amount.to_string() }
          self.pop(fighter, text, school_color(school))
        }
        if amount >= 12 {
          let (x, y) = fighter_middle(fighter)
          self.fx.burst(x, y, school_color(school), count=7)
        }
      }
      Mended(id, amount) =>
        if amount >= 4 {
          self.pop(who(id), "+\{amount}", mint)
        }
      Shielded(id, amount) => {
        let (x, y) = fighter_middle(who(id))
        self.streaks.add(Ring(x, y, 34.0, Holy))
        self.pop(who(id), "盾\{amount}", 0xffffff)
      }
      Cast(id) => {
        let fighter = who(id)
        let spell = @sim.roster[fighter.kind].spell
        let (x, y) = fighter_point(fighter)
        let top = figure_height(fighter.kind, figure_scale(fighter.kind))
        self.fx.pop(
          x,
          y - top - 40.0,
          spell.name,
          school_color(spell.school),
          outline=true,
        )
        self.write(
          name_of(fighter),
          "「\{spell.name}」",
          if fighter.side == Ours {
            sea
          } else {
            berry
          },
        )
        self.sound(LevelUp, pitch=if fighter.side == Ours { 0.8 } else { 0.5 })
      }
      Beam(id, cell, school) => {
        let (x0, y0) = fighter_middle(who(id))
        let (x1, y1) = cell_point(cell)
        self.streaks.add(Ray(x0, y0, x1, y1 - 20.0, school))
      }
      Blast(cell, radius, school) => {
        let (x, y) = cell_point(cell)
        self.streaks.add(Ring(x, y, hex_w * (radius.to_double() + 0.5), school))
        self.fx.burst(x, y - 10.0, school_color(school), count=20, speed=4.0)
        self.fx.shake(4.0)
        self.sound(Hit, pitch=0.5)
      }
      Held(id) => self.pop(who(id), "足止め", 0xffe792)
      Resisted(id) => self.pop(who(id), "耐えた", 0xffffff)
      Leapt(id) => {
        let (x, y) = fighter_point(who(id))
        self.fx.burst(x, y, 0xe8dcc0, count=8)
        self.sound(Shoot, pitch=1.5)
      }
      Rose(id) => {
        let fighter = who(id)
        let (x, y) = fighter_middle(fighter)
        self.fx.burst(x, y, honey, count=24, speed=3.5)
        self.pop(fighter, "起き上がった", honey)
        self.write(name_of(fighter), "起き上がった", twig)
      }
      Arrived(id) => {
        let (x, y) = fighter_middle(who(id))
        self.fx.burst(x, y, 0xcbb6ff, count=16)
      }
      Fell(id) => {
        let fighter = who(id)
        let (x, y) = fighter_middle(fighter)
        let ours = fighter.side == Ours
        self.fx.burst(
          x,
          y,
          if ours {
            coral
          } else {
            0xe8dcc0
          },
          count=18,
          speed=3.4,
        )
        self.write(
          name_of(fighter),
          "倒れた",
          if ours {
            berry
          } else {
            leaf
          },
        )
        @kit.play(if ours { Hurt } else { Coin }, pitch=0.8)
      }
      Inspired(_) => {
        for fighter in battle.living(Ours) {
          let (x, y) = fighter_middle(fighter)
          self.streaks.add(Ring(x, y, 40.0, Holy))
        }
        self.notice.say(
          "ひらめき! 味方全員の次の攻撃は、d20を2回振って良い方を取ります。",
        )
        @kit.play(LevelUp, pitch=1.3)
      }
      Tiring =>
        self.notice.say(
          "戦いが長引き、双方が疲れてきました。HPが減り続けます。",
          warning=true,
        )
    }
  }
  battle.events.clear()
}

///|
fn Twentyfold::show_roll(
  self : Twentyfold,
  source : @sim.Fighter,
  target : @sim.Fighter,
  roll : @sim.Roll,
  damage : Int32,
) -> Unit {
  let ours = source.side == Ours
  let (x, y) = fighter_middle(target)
  let school = @sim.roster[source.kind].school
  if roll.success {
    if source.range <= 1 {
      self.streaks.add(Slash(x, y, ours, school))
    }
    if roll.critical {
      self.pop(target, "会心\{damage}", honey, size=2.0)
      self.fx.burst(x, y, honey, count=14, speed=3.6)
      self.fx.shake(3.0)
      self.sound(Hit, pitch=1.5)
    } else {
      self.pop(target, damage.to_string(), if ours { 0xffffff } else { coral })
      self.sound(
        if source.range > 1 {
          Shoot
        } else {
          Hit
        },
        pitch=if ours { 1.1 } else { 0.8 },
      )
    }
  } else {
    self.pop(target, "はずれ", 0xd8ccb4)
  }
  let followed = self.pin is Fighter(id) && (id == source.id || id == target.id)
  if followed || roll.critical || roll.die == 1 {
    let sum = "\{roll.die}+\{roll.bonus}"
    let result = if roll.critical {
      "会心 \{damage}"
    } else if roll.success {
      "命中 \{damage}"
    } else {
      "はずれ"
    }
    self.write(
      "\{name_of(source)}→\{name_of(target)}",
      "\{sum} \{result}",
      if ours {
        leaf
      } else {
        berry
      },
      die=roll.die,
    )
  }
}
