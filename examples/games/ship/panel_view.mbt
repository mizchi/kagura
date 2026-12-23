///|
let panel_y : Double = 340.0

///|
let panel_h : Double = 146.0

///|
fn ShipGame::draw_panels(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  canvas.rect(0.0, panel_y - 4.0, 960.0, 210.0, @kit.night)
  canvas.panel(8.0, panel_y, 226.0, panel_h)
  if self.knows_power() {
    draw_power(canvas, battle.ship)
  } else {
    draw_aims(canvas, battle)
  }
  for i in 0..<@sim.max_guns {
    let x = 240.0 + i.to_double() * 105.0
    if i < battle.ship.guns.length() {
      draw_gun(canvas, battle, i, x)
    } else {
      canvas.frame(x, panel_y, 100.0, panel_h, 0x2a3348)
    }
  }
  draw_trigger(canvas, battle)
  self.draw_time(canvas, battle)
}

///|
/// Until there is power to share, the same place reminds what each target does.
fn draw_aims(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  canvas.text(18.0, panel_y + 8.0, "狙う部屋と効果", color=@kit.dim)
  for i, room in battle.foe.rooms {
    let y = panel_y + 32.0 + i.to_double() * 36.0
    let effect = match room.part {
      Guns => "敵の装填が遅れる"
      Magazine => "船体が2減る"
      Shield => "盾が1枚減る"
      _ => "よけなくなる"
    }
    canvas.tile(part_icon(room.part), 16.0, y, part_color(room.part))
    canvas.text(
      54.0,
      y,
      part_name(room.part),
      color=if battle.target == Some(room.part) { @kit.gold } else { @kit.ink },
    )
    canvas.text(54.0, y + 17.0, effect, color=0xc5d0ea)
  }
}

///|
fn power_label(part : @sim.Part) -> String {
  match part {
    Guns => "砲"
    Shield => "盾"
    Engine => "機関"
    _ => "修理"
  }
}

///|
fn draw_power(canvas : @kit.Canvas, ship : @sim.Ship) -> Unit {
  let spare = ship.spare()
  canvas.text(18.0, panel_y + 6.0, "動力", color=@kit.dim)
  canvas.text(
    224.0,
    panel_y + 6.0,
    "余り \{spare} / \{ship.reactor}",
    align=Right,
    color=if spare > 0 { @kit.gold } else { @kit.dim },
  )
  for i, part in @sim.powered {
    let room = ship.room(part)
    let x = 13.0 + i.to_double() * 55.0
    canvas.button(
      plus_id(part),
      x,
      panel_y + 26.0,
      50.0,
      25.0,
      "+ " + "QWER"[i:i + 1].to_owned(),
      hotkey=Char("QWER"[i].unsafe_to_char()),
      color=if ship.power_problem(part) == "" { 0x3c7a4e } else { 0x2a3348 },
    )
    |> ignore
    let h = (46.0 / room.level.to_double()).min(12.0)
    for k in 0..<room.level {
      let y = panel_y + 103.0 - (k + 1).to_double() * h
      let broken = k < room.damage
      let lit = k < room.power
      let color = if broken {
        if lit {
          @kit.bad
        } else {
          0x6a2c33
        }
      } else if lit {
        part_color(part)
      } else {
        0x333d57
      }
      canvas.rect(x + 9.0, y, 32.0, h - 2.0, color)
    }
    canvas.text(
      x + 25.0,
      panel_y + 103.0,
      power_label(part),
      align=Center,
      color=part_color(part),
    )
    canvas.button(
      minus_id(part),
      x,
      panel_y + 119.0,
      50.0,
      23.0,
      "- " + "ASDF"[i:i + 1].to_owned(),
      hotkey=Char("ASDF"[i].unsafe_to_char()),
      color=0x3a4666,
    )
    |> ignore
  }
}

///|
fn draw_gun(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  index : Int32,
  x : Double,
) -> Unit {
  let ship = battle.ship
  let gun = ship.guns[index]
  let stats = gun.kind.stats()
  let fed = ship.gun_fed(index)
  let ready = fed && gun.ready()
  let y = panel_y
  canvas.button(
    gun_id(index),
    x,
    y,
    100.0,
    panel_h - 3.0,
    "",
    selected=ready,
    hotkey=Char("1234"[index].unsafe_to_char()),
    color=if ready { 0x4a4a35 } else { 0x232c43 },
  )
  |> ignore
  let color = gun_color(gun.kind)
  canvas.text(x + 8.0, y + 8.0, "\{index + 1}", color=@kit.dim)
  canvas.tile(
    gun_icon(gun.kind),
    x + 34.0,
    y + 8.0,
    if fed {
      color
    } else {
      0x5b6478
    },
  )
  canvas.text(x + 50.0, y + 44.0, gun_name(gun.kind), align=Center)
  let effect = match gun.kind {
    Ripple => "盾 -2枚"
    Lance => "盾を無視"
    Flamer => "1発 火"
    _ => "弾 \{stats.shots}発"
  }
  canvas.text(x + 50.0, y + 64.0, effect, align=Center, color=0xc5d0ea)
  canvas.bar(
    x + 10.0,
    y + 88.0,
    80.0,
    12.0,
    gun.load / stats.load.to_double(),
    if ready {
      @kit.good
    } else {
      @kit.orange
    },
  )
  let left = (stats.load.to_double() - gun.load) / ship.load_speed()
  canvas.text(
    x + 50.0,
    y + 108.0,
    if !fed {
      if ship.room(Guns).damage > 0 {
        "故障"
      } else {
        "動力なし"
      }
    } else if ready {
      "撃てます"
    } else {
      seconds(left.ceil().to_int())
    },
    align=Center,
    color=if !fed { @kit.bad } else if ready { @kit.good } else { @kit.dim },
  )
}

///|
/// The volley button, and what it would do now against what waiting brings.
fn draw_trigger(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  let x = 662.0
  let w = 172.0
  canvas.panel(x, panel_y, w, 90.0)
  let ready = battle.ready_guns()
  let (all, wait) = battle.full_volley()
  if battle.target is None {
    canvas.text(
      x + 10.0,
      panel_y + 12.0,
      "狙う部屋を選ぶと\n結果が出ます",
      color=@kit.dim,
    )
  } else {
    if ready.length() > 0 {
      draw_forecast(
        canvas,
        x + 8.0,
        panel_y + 5.0,
        "今撃つと",
        battle.forecast(ready),
      )
    } else {
      canvas.text(x + 10.0, panel_y + 14.0, "装填の途中", color=@kit.dim)
    }
    if wait > 0 && all.length() > 0 {
      draw_forecast(
        canvas,
        x + 8.0,
        panel_y + 47.0,
        "\{seconds(wait)}待つと",
        battle.forecast(all, wait~),
      )
    } else if battle.foe.dodge() > 0 {
      canvas.text(
        x + 10.0,
        panel_y + 58.0,
        "よけられる率 \{battle.foe.dodge()}%",
        color=@kit.gold,
      )
    }
  }
  let go = ready.length() > 0 && battle.target is Some(_)
  canvas.button(
    "fire",
    x,
    panel_y + 94.0,
    w,
    49.0,
    if ready.length() > 1 {
      "一斉に撃つ\n[Enter]"
    } else {
      "撃つ\n[Enter]"
    },
    hotkey=Enter,
    selected=go && canvas.tick / 14 % 2 == 0,
    color=if go { 0xa8452f } else { 0x3a2f38 },
  )
  |> ignore
}

///|
/// One dot per shell: blue is stopped by the shield, orange gets through.
fn draw_forecast(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  label : String,
  forecast : @sim.Forecast,
) -> Unit {
  canvas.text(x, y, label, color=@kit.dim)
  canvas.text(
    x + 156.0,
    y,
    "船体 -\{forecast.damage}",
    align=Right,
    color=if forecast.damage > 0 { @kit.gold } else { @kit.bad },
  )
  // Eight shells must still leave room for the words beside them.
  let gap = (72.0 / forecast.shells.max(1).to_double()).min(14.0)
  for i in 0..<forecast.shells {
    let stopped = i < forecast.blocked
    let cx = x + 7.0 + i.to_double() * gap
    canvas.circle(
      cx,
      y + 27.0,
      5.0,
      if stopped {
        @kit.sky
      } else {
        @kit.orange
      },
    )
    if stopped {
      canvas.line(cx - 5.0, y + 32.0, cx + 5.0, y + 22.0, @kit.night)
    }
  }
  if forecast.blocked > 0 {
    canvas.text(
      x + 156.0,
      y + 19.0,
      "\{forecast.blocked}発止まる",
      align=Right,
      color=@kit.sky,
    )
  } else if forecast.shells == 0 {
    canvas.text(
      x + 156.0,
      y + 19.0,
      "盾をはがす",
      align=Right,
      color=@kit.sky,
    )
  }
}

///|
fn ShipGame::draw_time(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let x = 840.0
  let w = 112.0
  canvas.button(
    "pause",
    x,
    panel_y,
    w,
    44.0,
    if self.paused {
      "再開\n[Space]"
    } else {
      "一時停止\n[Space]"
    },
    hotkey=Space,
    selected=self.paused,
    color=if self.paused { 0x3c7a4e } else { @kit.button_fill },
  )
  |> ignore
  canvas.button(
    "speed",
    x,
    panel_y + 50.0,
    w,
    28.0,
    if self.fast {
      "2倍速 [G]"
    } else {
      "1倍速 [G]"
    },
    hotkey=Char('G'),
    selected=self.fast,
  )
  |> ignore
  if !self.knows_power() {
    return
  }
  let y = panel_y + 84.0
  let boss = battle.foe.kind == Flagship
  let full = battle.escape_problem() == ""
  canvas.button(
    "flee",
    x,
    y,
    w,
    59.0,
    "",
    hotkey=Char('T'),
    selected=full && canvas.tick / 14 % 2 == 0,
    color=if full { 0x2f6f5a } else { 0x232c43 },
  )
  |> ignore
  canvas.text(
    x + w / 2.0,
    y + 6.0,
    "逃げる [T]",
    align=Center,
    color=if full { @kit.ink } else { @kit.dim },
  )
  if boss {
    canvas.text(
      x + w / 2.0,
      y + 32.0,
      "できません",
      align=Center,
      color=@kit.dim,
    )
    return
  }
  canvas.bar(
    x + 10.0,
    y + 26.0,
    w - 20.0,
    9.0,
    battle.ship.escape / 100.0,
    @kit.good,
  )
  let speed = battle.ship.escape_speed()
  canvas.text(
    x + w / 2.0,
    y + 38.0,
    if full {
      "準備よし"
    } else if speed <= 0.0 {
      "機関が停止"
    } else {
      "あと\{seconds(((100.0 - battle.ship.escape) / speed).ceil().to_int())}"
    },
    align=Center,
    color=@kit.dim,
  )
}
