///|
/// Where hits on a side land.
fn portrait(theirs : Bool) -> (Double, Double) {
  if theirs {
    (556.0, 176.0)
  } else {
    (404.0, 176.0)
  }
}

///|
fn PackDuel::slot_center(
  self : PackDuel,
  duel : @sim.Duel,
  side : @sim.Side,
  index : Int32,
) -> (Double, Double) {
  ignore(self)
  match side {
    Mine => piece_center(duel.mine.slots[index].piece, my_bag_x)
    Theirs => piece_center(duel.theirs.slots[index].piece, foe_bag_x)
  }
}

///|
fn PackDuel::draw_fight(
  self : PackDuel,
  canvas : @kit.Canvas,
  duel : @sim.Duel,
) -> Unit {
  let rival = self.run.ladder[self.fought()]
  let { name, icon, color, .. } = face(rival.id)
  self.fx.shaken(canvas, () => {
    canvas.panel(8.0, 40.0, 304.0, 338.0)
    canvas.panel(320.0, 40.0, 320.0, 338.0, fill=0x202a3f)
    canvas.panel(648.0, 40.0, 304.0, 338.0)
    canvas.text(20.0, 47.0, "あなたの袋")
    canvas.text(660.0, 47.0, "\{name}の袋")
    for
      side in [
        (self.run.bag, my_bag_x, duel.mine),
        (rival.bag, foe_bag_x, duel.theirs),
      ] {
      let (bag, bag_x, fighter) = side
      draw_cloth(canvas, bag, bag_x)
      draw_pack(canvas, bag, {
        bag_x,
        focus: -1,
        before: None,
        faded: -1,
        fighter: Some(fighter),
      })
      draw_health(canvas, bag_x, fighter)
    }
    // The ground they stand on.
    canvas.rect(322.0, 214.0, 316.0, 46.0, 0x2d3b34)
    let sway = if canvas.tick / 16 % 2 == 0 { 0.0 } else { -2.0 }
    let (mx, my) = portrait(false)
    let (tx, ty) = portrait(true)
    if duel.mine.braced > 0 {
      canvas.circle(mx, my, 50.0, @kit.sky, alpha=0.25)
      canvas.ring(mx, my, 50.0, @kit.sky, width=5.0)
    }
    canvas.tile((30, 9), mx - 40.0, my - 40.0 + sway, 0xf4e3c0, size=5.0)
    let struck = duel.theirs.stopped > 0
    canvas.tile(
      icon,
      tx - 40.0,
      ty - 40.0 - (if struck { 0.0 } else { sway }),
      if struck {
        @kit.dim
      } else {
        color
      },
      size=5.0,
      flip=true,
    )
    if struck {
      canvas.text(tx, ty + 46.0, "よろけ中", align=Center, color=@kit.gold)
    }
    self.draw_shots(canvas)
  })
  canvas.text(
    480.0,
    50.0,
    "\{seconds(duel.clock)}秒",
    align=Center,
    color=if duel.clock > @sim.tired_from { @kit.bad } else { @kit.dim },
  )
  self.draw_brace(canvas, duel)
  self.draw_lane(canvas, duel)
  self.fx.draw(canvas)
}

///|
/// Ladder step of the fight on screen: a win has already moved the ladder on.
fn PackDuel::fought(self : PackDuel) -> Int32 {
  let run = self.run
  if run.duel is Some(duel) &&
    duel.winner is Some(Mine) &&
    run.phase is (Settled | Champion) {
    run.wins - 1
  } else {
    run.wins
  }
}

///|
fn draw_health(
  canvas : @kit.Canvas,
  x : Double,
  fighter : @sim.Fighter,
) -> Unit {
  let ratio = fighter.hp.to_double() / fighter.max_hp.to_double()
  canvas.bar(
    x,
    306.0,
    280.0,
    22.0,
    ratio,
    if ratio < 0.3 {
      0xb5443f
    } else {
      0x3f8a52
    },
  )
  canvas.text(
    x + 140.0,
    309.0,
    "体力 \{fighter.hp.max(0)} / \{fighter.max_hp}",
    align=Center,
  )
  canvas.bar(
    x,
    331.0,
    280.0,
    8.0,
    fighter.shield.to_double() * 2.0 / fighter.max_hp.to_double(),
    @kit.sky,
  )
  canvas.text(x, 345.0, "盾 \{fighter.shield}", color=@kit.sky)
  if fighter.venom_due() > 0 {
    canvas.text(
      x + 100.0,
      345.0,
      "毒 毎秒\{fighter.venom_due()}",
      color=effect_color(Venom),
    )
  }
  if fighter.stopped > 0 {
    canvas.text(
      x + 280.0,
      345.0,
      "道具が停止",
      align=Right,
      color=@kit.orange,
    )
  }
}

///|
fn PackDuel::draw_shots(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  for shot in self.shots {
    let age = shot.age.to_double() / shot_life.to_double()
    let at = (from : Double, to : Double, share : Double) => {
      from + (to - from) * share.max(0.0).min(1.0)
    }
    canvas.line(
      at(shot.from.0, shot.to.0, age - 0.25),
      at(shot.from.1, shot.to.1, age - 0.25),
      at(shot.from.0, shot.to.0, age + 0.1),
      at(shot.from.1, shot.to.1, age + 0.1),
      shot.color,
      width=4.0,
    )
  }
}

///|
fn PackDuel::draw_brace(
  self : PackDuel,
  canvas : @kit.Canvas,
  duel : @sim.Duel,
) -> Unit {
  let me = duel.mine
  let now = duel.threat() is Some((left, _)) && left <= @sim.brace_ticks
  let label = if me.braced > 0 {
    "構えています"
  } else if me.braces == 0 {
    "構えは使い切りました"
  } else if now {
    "いま! 構える [Space]\n残り \{me.braces}回"
  } else {
    "構える [Space]\n残り \{me.braces}回"
  }
  canvas.button(
    "brace",
    330.0,
    268.0,
    300.0,
    62.0,
    label,
    enabled=me.braces > 0 && me.braced == 0 && duel.winner is None,
    selected=now && me.braces > 0 && me.braced == 0,
    hotkey=Space,
    color=if now { 0xb06a1e } else { 0x2f6a8f },
  )
  |> ignore
  canvas.button(
    "speed",
    330.0,
    340.0,
    300.0,
    30.0,
    if self.fast {
      "早送り中(大技の前は等速) [F]"
    } else {
      "早送り [F]"
    },
    selected=self.fast,
    hotkey=Char('F'),
  )
  |> ignore
}

///|
/// The rival's big attacks slide toward the zone where a brace stops them.
fn PackDuel::draw_lane(
  self : PackDuel,
  canvas : @kit.Canvas,
  duel : @sim.Duel,
) -> Unit {
  ignore(self)
  let ahead = 270.0
  let (x, w) = (130.0, 806.0)
  let y = 414.0
  canvas.panel(8.0, 384.0, 944.0, 96.0)
  canvas.text(20.0, 390.0, "大技の予告", color=@kit.dim)
  canvas.text(x + 6.0, 390.0, "ここで構える", color=@kit.good)
  canvas.rect(x, y, w, 52.0, 0x10151f)
  let zone = @sim.brace_ticks.to_double() / ahead * w
  let live = duel.mine.braced > 0
  canvas.rect(
    x,
    y,
    zone,
    52.0,
    if live {
      @kit.sky
    } else {
      @kit.good
    },
    alpha=0.35,
  )
  canvas.frame(x, y, zone, 52.0, if live { @kit.sky } else { @kit.good })
  // A rival with two big attacks gets a row for each, so that they can cross.
  let slots = duel.theirs.slots.filter(slot => slot.piece.kind.mighty())
  let height = 52.0 / slots.length().max(1).to_double()
  let size = if slots.length() > 1 { 1.0 } else { 2.0 }
  let mut shown = false
  for row, slot in slots {
    let left = (slot.power.period - slot.progress + duel.theirs.stopped).to_double()
    if left > ahead {
      continue
    }
    shown = true
    let at = x + left / ahead * w
    let top = y + row.to_double() * height
    let side = size * 16.0 + 8.0
    canvas.rect(at - 1.0, top, 3.0, height, @kit.bad)
    canvas.rect(at + 2.0, top + (height - side) / 2.0, side, side, 0x4a2028)
    canvas.tile(
      kind_icon(slot.piece.kind),
      at + 6.0,
      top + (height - side) / 2.0 + 4.0,
      @kit.bad,
      size~,
    )
    let cost = match slot.piece.kind {
      Hammer => "\{slot.power.damage}ダメージ"
      Cauldron => "毒 毎秒\{slot.power.venom}"
      _ => "\{seconds(slot.power.snare)}秒停止"
    }
    let text = at + side + 8.0
    if text + @kit.text_width(cost) < x + w {
      canvas.text(text, top + height / 2.0 - 8.0, cost, color=0xffb3b3)
    }
  }
  if !shown {
    canvas.text(
      x + w - 12.0,
      y + 18.0,
      "大技はまだ来ません",
      align=Right,
      color=@kit.dim,
    )
  }
}
