///|
/// Entries the log panel has room for.
let log_lines : Int32 = 7

///|
fn Twentyfold::draw_fight(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) && self.battle is Some(battle) else { return }
  self.fx.shaken(canvas, () => {
    ground(canvas, grounds[floor_of(run)], up=140.0)
    draw_field(canvas)
    self.draw_fighters(canvas, battle)
    self.draw_flights(canvas, battle)
    self.draw_streaks(canvas)
  })
  self.fx.draw(canvas)
  draw_traits(canvas, run.counts())
  draw_relics(canvas, run)
  self.draw_log(canvas, battle)
  self.draw_standings(canvas, run, battle)
  draw_top(canvas, run)
  self.draw_hint(canvas, self.fight_hint(battle))
  if battle.outcome is Some(outcome) && self.ended >= result_delay {
    draw_result(canvas, run, battle, outcome)
  } else {
    explain_things(canvas, run, self.hover)
  }
}

///|
/// The floor whose ground is shown. The run may be a step ahead already.
fn floor_of(run : @sim.Run) -> Int32 {
  run.floor.min(grounds.length() - 1)
}

///|
fn Twentyfold::fight_hint(self : Twentyfold, battle : @sim.Battle) -> String {
  if battle.outcome is Some(_) {
    return ""
  }
  if battle.tick < 150 {
    "英雄はひとりで戦います。クリックすると、その者のd20の出目を記録に出します。"
  } else if self.pin is Fighter(id) && id < battle.fighters.length() {
    "\{name_of(battle.fighters[id])}の攻撃と受けた攻撃を、記録に出しています。"
  } else {
    ""
  }
}

///|
/// Everyone still standing, and those who fell a moment ago, far ones first.
fn Twentyfold::draw_fighters(
  self : Twentyfold,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let shown = battle.fighters.filter(fighter => {
    fighter.alive() || battle.tick - fighter.fell_at < 36
  })
  shown.sort_by((a, b) => {
    let (ay, by) = (a.position().1, b.position().1)
    if ay < by {
      -1
    } else if ay > by {
      1
    } else {
      a.id - b.id
    }
  })
  for fighter in shown {
    self.draw_fighter(canvas, battle, fighter)
  }
}

///|
/// Whether a figure looks to the left: toward its target, else toward the
/// other side.
fn looks_left(battle : @sim.Battle, fighter : @sim.Fighter) -> Bool {
  if fighter.target >= 0 && fighter.target < battle.fighters.length() {
    let here = fighter.position().0
    let there = battle.fighters[fighter.target].position().0
    if (there - here).abs() > 0.1 {
      return there < here
    }
  }
  fighter.side == Theirs
}

///|
fn Twentyfold::draw_fighter(
  self : Twentyfold,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  fighter : @sim.Fighter,
) -> Unit {
  let (x, y) = fighter_point(fighter)
  let scale = figure_scale(fighter.kind) *
    (1.0 + (fighter.stars - 1).to_double() * 0.07)
  let left = looks_left(battle, fighter)
  let toward = if left { -1.0 } else { 1.0 }
  if !fighter.alive() {
    let gone = (battle.tick - fighter.fell_at).to_double() / 36.0
    stand(canvas, idle_places[fighter.kind], x, y, look={
      scale,
      left,
      tall: 1.0 - gone * 0.12,
      turn: 0.0 - toward * gone * 1.3,
      tint: 0xc8b8a8,
      alpha: 1.0 - gone,
    })
    return
  }
  let swung = battle.tick - fighter.swung_at
  let casting = battle.tick - fighter.cast_at
  let hurt = battle.tick - fighter.hurt_at
  let striking = (swung >= 0 && swung < 18) || (casting >= 0 && casting < 34)
  // A short lunge with a blow, a step back with a shot.
  let lunge = if swung >= 0 && swung < 16 {
    let push = @math.sin(swung.to_double() / 16.0 * @math.PI)
    toward * push * (if fighter.range > 1 { -5.0 } else { 15.0 })
  } else {
    0.0
  }
  let shiver = if hurt >= 0 && hurt < 8 {
    if hurt / 2 % 2 == 0 {
      2.5
    } else {
      -2.5
    }
  } else {
    0.0
  }
  let walking = fighter.walking > 0
  let tall = if walking {
    1.0 + @math.sin(battle.tick.to_double() * 0.45) * 0.035
  } else {
    breath(battle.tick, fighter.id)
  }
  let turn = if walking {
    @math.sin(battle.tick.to_double() * 0.3) * 0.05
  } else if fighter.stunned > 0 {
    @math.sin(battle.tick.to_double() * 0.12) * 0.08
  } else {
    0.0
  }
  let tint = if hurt >= 0 && hurt < 7 {
    0xff8a78
  } else if fighter.stunned > 0 {
    0xb8c4e8
  } else {
    0xffffff
  }
  let ground = project(fighter.position().0, fighter.position().1).1 + 16.0
  shadow(canvas, x, ground, 92.0 * scale)
  if self.pin == Fighter(fighter.id) {
    canvas.ring(x, ground, 40.0, honey, width=3.0, alpha=0.9)
  }
  if casting >= 0 && casting < 34 {
    let color = school_color(@sim.roster[fighter.kind].spell.school)
    let grow = casting.to_double() / 34.0
    canvas.ring(
      x,
      ground - 30.0,
      30.0 + grow * 26.0,
      color,
      width=4.0,
      alpha=1.0 - grow,
    )
  }
  stand(
    canvas,
    figure(fighter.kind, if striking { Strike } else { Idle }),
    x + lunge + shiver,
    y,
    look={
      scale,
      left,
      tall,
      turn,
      tint,
      alpha: if fighter.untouched > 0 {
        0.55
      } else {
        1.0
      },
    },
  )
  let top = y - figure_height(fighter.kind, scale)
  let nature = @sim.roster[fighter.kind]
  let most = fighter.max_hp.to_double()
  draw_badge(
    canvas,
    x,
    top - 14.0,
    {
      hp: fighter.hp.to_double() / most,
      shield: fighter.shield.to_double() / most,
      focus: fighter.focus.to_double() / nature.focus.to_double(),
      stars: fighter.stars,
      items: [],
      ours: fighter.side == Ours,
    },
    wide=badge_width(fighter.kind),
  )
  let mut mark = x + 34.0
  let marks : Array[(Bool, String, Int32)] = [
    (fighter.stunned > 0, "眠", 0x7cc8ff),
    (fighter.blinded > 0, "暗", 0xb58ae6),
    (fighter.blessed, "20", honey),
    (fighter.hasted > 0, "速", mint),
  ]
  for item in marks {
    if item.0 {
      canvas.text(mark, top - 18.0, item.1, color=item.2)
      mark += 17.0
    }
  }
  canvas.area("fighter_\{fighter.id}", x - 34.0, top, 68.0, y - top + 8.0)
  |> ignore
}

///|
fn Twentyfold::draw_flights(
  self : Twentyfold,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  for flight in battle.flights {
    let target = battle.fighters[flight.target]
    let (x1, y1) = fighter_middle(target)
    let (x0, y0) = project(flight.from.0, flight.from.1)
    let y0 = y0 - 26.0
    let share = (battle.tick - flight.born).to_double() /
      (flight.lands - flight.born).max(1).to_double()
    let share = share.max(0.0).min(1.0)
    let arc = @math.sin(share * @math.PI) * 18.0
    let (x, y) = (x0 + (x1 - x0) * share, y0 + (y1 - y0) * share - arc)
    let color = school_color(flight.school)
    let length = ((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)).sqrt().max(1.0)
    let (dx, dy) = ((x1 - x0) / length, (y1 - y0) / length)
    if flight.school is (Steel | Nature) {
      canvas.line(
        x - dx * 20.0,
        y - dy * 20.0,
        x + dx * 6.0,
        y + dy * 6.0,
        dark_wood,
        width=5.0,
      )
      canvas.line(
        x - dx * 18.0,
        y - dy * 18.0,
        x + dx * 6.0,
        y + dy * 6.0,
        color,
        width=2.5,
      )
    } else {
      for i in 1..<4 {
        let back = i.to_double() * 9.0
        canvas.circle(
          x - dx * back,
          y - dy * back,
          8.0 - i.to_double() * 1.6,
          color,
          alpha=0.42 - i.to_double() * 0.1,
        )
      }
      canvas.circle(x, y, 9.0, color, alpha=0.5)
      canvas.circle(x, y, 5.5, 0xfffbe8)
    }
  }
  ignore(self)
}

///|
fn Twentyfold::draw_streaks(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  self.streaks.each((streak, age) => {
    match streak {
      Slash(x, y, right, school) => {
        if age > 0.55 {
          return
        }
        let side = if right { 1.0 } else { -1.0 }
        let sweep = age / 0.55
        let color = school_color(school)
        // A crescent, drawn as a fan of thin strokes.
        for i in 0..<7 {
          let along = i.to_double() / 6.0
          if along <= sweep * 1.4 {
            let angle = -1.2 + along * 2.4
            let bulge = @math.sin(along * @math.PI)
            let (cx, cy) = (
              x + side * @math.cos(angle) * 26.0 - side * 8.0,
              y + @math.sin(angle) * 30.0,
            )
            canvas.circle(cx, cy, 1.5 + bulge * 4.5, color, alpha=1.0 - sweep)
          }
        }
      }
      Ray(x0, y0, x1, y1, school) => {
        let color = school_color(school)
        canvas.line(
          x0,
          y0,
          x1,
          y1,
          color,
          width=12.0 * (1.0 - age),
          alpha=0.6 * (1.0 - age),
        )
        canvas.line(
          x0,
          y0,
          x1,
          y1,
          0xffffff,
          width=4.0 * (1.0 - age),
          alpha=1.0 - age,
        )
      }
      Ring(x, y, radius, school) => {
        let color = school_color(school)
        canvas.circle(
          x,
          y,
          radius * (0.4 + age * 0.6),
          color,
          alpha=0.3 * (1.0 - age),
        )
        canvas.ring(
          x,
          y,
          radius * (0.4 + age * 0.6),
          color,
          width=5.0,
          alpha=1.0 - age,
        )
      }
    }
  })
}

///|
/// The log of the dice, or the card of whoever was clicked above it.
fn Twentyfold::draw_log(
  self : Twentyfold,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let mut top = 50.0
  let mut room = log_lines
  if self.pin is Fighter(id) && id < battle.fighters.length() {
    draw_card(canvas, top, fighter_sketch(battle.fighters[id]))
    top = 384.0
    room = 3
  }
  let h = 572.0 - top
  page(canvas, side_x, top, side_w, h)
  canvas.text(side_x + 14.0, top + 11.0, "さいころの記録", color=berry)
  let skip = (self.log.length() - room).max(0)
  if self.log.is_empty() {
    canvas.paragraph(
      side_x + 14.0,
      top + 36.0,
      226.0,
      "会心、出目1、呪文、倒れた者をここに書きとめます。",
      color=twig,
    )
    |> ignore
  }
  for i, line in self.log {
    if i < skip {
      continue
    }
    let y = top + 36.0 + (i - skip).to_double() * 50.0
    canvas.rect(side_x + 10.0, y, side_w - 20.0, 46.0, paper_shade)
    canvas.rect(side_x + 10.0, y, 4.0, 46.0, line.color)
    let mut left = side_x + 22.0
    if line.die > 0 {
      die(
        canvas,
        side_x + 36.0,
        y + 23.0,
        18.0,
        line.die.to_string(),
        color=if line.die == 20 {
          0xffcf5a
        } else if line.die == 1 {
          0xd06a58
        } else {
          0xdcc79a
        },
      )
      left = side_x + 60.0
    }
    canvas.text(
      left,
      y + 5.0,
      clip(line.text, side_x + side_w - 12.0 - left),
      color=bark,
    )
    canvas.text(left, y + 25.0, line.detail, color=line.color)
  }
}

///|
/// As much of a text as fits.
fn clip(text : String, width : Double) -> String {
  if @kit.text_width(text) <= width {
    return text
  }
  let kept = StringBuilder()
  let mut used = 16.0
  for ch in text {
    used += @kit.char_width(ch)
    if used > width {
      break
    }
    kept.write_char(ch)
  }
  kept.write_string("…")
  kept.to_string()
}

///|
/// Below the board: how both sides stand, and who has done how much.
fn Twentyfold::draw_standings(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
  battle : @sim.Battle,
) -> Unit {
  plank(canvas, 0.0, 578.0, screen_w, 146.0)
  canvas.text(16.0, 590.0, "味方", color=cream)
  gauge(
    canvas,
    17.0,
    612.0,
    182.0,
    12.0,
    battle.strength(Ours).to_double() / 100.0,
    0x7ddc5c,
  )
  canvas.text(16.0, 638.0, "敵", color=cream)
  gauge(
    canvas,
    17.0,
    660.0,
    182.0,
    12.0,
    battle.strength(Theirs).to_double() / 100.0,
    0xf0705a,
  )
  canvas.text(
    16.0,
    688.0,
    "経過 \{@kit.clock(battle.tick / 60)}",
    color=straw,
  )
  let ours = battle.fighters.filter(fighter => {
    fighter.side == Ours && !fighter.summoned
  })
  let most = ours.fold(init=1, (most, fighter) => most.max(fighter.dealt))
  for i, fighter in ours {
    if i >= 10 {
      break
    }
    let x = 214.0 + (i % 5).to_double() * 159.0
    let y = 586.0 + (i / 5).to_double() * 64.0
    canvas.rect(x, y, 154.0, 60.0, dark_wood)
    canvas.rect(
      x + 2.0,
      y + 2.0,
      150.0,
      56.0,
      if fighter.alive() {
        0xe9dcb8
      } else {
        0x9b8a72
      },
    )
    bust(
      canvas,
      fighter.kind,
      x + 4.0,
      y + 3.0,
      50.0,
      54.0,
      tint=if fighter.alive() { 0xffffff } else { 0x8f8478 },
    )
    canvas.text(x + 58.0, y + 5.0, name_of(fighter), color=bark)
    gauge(
      canvas,
      x + 59.0,
      y + 25.0,
      86.0,
      7.0,
      fighter.dealt.to_double() / most.to_double(),
      0xe0963a,
    )
    canvas.text(x + 58.0, y + 38.0, "与\{fighter.dealt}", color=twig)
    canvas.area("fighter_\{fighter.id}", x, y, 154.0, 60.0) |> ignore
  }
  knob(
    canvas,
    "speed",
    side_x,
    586.0,
    side_w,
    46.0,
    "速さ ×\{self.speed}  [S]",
    hotkey=Char('S'),
  )
  knob(
    canvas,
    "inspire",
    side_x,
    640.0,
    side_w,
    72.0,
    "ひらめきを使う (\{run.inspiration})\n次の攻撃が有利  [Space]",
    enabled=run.inspiration > 0 && battle.outcome is None,
    hotkey=Space,
    color=0xa66a1e,
  )
}

///|
/// What the battle brought, over the board.
fn draw_result(
  canvas : @kit.Canvas,
  run : @sim.Run,
  battle : @sim.Battle,
  outcome : @sim.Outcome,
) -> Unit {
  guard run.report is Some(report) else { return }
  canvas.modal(alpha=0.35)
  let won = outcome == Won
  let (x, y) = (370.0, 170.0)
  let w = 480.0
  page(canvas, x, y, w, 330.0)
  let middle = x + w / 2.0
  canvas.text(
    middle,
    y + 22.0,
    if won {
      "勝利"
    } else {
      "敗北"
    },
    size=3.0,
    align=Center,
    color=if won { leaf } else { berry },
  )
  canvas.text(middle, y + 80.0, report.encounter, align=Center, color=twig)
  let mut top = y + 110.0
  let line = (index : Int32, name : String, value : String, color : Int32) => {
    icon(canvas, index, x + 90.0, top - 5.0, 26.0)
    canvas.text(x + 126.0, top, name, color=bark)
    canvas.text(x + w - 90.0, top, value, align=Right, color~)
    top += 28.0
  }
  line(gold_icon, "戦いの手当", "+\{report.wage}", bark)
  if report.interest > 0 {
    line(gold_icon, "利子", "+\{report.interest}", bark)
  }
  if report.bonus > 0 {
    line(gold_icon, "勝利の祝い金", "+\{report.bonus}", bark)
  }
  if report.lost_fate > 0 {
    line(fate_icon, "失った命運", "-\{report.lost_fate}", berry)
  }
  if battle.timed_out {
    canvas.text(
      middle,
      top + 2.0,
      "時間切れのため、敗北になりました。",
      align=Center,
      color=berry,
    )
  } else if !won && run.stage is Prepare(_) {
    canvas.text(
      middle,
      top + 2.0,
      "階の主とは、勝つまで戦います。",
      align=Center,
      color=berry,
    )
  }
  // Whoever did the most.
  let ours = battle.fighters.filter(fighter => fighter.side == Ours)
  ours.sort_by((a, b) => b.dealt - a.dealt)
  if ours is [best, ..] && best.dealt > 0 {
    canvas.rect(x + 70.0, y + 206.0, w - 140.0, 52.0, paper_shade)
    bust(canvas, best.kind, x + 78.0, y + 208.0, 48.0, 48.0)
    canvas.text(x + 136.0, y + 214.0, "いちばんの働き", color=twig)
    canvas.text(x + 136.0, y + 234.0, name_of(best), color=bark)
    canvas.text(
      x + w - 84.0,
      y + 234.0,
      "与えたダメージ \{best.dealt}",
      align=Right,
      color=bark,
    )
  }
  knob(
    canvas,
    "proceed",
    middle - 110.0,
    y + 268.0,
    220.0,
    44.0,
    "次へ  [Enter]",
    hotkey=Enter,
    color=leaf,
  )
}
