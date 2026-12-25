///|
/// The rooms of both ships, and who is in ours.

///|
/// Walls, cracks, fire and water of one room, whoever owns it.
fn draw_room(
  canvas : @kit.Canvas,
  room : @sim.Room,
  x : Double,
  y : Double,
  hovered~ : Bool,
) -> Unit {
  let broken = room.level > 0 && room.damage >= room.level
  let base = @kit.mix(0x1d3c46, part_color(room.part), 0.14)
  let wall = if broken { @kit.mix(base, 0x000000, 0.45) } else { base }
  let fill = if hovered { @kit.lighten(wall, 0.1) } else { wall }
  canvas.rect(x, y, room_w, room_h, fill)
  canvas.rect(x, y + 55.0, room_w, 2.0, @kit.lighten(wall, 0.18))
  canvas.tile(
    if room.level == 0 {
      (9, 6)
    } else {
      part_icon(room.part)
    },
    x + 4.0,
    y + 22.0,
    if broken || room.level == 0 {
      0x6b7186
    } else {
      part_color(room.part)
    },
  )
  // Cracks spread with each broken pip.
  for i in 0..<room.damage.min(3) {
    let cx = x + 34.0 + i.to_double() * 24.0
    canvas.line(cx, y + 20.0, cx + 9.0, y + 34.0, 0x0a0d16, width=3.0)
    canvas.line(cx + 9.0, y + 34.0, cx + 2.0, y + 46.0, 0x0a0d16, width=3.0)
    canvas.line(cx + 9.0, y + 34.0, cx + 18.0, y + 41.0, 0x0a0d16)
  }
  canvas.frame(x, y, room_w, room_h, ui.page)
}

///|
/// Small lamps: lit, dark or broken.
fn draw_pips(
  canvas : @kit.Canvas,
  room : @sim.Room,
  right : Double,
  y : Double,
) -> Unit {
  for i in 0..<room.level {
    let x = right - (room.level - i).to_double() * 8.0
    let color = if i < room.damage {
      ui.bad
    } else if i < room.power {
      ui.good
    } else {
      ui.off_edge
    }
    canvas.rect(x, y, 6.0, 9.0, color)
    if i < room.damage {
      canvas.line(x, y, x + 6.0, y + 9.0, 0x3a1016)
    }
  }
}

///|
fn draw_hazards(
  canvas : @kit.Canvas,
  room : @sim.Room,
  x : Double,
  y : Double,
) -> Unit {
  if room.water > 0.0 {
    let h = (room_h - 4.0) * room.water / 100.0
    canvas.rect(
      x + 2.0,
      y + room_h - 2.0 - h,
      room_w - 4.0,
      h,
      0x2f7fd0,
      alpha=0.5,
    )
    canvas.rect(x + 2.0, y + room_h - 2.0 - h, room_w - 4.0, 2.0, spray)
  }
  if room.hole > 0.0 {
    let size = 5.0 + room.hole / 16.0
    canvas.circle(x + room_w - 14.0, y + 32.0, size + 2.0, 0x0a0d16)
    canvas.circle(x + room_w - 14.0, y + 32.0, size, 0x2f7fd0)
    let fall = (canvas.tick % 12).to_double() * 1.6
    canvas.rect(x + room_w - 18.0, y + 34.0 + fall, 8.0, 5.0, spray)
  }
  if room.fire > 0.0 {
    let flames = 1 + (room.fire / 34.0).to_int()
    canvas.rect(x, y, room_w, room_h, ui.orange, alpha=0.1 + room.fire / 600.0)
    for i in 0..<flames {
      let beat = (canvas.tick / 6 + i * 3) % 4
      let color = if beat % 2 == 0 { ui.orange } else { ui.gold }
      canvas.tile(
        (28, 11),
        x + 8.0 + i.to_double() * 25.0,
        y + 24.0 - (beat % 3).to_double() * 2.0,
        color,
        flip=beat == 1,
      )
    }
  }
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
      canvas.text(x + 5.0, y + 3.0, "空き部屋", color=ui.dim)
      continue
    }
    canvas.text(x + 5.0, y + 3.0, part_name(room.part), color=ui.soft)
    draw_pips(canvas, room, x + room_w - 4.0, y + 6.0)
    let (note, hurt) = room_note(ship, room)
    canvas.text(
      x + room_w / 2.0,
      y + 58.0,
      note,
      align=Center,
      color=if hurt { 0xffb3b3 } else { ui.soft },
    )
    if sending {
      canvas.frame(
        x,
        y,
        room_w,
        room_h,
        ui.gold,
        line=if hovered { 4.0 } else { 2.0 },
        alpha=if canvas.tick / 16 % 2 == 0 { 1.0 } else { 0.6 },
      )
    }
  }
  self.draw_people(canvas, battle)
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
      let speed = (ship.repair_factor() * 10.0).round().to_int()
      "修理 \{@kit.tenths(speed)}倍"
    }
    _ => "手当て"
  }
  (note, hurt)
}

///|
/// Where someone's feet are, walking or standing.
fn sailor_spot(ship : @sim.Ship, index : Int32) -> (Double, Double) {
  let sailor = ship.crew[index]
  let slot = ship.crew[:index]
    .iter()
    .filter(other => other.room == sailor.room && other.route.length() == 0)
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
    canvas.tile(raider_icon, left, y + 23.0 - bob, ui.bad, flip=true)
    canvas.bar(left + 4.0, y + 19.0, 24.0, 3.0, raider.hp / 60.0, ui.bad)
  }
  for i, sailor in ship.crew {
    let (x, y) = sailor_spot(ship, i)
    let color = role_color(sailor.role)
    if !sailor.up() {
      canvas.tile(role_icon(sailor.role), x, y + 6.0, faded)
      continue
    }
    let busy = sailor.route.length() > 0 || !ship.room(sailor.room).calm()
    let bob = if busy { (canvas.tick / 6 % 2).to_double() * 3.0 } else { 0.0 }
    canvas.rect(x + 8.0, y + 30.0, 16.0, 3.0, 0x000000, alpha=0.35)
    canvas.tile(role_icon(sailor.role), x, y - bob, color)
    if sailor.hp < 99.0 {
      canvas.bar(x + 4.0, y - 5.0, 24.0, 3.0, sailor.hp / 100.0, ui.good)
    }
    if self.hand == i {
      canvas.tile((25, 20), x + 8.0, y - 22.0, ui.gold, size=1.0)
      canvas.frame(x, y - 2.0, 32.0, 36.0, ui.gold)
    }
  }
}

///|
/// `asking` while the player may choose one of them.
fn draw_foe_rooms(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  asking~ : Bool,
) -> Unit {
  let foe = battle.foe
  if foe.room(Shield) is Some(_) && foe.room(Engine) is None {
    let (x, y) = foe_corner(Engine)
    canvas.rect(x, y, room_w, room_h, 0x17303a)
    canvas.tile((9, 6), x + 14.0, y + 26.0, faded)
    canvas.tile((9, 6), x + 52.0, y + 26.0, faded)
    canvas.frame(x, y, room_w, room_h, ui.page)
  }
  let calling = asking && battle.target is None && canvas.tick / 16 % 2 == 0
  for room in foe.rooms {
    let (x, y) = foe_corner(room.part)
    let hovered = canvas.area(foe_id(room.part), x, y, room_w, room_h) && asking
    draw_room(canvas, room, x, y, hovered~)
    draw_hazards(canvas, room, x, y)
    canvas.text(x + 5.0, y + 3.0, part_name(room.part), color=ui.soft)
    if room.part != Magazine {
      draw_pips(canvas, room, x + room_w - 4.0, y + 6.0)
    }
    let (note, color) = foe_note(foe, room)
    canvas.text(x + room_w / 2.0, y + 58.0, note, align=Center, color~)
    if battle.target == Some(room.part) {
      canvas.frame(x, y, room_w, room_h, ui.gold, line=3.0)
      canvas.tile((22, 14), x + 48.0, y + 18.0, ui.gold)
    } else if calling || hovered {
      canvas.frame(x, y, room_w, room_h, ui.gold)
    }
  }
}

///|
fn foe_note(foe : @sim.Foe, room : @sim.Room) -> (String, Int32) {
  match room.part {
    Guns =>
      if room.damage == 0 {
        ("装填 ふつう", ui.soft)
      } else if room.damage == 1 {
        ("装填 3割減", ui.gold)
      } else {
        ("装填 半分", ui.good)
      }
    Shield => {
      let limit = foe.shield_limit()
      if limit == 0 {
        ("盾なし", ui.good)
      } else {
        ("盾 \{limit}枚", if room.damage > 0 { ui.gold } else { ui.soft })
      }
    }
    Engine =>
      if foe.dodge() == 0 {
        ("よけない", ui.good)
      } else {
        ("よけ \{foe.dodge()}%", ui.soft)
      }
    _ => ("船体 -2", 0xffc9a3)
  }
}
