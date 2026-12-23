///|
fn ShipGame::draw_battle(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  self.fx.shaken(canvas, () => {
    draw_sea(canvas)
    draw_foe_hull(canvas, battle.foe)
    draw_our_hull(canvas, battle.ship)
    self.draw_foe_rooms(canvas, battle)
    self.draw_our_rooms(canvas, battle)
    draw_foam(canvas)
    self.draw_shield(
      canvas,
      battle.ship.barrier,
      battle.ship.room(Shield).working(),
      ours=true,
    )
    self.draw_shield(
      canvas,
      battle.foe.barrier,
      battle.foe.shield_limit(),
      ours=false,
    )
    self.draw_threats(canvas, battle)
    draw_shots(canvas, battle)
    for streak in self.streaks {
      canvas.line(
        streak.from.0,
        streak.from.1,
        streak.to.0,
        streak.to.1,
        streak.color,
        width=5.0,
        alpha=1.0 - streak.age.to_double() / 12.0,
      )
    }
    self.fx.draw(canvas)
  })
  if self.knows_crew() {
    self.draw_crew_bar(canvas, battle)
  }
  draw_foe_guns(canvas, battle)
  self.draw_panels(canvas, battle)
}

///|
/// The state of one of our rooms in a few characters, and whether it is hurt.
fn room_note(ship : @sim.Ship, room : @sim.Room) -> (String, Bool) {
  if room.fire > 0.0 {
    return ("火事", true)
  }
  if room.water >= @sim.flooded {
    return ("水で停止", true)
  }
  if room.damage > 0 && room.working() == 0 {
    return ("壊れて停止", true)
  }
  let hurt = room.damage > 0
  let working = room.working()
  let note = match room.part {
    Guns => {
      let fed = Array::makei(ship.guns.length(), i => i)
        .iter()
        .filter(i => ship.gun_fed(i))
        .count()
      "砲 \{fed}/\{ship.guns.length()}門"
    }
    Shield => if working == 0 { "動力なし" } else { "盾 \{working}枚" }
    Engine =>
      if working == 0 {
        "動力なし"
      } else {
        "よけ \{ship.dodge()}%"
      }
    Workshop => {
      let tenths = (ship.repair_factor() * 10.0).round().to_int()
      "修理 \{tenths / 10}.\{tenths % 10}倍"
    }
    _ => "手当て"
  }
  (note, hurt)
}

///|
/// Up to the deck above.
fn draw_ladder(canvas : @kit.Canvas, x : Double, y : Double) -> Unit {
  canvas.rect(x, y + 17.0, 3.0, 38.0, 0x86704f)
  canvas.rect(x + 11.0, y + 17.0, 3.0, 38.0, 0x86704f)
  for i in 0..<5 {
    canvas.rect(x, y + 21.0 + i.to_double() * 7.0, 14.0, 2.0, 0x86704f)
  }
}

///|
fn ShipGame::draw_our_rooms(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let ship = battle.ship
  let sending = self.hand >= 0
  for room in ship.rooms {
    let (x, y) = room_corner(room.part)
    let hovered = canvas.area(
      room_id(room.part),
      x,
      y,
      room_w,
      room_h,
      enabled=self.knows_crew(),
    )
    draw_room(canvas, room, x, y, hovered=hovered && self.knows_crew())
    if room.part is (Workshop | Sickbay) {
      draw_ladder(canvas, x + 84.0, y)
    }
    draw_hazards(canvas, room, x, y)
    if room.level == 0 {
      canvas.text(x + 5.0, y + 3.0, "空き部屋", color=0x8b96b0)
      continue
    }
    canvas.text(x + 5.0, y + 3.0, part_name(room.part), color=0xd6deef)
    draw_pips(canvas, room, x + room_w - 4.0, y + 6.0)
    let (note, hurt) = room_note(ship, room)
    canvas.text(
      x + room_w / 2.0,
      y + 58.0,
      note,
      align=Center,
      color=if hurt { 0xffb3b3 } else { 0xc5d0ea },
    )
    if sending {
      canvas.frame(
        x,
        y,
        room_w,
        room_h,
        @kit.gold,
        line=if hovered { 4.0 } else { 2.0 },
        alpha=if canvas.tick / 16 % 2 == 0 { 1.0 } else { 0.6 },
      )
    }
  }
  self.draw_people(canvas, battle)
}

///|
/// Where someone's feet are, walking or standing.
fn sailor_spot(ship : @sim.Ship, index : Int32) -> (Double, Double) {
  let sailor = ship.crew[index]
  let slot = Array::makei(index, i => i)
    .iter()
    .filter(i => {
      ship.crew[i].room == sailor.room && ship.crew[i].route.length() == 0
    })
    .count()
  let (x, y) = room_corner(sailor.room)
  let here = (x + 38.0 + (slot % 3).to_double() * 20.0, y + 23.0)
  guard sailor.route.get(0) is Some(next) else { return here }
  let (nx, ny) = room_corner(next)
  let part = sailor.walked.to_double() / @sim.walk_ticks.to_double()
  (x + 38.0 + (nx - x) * part, y + 23.0 + (ny - y) * part)
}

///|
fn ShipGame::draw_people(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let ship = battle.ship
  for i, raider in battle.raiders {
    let (x, y) = room_corner(raider.room)
    let bob = ((canvas.tick / 8 + i) % 2).to_double() * 2.0
    let left = x + 68.0 - (i % 3).to_double() * 16.0
    canvas.tile(raider_icon, left, y + 23.0 - bob, @kit.bad, flip=true)
    canvas.bar(left + 4.0, y + 19.0, 24.0, 3.0, raider.hp / 60.0, @kit.bad)
  }
  for i, sailor in ship.crew {
    let (x, y) = sailor_spot(ship, i)
    let color = role_color(sailor.role)
    if !sailor.up() {
      canvas.tile(role_icon(sailor.role), x, y + 6.0, 0x5b6478)
      continue
    }
    let busy = sailor.route.length() > 0 || !ship.room(sailor.room).calm()
    let bob = if busy { (canvas.tick / 6 % 2).to_double() * 3.0 } else { 0.0 }
    canvas.rect(x + 8.0, y + 30.0, 16.0, 3.0, 0x000000, alpha=0.35)
    canvas.tile(role_icon(sailor.role), x, y - bob, color)
    if sailor.hp < 99.0 {
      canvas.bar(x + 4.0, y - 5.0, 24.0, 3.0, sailor.hp / 100.0, @kit.good)
    }
    if self.hand == i {
      canvas.tile((25, 20), x + 8.0, y - 22.0, @kit.gold, size=1.0)
      canvas.frame(x, y - 2.0, 32.0, 36.0, @kit.gold)
    }
  }
}

///|
fn ShipGame::draw_foe_rooms(
  _self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let foe = battle.foe
  if foe.room(Shield) is Some(_) && foe.room(Engine) is None {
    let (x, y) = foe_corner(Engine)
    canvas.rect(x, y, room_w, room_h, 0x232a3b)
    canvas.tile((9, 6), x + 14.0, y + 26.0, 0x5b6478)
    canvas.tile((9, 6), x + 52.0, y + 26.0, 0x5b6478)
    canvas.frame(x, y, room_w, room_h, 0x0d111c)
  }
  let calling = battle.target is None && canvas.tick / 16 % 2 == 0
  for room in foe.rooms {
    let (x, y) = foe_corner(room.part)
    let hovered = canvas.area(foe_id(room.part), x, y, room_w, room_h)
    draw_room(canvas, room, x, y, hovered~)
    draw_hazards(canvas, room, x, y)
    canvas.text(x + 5.0, y + 3.0, part_name(room.part), color=0xd6deef)
    if room.part != Magazine {
      draw_pips(canvas, room, x + room_w - 4.0, y + 6.0)
    }
    let (note, color) = foe_note(foe, room)
    canvas.text(x + room_w / 2.0, y + 58.0, note, align=Center, color~)
    if battle.target == Some(room.part) {
      canvas.frame(x, y, room_w, room_h, @kit.gold, line=3.0)
      canvas.tile((22, 14), x + 48.0, y + 18.0, @kit.gold)
    } else if calling || hovered {
      canvas.frame(x, y, room_w, room_h, @kit.gold)
    }
  }
}

///|
fn foe_note(foe : @sim.Foe, room : @sim.Room) -> (String, Int32) {
  match room.part {
    Guns =>
      if room.damage == 0 {
        ("装填 ふつう", 0xc5d0ea)
      } else if room.damage == 1 {
        ("装填 3割減", @kit.gold)
      } else {
        ("装填 半分", @kit.good)
      }
    Shield => {
      let limit = foe.shield_limit()
      if limit == 0 {
        ("盾なし", @kit.good)
      } else {
        ("盾 \{limit}枚", if room.damage > 0 { @kit.gold } else { 0xc5d0ea })
      }
    }
    Engine =>
      if foe.dodge() == 0 {
        ("よけない", @kit.good)
      } else {
        ("よけ \{foe.dodge()}%", 0xc5d0ea)
      }
    _ => ("船体 -2", 0xffc9a3)
  }
}

///|
/// Which rooms the enemy is about to hit, when, and what the shield will do.
fn ShipGame::draw_threats(
  _self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let stacked : Array[@sim.Part] = []
  for gun in battle.foe.guns {
    if !gun.aiming() {
      continue
    }
    let part = gun.target
    let (x, y) = room_corner(part)
    let nth = stacked.iter().filter(other => other == part).count()
    stacked.push(part)
    let through = battle.threat(gun)
    let color = if through == 0 { 0x2f6f9e } else { 0xb3323a }
    let label = seconds(battle.foe.ticks_left(gun)) +
      " " +
      (match gun.stats.shell {
        Torpedo => "魚雷"
        Boat => "敵2人"
        Blaze if through > 0 => "火 \{through}発"
        _ => if through == 0 { "盾で0" } else { "被弾\{through}" }
      })
    let above = y < hold_y
    let top = if above {
      y - 22.0 - nth.to_double() * 20.0
    } else {
      y + room_h + 3.0 + nth.to_double() * 20.0
    }
    canvas.rect(x + 2.0, top, room_w - 4.0, 19.0, color)
    canvas.text(x + room_w / 2.0, top + 2.0, label, align=Center)
    canvas.tile(
      if canvas.tick / 10 % 2 == 0 {
        (25, 14)
      } else {
        (29, 14)
      },
      x + 28.0,
      y + 14.0,
      if through == 0 {
        @kit.sky
      } else {
        @kit.bad
      },
      size=3.0,
    )
  }
}

///|
fn draw_shots(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  for shot in battle.shots {
    let total = shot.shell.flight()
    if shot.left > total {
      continue
    }
    let part = 1.0 - shot.left.to_double() / total.to_double()
    let (x0, y0) = muzzle(shot.ours)
    let (x1, y1) = shield_line(shot.ours)
    let color = shell_color(shot.shell)
    let x = x0 + (x1 - x0) * part
    match shot.shell {
      Torpedo => {
        canvas.rect(x - 9.0, 308.0, 20.0, 7.0, color)
        for i in 0..<5 {
          canvas.circle(
            x + 18.0 + i.to_double() * 9.0,
            311.0,
            3.0,
            0xbfe6ff,
            alpha=0.6,
          )
        }
      }
      Boat => {
        let bob = @math.sin(canvas.tick.to_double() / 7.0) * 2.0
        canvas.polygon(
          [
            (x - 22.0, 288.0 + bob),
            (x + 22.0, 288.0 + bob),
            (x + 14.0, 302.0 + bob),
            (x - 14.0, 302.0 + bob),
          ],
          0x5e4a7a,
        )
        canvas.tile(raider_icon, x - 18.0, 272.0 + bob, color, size=1.0)
        canvas.tile(raider_icon, x + 2.0, 272.0 + bob, color, size=1.0)
      }
      Wave =>
        for i in 0..<4 {
          canvas.ring(
            x - i.to_double() * 10.0,
            190.0,
            30.0 - i.to_double() * 6.0,
            color,
            width=4.0,
            alpha=0.8 - i.to_double() * 0.18,
          )
        }
      _ => {
        let y = y0 + (y1 - y0) * part - @math.sin(part * @math.PI) * 46.0
        for i in 1..<5 {
          let back = (part - i.to_double() * 0.05).max(0.0)
          canvas.circle(
            x0 + (x1 - x0) * back,
            y0 + (y1 - y0) * back - @math.sin(back * @math.PI) * 46.0,
            6.0 - i.to_double(),
            color,
            alpha=0.5 - i.to_double() * 0.1,
          )
        }
        canvas.circle(x, y, 7.0, 0x0d111c)
        canvas.circle(x, y, 6.0, color)
        if shot.shell == Blaze {
          canvas.tile((28, 11), x - 8.0, y - 14.0, @kit.gold, size=1.0)
        }
      }
    }
  }
}

///|
fn ShipGame::draw_crew_bar(
  self : ShipGame,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  for i, sailor in battle.ship.crew {
    let x = 8.0 + i.to_double() * 84.0
    canvas.button(
      sailor_id(i),
      x,
      40.0,
      80.0,
      40.0,
      "",
      selected=self.hand == i,
      hotkey=Char("ZXCV"[i].unsafe_to_char()),
      color=0x2c3b5c,
    )
    |> ignore
    let up = sailor.up()
    canvas.tile(
      role_icon(sailor.role),
      x + 3.0,
      42.0,
      if up {
        role_color(sailor.role)
      } else {
        0x5b6478
      },
    )
    canvas.text(
      x + 38.0,
      44.0,
      role_name(sailor.role),
      color=if up { @kit.ink } else { @kit.dim },
    )
    if up {
      canvas.bar(
        x + 38.0,
        66.0,
        36.0,
        6.0,
        sailor.hp / 100.0,
        if sailor.hp < 40.0 {
          @kit.bad
        } else {
          @kit.good
        },
      )
    } else {
      canvas.text(x + 38.0, 61.0, seconds(sailor.down), color=@kit.bad)
    }
  }
  canvas.button(
    "posts",
    8.0 + battle.ship.crew.length().to_double() * 84.0,
    40.0,
    52.0,
    40.0,
    "持ち場\n[B]",
    hotkey=Char('B'),
  )
  |> ignore
}

///|
/// Every enemy gun, how far it is loaded, and how long it needs.
fn draw_foe_guns(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  let foe = battle.foe
  let h = foe.guns.length().to_double() * 20.0 + 6.0
  let x = 718.0
  canvas.rect(x, 38.0, 234.0, h, @kit.night, alpha=0.75)
  for i, gun in foe.guns {
    let y = 41.0 + i.to_double() * 20.0
    let count = if gun.stats.count > 1 { " \{gun.stats.count}発" } else { "" }
    canvas.text(
      x + 6.0,
      y + 1.0,
      shell_name(gun.stats.shell) + count,
      color=shell_color(gun.stats.shell),
    )
    let ratio = gun.load / gun.stats.period.to_double()
    let bright = gun.aiming()
    canvas.bar(
      x + 106.0,
      y + 5.0,
      68.0,
      9.0,
      ratio,
      if bright {
        @kit.bad
      } else {
        @kit.orange
      },
    )
    canvas.text(
      x + 228.0,
      y + 1.0,
      seconds(foe.ticks_left(gun)),
      align=Right,
      color=if bright { @kit.bad } else { @kit.dim },
    )
  }
}
