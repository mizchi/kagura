///|
/// Where a side stands, and hits on it land.
fn portrait(side : @sim.Side) -> (Double, Double) {
  match side {
    Mine => (404.0, 176.0)
    Theirs => (556.0, 176.0)
  }
}

///|
fn slot_center(
  duel : @sim.Duel,
  side : @sim.Side,
  index : Int32,
) -> (Double, Double) {
  let board = match side {
    Mine => my_board
    Theirs => foe_board
  }
  piece_center(duel.fighter(side).slots[index].piece, board)
}

///|
fn PackDuel::draw_fight(
  self : PackDuel,
  canvas : @kit.Canvas,
  duel : @sim.Duel,
) -> Unit {
  let rival = self.run.ladder[self.fought()]
  let who = face(rival.id)
  self.fx.shaken(canvas, () => {
    canvas.panel(8.0, 40.0, 304.0, 338.0)
    canvas.panel(320.0, 40.0, 320.0, 338.0, fill=0x202a3f)
    canvas.panel(648.0, 40.0, 304.0, 338.0)
    canvas.text(20.0, 47.0, "あなたの袋")
    canvas.text(660.0, 47.0, "\{who.name}の袋")
    draw_fighter_pack(canvas, self.run.bag, my_board, duel.mine)
    draw_fighter_pack(canvas, rival.bag, foe_board, duel.theirs)
    draw_arena(canvas, duel, who)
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
  draw_lane(canvas, duel)
  self.fx.draw(canvas)
}

///|
fn draw_fighter_pack(
  canvas : @kit.Canvas,
  bag : @sim.Bag,
  board : @kit.Board,
  fighter : @sim.Fighter,
) -> Unit {
  draw_cloth(canvas, bag, board)
  draw_pack(canvas, bag, { ..plain(board), fighter: Some(fighter), })
  draw_health(canvas, board.x, fighter)
}

///|
/// The two of them facing each other.
fn draw_arena(canvas : @kit.Canvas, duel : @sim.Duel, rival : Face) -> Unit {
  canvas.rect(322.0, 214.0, 316.0, 46.0, 0x2d3b34)
  let sway = if canvas.tick / 16 % 2 == 0 { 0.0 } else { -2.0 }
  let (mx, my) = portrait(Mine)
  let (tx, ty) = portrait(Theirs)
  if duel.mine.braced > 0 {
    canvas.circle(mx, my, 50.0, @kit.sky, alpha=0.25)
    canvas.ring(mx, my, 50.0, @kit.sky, width=5.0)
  }
  canvas.tile((30, 9), mx - 40.0, my - 40.0 + sway, 0xf4e3c0, size=5.0)
  let struck = duel.theirs.stopped > 0
  canvas.tile(
    rival.icon,
    tx - 40.0,
    ty - 40.0 - (if struck { 0.0 } else { sway }),
    if struck {
      @kit.dim
    } else {
      rival.color
    },
    size=5.0,
    flip=true,
  )
  if struck {
    canvas.text(tx, ty + 46.0, "よろけ中", align=Center, color=@kit.gold)
  }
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
  self.shots.each((shot, age) => {
    let at = (share : Double) => {
      let share = share.max(0.0).min(1.0)
      (
        shot.from.0 + (shot.to.0 - shot.from.0) * share,
        shot.from.1 + (shot.to.1 - shot.from.1) * share,
      )
    }
    let (x0, y0) = at(age - 0.25)
    let (x1, y1) = at(age + 0.1)
    canvas.line(x0, y0, x1, y1, shot.color, width=4.0)
  })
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
}

///|
/// Steps before a big attack at which it enters the lane.
let lane_ticks : Double = 270.0

///|
/// The part of the lane the big attacks cross.
let lane : (Double, Double, Double, Double) = (130.0, 414.0, 806.0, 52.0)

///|
/// The rival's big attacks slide toward the zone where a brace stops them.
fn draw_lane(canvas : @kit.Canvas, duel : @sim.Duel) -> Unit {
  let (x, y, w, h) = lane
  canvas.panel(8.0, 384.0, 944.0, 96.0)
  canvas.text(20.0, 390.0, "大技の予告", color=@kit.dim)
  canvas.text(x + 6.0, 390.0, "ここで構える", color=@kit.good)
  canvas.rect(x, y, w, h, 0x10151f)
  let zone = @sim.brace_ticks.to_double() / lane_ticks * w
  let color = if duel.mine.braced > 0 { @kit.sky } else { @kit.good }
  canvas.rect(x, y, zone, h, color, alpha=0.35)
  canvas.frame(x, y, zone, h, color)
  // A rival with two big attacks gets a row for each, so that they can cross.
  let slots = duel.theirs.slots.filter(slot => slot.piece.kind.mighty())
  let height = h / slots.length().max(1).to_double()
  let mut shown = false
  for row, slot in slots {
    let left = (slot.power.period - slot.progress + duel.theirs.stopped).to_double()
    if left <= lane_ticks {
      shown = true
      let at = x + left / lane_ticks * w
      draw_threat(canvas, slot, at, y + row.to_double() * height, height)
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

///|
/// One big attack on the lane, and what it will do.
fn draw_threat(
  canvas : @kit.Canvas,
  slot : @sim.Slot,
  x : Double,
  y : Double,
  height : Double,
) -> Unit {
  let size = if height < lane.3 { 1.0 } else { 2.0 }
  let side = size * 16.0 + 8.0
  let top = y + (height - side) / 2.0
  canvas.rect(x - 1.0, y, 3.0, height, @kit.bad)
  canvas.rect(x + 2.0, top, side, side, 0x4a2028)
  canvas.tile(kind_icon(slot.piece.kind), x + 6.0, top + 4.0, @kit.bad, size~)
  let cost = match slot.piece.kind {
    Hammer => "\{slot.power.damage}ダメージ"
    Cauldron => "毒 毎秒\{slot.power.venom}"
    _ => "\{seconds(slot.power.snare)}秒停止"
  }
  let left = x + side + 8.0
  if left + @kit.text_width(cost) < lane.0 + lane.2 {
    canvas.text(left, y + height / 2.0 - 8.0, cost, color=0xffb3b3)
  }
}
