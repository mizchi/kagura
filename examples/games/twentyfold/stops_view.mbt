///|
/// The picture, the name and a few words for something handed over.
fn prize_face(prize : @sim.Prize) -> (Int32, String, String) {
  match prize {
    Gold(_) => (gold_icon, prize.text(), "酒場や行商で使います。")
    Xp(_) =>
      (xp_icon, prize.text(), "隊の格が上がりやすくなります。")
    Fate(_) =>
      (
        fate_icon,
        prize.text(),
        "戦いに負けた時の備えになります。",
      )
    Inspiration(_) =>
      (die_icon, prize.text(), "d20を2回振り、良い方を取れます。")
    Heart(_) =>
      (
        relic_icon(@sim.dragon_heart),
        prize.text(),
        "旅の終わりまで続きます。",
      )
    Item(item) => (item, @sim.items[item].name, @sim.items[item].text)
    Relic(relic) =>
      (relic_icon(relic), @sim.relics[relic].name, @sim.relics[relic].text)
    Recruit(kind, _) =>
      (
        gold_icon,
        @sim.roster[kind].name,
        "\{@sim.roster[kind].title}。" +
        @sim.roster[kind].traits.map(one => one.name()).join("・"),
      )
    AnyRune | AnyItem | AnyRelic | AnyHero(_) => (die_icon, prize.text(), "")
  }
}

///|
/// A card that can be taken: its picture, name and words.
fn draw_offer(
  canvas : @kit.Canvas,
  id : String,
  prize : @sim.Prize,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  price~ : Int32 = -1,
  enabled~ : Bool = true,
) -> Unit {
  let (index, name, text) = prize_face(prize)
  let lit = canvas.area(id, x, y, w, h, enabled~) && enabled
  page(
    canvas,
    x,
    y,
    w,
    h,
    edge=if lit { honey } else { paper_line },
    fill=if enabled { paper } else { 0xcdbd9b },
  )
  let middle = x + w / 2.0
  let compact = h < 200.0
  let size = if compact { 52.0 } else { 84.0 }
  canvas.circle(middle, y + 18.0 + size / 2.0, size * 0.58, paper_shade)
  match prize {
    Recruit(kind, _) =>
      bust(canvas, kind, middle - size / 2.0, y + 14.0, size, size)
    _ =>
      icon(
        canvas,
        index,
        middle - size / 2.0,
        y + 18.0,
        size,
        tint=if index == die_icon { 0xd08a1e } else { 0xffffff },
      )
  }
  let top = y + size + 32.0
  canvas.text(
    middle,
    top,
    name,
    align=Center,
    color=if enabled { berry } else { twig },
  )
  let lines = @kit.wrap(text, w - 32.0)
  canvas.text(x + 16.0, top + 22.0, lines.join("\n"), color=bark)
  if price >= 0 {
    icon(canvas, gold_icon, middle - 34.0, y + h - 34.0, 26.0)
    canvas.text(
      middle + 2.0,
      y + h - 28.0,
      "\{price}金",
      color=if enabled { bark } else { berry },
    )
  }
}

///|
/// The party in a row, for the places where nobody fights.
fn draw_party(
  canvas : @kit.Canvas,
  run : @sim.Run,
  frame : Int32,
  x : Double,
  y : Double,
  step : Double,
) -> Unit {
  let order = run.party.copy()
  order.sort_by((a, b) => (b.cell >= 0).to_int() - (a.cell >= 0).to_int())
  let count = order.length()
  let step = step.min(820.0 / count.max(1).to_double())
  let first = x - step * (count - 1).to_double() / 2.0
  for i, hero in order {
    let at = first + step * i.to_double()
    let y = y + (i % 2).to_double() * 10.0
    shadow(canvas, at, y, 52.0)
    stand(canvas, idle_places[hero.kind], at, y, look={
      ..plain,
      scale: 0.6,
      tall: breath(frame, hero.id),
      left: at > x,
    })
    if hero.stars > 1 {
      stars(
        canvas,
        at,
        y - figure_height(hero.kind, 0.6) - 8.0,
        hero.stars,
        radius=5.5,
      )
    }
  }
}

///|
fn title_plate(canvas : @kit.Canvas, title : String, text : String) -> Unit {
  let lines = @kit.wrap(text, 660.0)
  let h = 62.0 + lines.length().to_double() * 18.0
  page(canvas, 290.0, 58.0, 700.0, h)
  canvas.text(640.0, 72.0, title, align=Center, size=2.0, color=berry)
  canvas.text(640.0, 110.0, lines.join("\n"), align=Center, color=bark)
}

///|
fn Twentyfold::draw_spoils(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) && run.stage is Spoils(queue) else { return }
  ground(canvas, grounds[floor_of(run)])
  draw_party(canvas, run, self.frame, 640.0, 640.0, 92.0)
  draw_top(canvas, run)
  if queue is [front, ..] {
    let left = queue.length() - 1
    title_plate(
      canvas,
      front.title,
      "\{front.picks}つ選んで受け取ります。" +
      (if left > 0 { "このあと、もう1組あります。" } else { "" }),
    )
    let count = front.offers.length()
    let w = 236.0
    let gap = 20.0
    let total = w * count.to_double() + gap * (count - 1).to_double()
    for i, prize in front.offers {
      draw_offer(
        canvas,
        "offer_\{i}",
        prize,
        640.0 - total / 2.0 + i.to_double() * (w + gap),
        176.0,
        w,
        250.0,
      )
    }
    knob(canvas, "skip", 550.0, 446.0, 180.0, 36.0, "受け取らない")
  }
  self.fx.draw(canvas)
  explain_top(canvas, run, self.hover)
}

///|
fn Twentyfold::draw_merchant(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) && run.stage is Trade(wares) else { return }
  ground(canvas, grounds[floor_of(run)])
  canvas.rect(0.0, 0.0, screen_w, screen_h, 0x1a0f08, alpha=0.25)
  shadow(canvas, 178.0, 560.0, 170.0)
  stand(canvas, folk_places[1], 178.0, 560.0, look={
    ..plain,
    scale: 1.5,
    tall: breath(self.frame, 3),
  })
  page(canvas, 40.0, 120.0, 280.0, 122.0)
  canvas.text(56.0, 134.0, "行商のネコ", color=berry)
  canvas.paragraph(
    56.0,
    158.0,
    248.0,
    "いらっしゃい。迷宮の底まで歩いてきた品だよ。金と引きかえなら、どれでもお好きに。",
    color=bark,
  )
  |> ignore
  for i, ware in wares {
    draw_offer(
      canvas,
      "ware_\{i}",
      ware.prize,
      350.0 + (i % 4).to_double() * 226.0,
      76.0 + (i / 4).to_double() * 276.0,
      214.0,
      264.0,
      price=ware.price,
      enabled=run.gold >= ware.price,
    )
  }
  draw_top(canvas, run)
  knob(
    canvas,
    "next",
    690.0,
    646.0,
    220.0,
    46.0,
    "先へ進む  [Enter]",
    hotkey=Enter,
    color=leaf,
  )
  self.fx.draw(canvas)
  explain_top(canvas, run, self.hover)
}

///|
fn Twentyfold::draw_camp(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) && run.stage is Camp else { return }
  ground(canvas, grounds[floor_of(run)])
  // Night around the fire.
  canvas.rect(0.0, 0.0, screen_w, screen_h, 0x1a1030, alpha=0.5)
  let flicker = @math.sin(self.frame.to_double() * 0.21) * 6.0 +
    @math.sin(self.frame.to_double() * 0.37) * 4.0
  for i in 0..<6 {
    canvas.circle(
      640.0,
      560.0,
      330.0 - i.to_double() * 50.0 + flicker,
      0xffa040,
      alpha=0.07,
    )
  }
  draw_party(canvas, run, self.frame, 640.0, 580.0, 112.0)
  icon(canvas, place_icon(Camp), 588.0, 590.0, 104.0, tint=0x2e1c13)
  icon(
    canvas,
    place_icon(Camp),
    592.0,
    592.0 - flicker * 0.3,
    96.0,
    tint=0xffb04a,
  )
  draw_top(canvas, run)
  title_plate(
    canvas, "焚き火", "今夜はここで眠ります。寝る前にすることを1つ選びます。",
  )
  for i, evening in run.evenings() {
    let (name, text, prize) = evening
    let x = 262.0 + i.to_double() * 256.0
    let (index, _, _) = prize_face(prize)
    let lit = canvas.area("evening_\{i}", x, 176.0, 244.0, 236.0)
    page(
      canvas,
      x,
      176.0,
      244.0,
      236.0,
      edge=if lit { honey } else { paper_line },
    )
    canvas.circle(x + 122.0, 236.0, 46.0, paper_shade)
    icon(
      canvas,
      index,
      x + 82.0,
      196.0,
      80.0,
      tint=if index == die_icon { 0xd08a1e } else { 0xffffff },
    )
    canvas.text(x + 122.0, 292.0, name, align=Center, size=2.0, color=berry)
    canvas.text(
      x + 122.0,
      334.0,
      @kit.wrap(text, 212.0).join("\n"),
      align=Center,
      color=bark,
    )
    canvas.text(x + 122.0, 380.0, prize.text(), align=Center, color=leaf)
  }
  explain_top(canvas, run, self.hover)
}

///|
/// Percent of rolls that succeed.
fn chance(bonus : Int32, against : Int32, inspired : Bool) -> Int32 {
  let mut good = 0
  for face in 2..<=20 {
    if face == 20 || face + bonus >= against {
      good += 1
    }
  }
  let bad = 20 - good
  if inspired {
    100 - bad * bad / 4
  } else {
    good * 5
  }
}

///|
fn Twentyfold::draw_event(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) else { return }
  let index = match run.stage {
    Happen(index) => index
    Told(tale) => tale.happening
    _ => return
  }
  let story = @sim.happenings[index]
  ground(canvas, grounds[floor_of(run)])
  canvas.rect(0.0, 0.0, screen_w, screen_h, 0x1a0f08, alpha=0.45)
  page(canvas, 130.0, 70.0, 1020.0, 600.0)
  // The picture on the left page.
  canvas.rect(158.0, 98.0, 420.0, 470.0, dark_wood)
  canvas.image(
    story_pictures,
    (
      (index % 4).to_double() * 256.0 + 3.0,
      (index / 4).to_double() * 286.0 + 3.0,
      250.0,
      280.0,
    ),
    161.0,
    101.0,
    414.0,
    464.0,
  )
  canvas.text(610.0, 96.0, story.name, size=2.0, color=berry)
  let used = canvas.paragraph(610.0, 140.0, 508.0, story.text, color=bark)
  let top = 156.0 + used
  match run.stage {
    Happen(_) => self.draw_choices(canvas, run, story, top)
    Told(tale) => self.draw_tale(canvas, run, story, tale, top)
    _ => ()
  }
  draw_top(canvas, run)
  self.fx.draw(canvas)
  explain_top(canvas, run, self.hover)
}

///|
fn Twentyfold::draw_choices(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
  story : @sim.Happening,
  top : Double,
) -> Unit {
  for i, choice in story.choices {
    let y = top + i.to_double() * 92.0
    let can = run.affords(choice)
    knob(
      canvas,
      "choice_\{i}",
      606.0,
      y,
      516.0,
      84.0,
      "",
      enabled=can,
      color=0x7a4d2a,
    )
    canvas.text(
      626.0,
      y + 12.0,
      choice.label,
      color=if can { cream } else { 0x5e4f3d },
    )
    if !choice.toll.is_empty() {
      canvas.text(
        1104.0,
        y + 12.0,
        choice.toll.map(prize => prize.text()).join(" "),
        align=Right,
        color=if can { 0xffb3a0 } else { berry },
      )
    }
    match choice.check {
      Some((ability, against)) => {
        let bonus = run.knack(ability)
        let percent = chance(bonus, against, self.inspired)
        icon(canvas, die_icon, 624.0, y + 40.0, 28.0, tint=honey)
        canvas.text(
          660.0,
          y + 46.0,
          "\{ability.name()}判定 目標\{against}  隊の得意+\{bonus}",
          color=straw,
        )
        canvas.text(
          1104.0,
          y + 46.0,
          "成功 \{percent}%",
          align=Right,
          color=if percent >= 60 {
            mint
          } else if percent >= 40 {
            honey
          } else {
            0xffb3a0
          },
        )
      }
      None =>
        canvas.text(
          626.0,
          y + 46.0,
          if choice.good.is_empty() {
            "何も起こりません"
          } else {
            choice.good.map(prize => prize.text()).join("  ")
          },
          color=straw,
        )
    }
  }
  knob(
    canvas,
    "inspired",
    158.0,
    586.0,
    420.0,
    56.0,
    if self.inspired {
      "ひらめきを使う: d20を2回振ります"
    } else {
      "ひらめきを使わない (残り\{run.inspiration})"
    },
    enabled=run.inspiration > 0,
    selected=self.inspired,
    color=0xa66a1e,
  )
}

///|
fn Twentyfold::draw_tale(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
  story : @sim.Happening,
  tale : @sim.Tale,
  top : Double,
) -> Unit {
  let choice = story.choices[tale.choice]
  let ticks = throw_ticks(tale)
  canvas.text(610.0, top, "「\{choice.label}」", color=sea)
  let mut y = top + 34.0
  if tale.roll is Some(roll) {
    let rolling = self.since < ticks
    let progress = self.since.to_double() / ticks.max(1).to_double()
    let slow = 1.0 - progress.min(1.0)
    let hop = @math.sin(progress.min(1.0) * @math.PI * 3.0).abs() * 46.0 * slow
    let face = if rolling {
      // A different face every few frames, always the same ones for a throw.
      ((self.since / 4 * 7 + roll.die) % 20 + 1).to_string()
    } else {
      roll.die.to_string()
    }
    die(
      canvas,
      686.0,
      y + 66.0 - hop,
      58.0,
      face,
      turn=slow * slow * 14.0,
      color=if rolling {
        0xe9b949
      } else if tale.success {
        0xf6cf5e
      } else {
        0xd5a08a
      },
    )
    if !rolling {
      let shown = if roll.spare > 0 {
        "d20 \{roll.die} (もう1つは\{roll.spare})"
      } else {
        "d20 \{roll.die}"
      }
      canvas.text(770.0, y + 20.0, shown, color=bark)
      canvas.text(
        770.0,
        y + 42.0,
        "隊の得意 +\{roll.bonus}  合計 \{roll.total()}  目標 \{roll.against}",
        color=bark,
      )
      canvas.text(
        770.0,
        y + 68.0,
        if roll.critical {
          "大成功"
        } else if tale.success {
          "成功"
        } else if roll.die == 1 {
          "大失敗"
        } else {
          "失敗"
        },
        size=2.0,
        color=if tale.success { leaf } else { berry },
      )
    }
    y += 144.0
  }
  if self.since < ticks {
    return
  }
  let text = if tale.success { choice.good_text } else { choice.bad_text }
  y += canvas.paragraph(610.0, y, 508.0, text, color=bark) + 12.0
  for prize in tale.gains {
    let (index, _, _) = prize_face(prize)
    match prize {
      Recruit(kind, _) => bust(canvas, kind, 612.0, y - 8.0, 32.0, 32.0)
      _ =>
        icon(
          canvas,
          index,
          612.0,
          y - 8.0,
          32.0,
          tint=if index == die_icon { 0xd08a1e } else { 0xffffff },
        )
    }
    canvas.text(656.0, y, prize.text(), color=leaf)
    y += 34.0
  }
  ignore(run)
  knob(
    canvas,
    "next",
    754.0,
    606.0,
    220.0,
    46.0,
    "次へ  [Enter]",
    hotkey=Enter,
    color=leaf,
  )
}
