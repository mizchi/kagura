///|
let room_w : Double = 104.0

///|
let room_h : Double = 76.0

///|
/// Left edge of our lower deck, and of the enemy's.
let ship_x : Double = 44.0

///|
let foe_x : Double = 612.0

///|
let deck_y : Double = 132.0

///|
let hold_y : Double = 208.0

///|
let raider_icon : (Int32, Int32) = (28, 2)

///|
fn room_corner(part : @sim.Part) -> (Double, Double) {
  match part {
    Engine => (ship_x, hold_y)
    Workshop => (ship_x + room_w, hold_y)
    Shield => (ship_x + room_w, deck_y)
    Guns => (ship_x + room_w * 2.0, deck_y)
    _ => (ship_x + room_w * 2.0, hold_y)
  }
}

///|
fn foe_corner(part : @sim.Part) -> (Double, Double) {
  match part {
    Guns => (foe_x, deck_y)
    Shield => (foe_x + room_w, deck_y)
    Engine => (foe_x + room_w, hold_y)
    _ => (foe_x, hold_y)
  }
}

///|
fn room_center(part : @sim.Part) -> (Double, Double) {
  let (x, y) = room_corner(part)
  (x + room_w / 2.0, y + room_h / 2.0)
}

///|
fn foe_center(part : @sim.Part) -> (Double, Double) {
  let (x, y) = foe_corner(part)
  (x + room_w / 2.0, y + room_h / 2.0)
}

///|
/// Where shells leave our ship, or theirs.
fn muzzle(ours : Bool) -> (Double, Double) {
  if ours {
    (374.0, 158.0)
  } else {
    (590.0, 158.0)
  }
}

///|
/// Where our shells meet their shield, or theirs meet ours.
fn shield_line(ours : Bool) -> (Double, Double) {
  if ours {
    (572.0, 196.0)
  } else {
    (394.0, 196.0)
  }
}

///|
fn draw_sea(canvas : @kit.Canvas) -> Unit {
  let tick = canvas.tick.to_double()
  for i in 0..<6 {
    let y = 34.0 + i.to_double() * 38.0
    canvas.rect(
      0.0,
      y,
      960.0,
      38.0,
      @kit.mix(0x2b3f66, 0x7f8fae, i.to_double() / 5.0),
    )
  }
  for i in 0..<5 {
    let at = (i.to_double() * 230.0 + 40.0 + tick * 0.06) % 1100.0 - 120.0
    let y = 92.0 + (i * 37 % 60).to_double()
    canvas.rect(at, y, 96.0, 10.0, 0xaeb9d2, alpha=0.35)
    canvas.rect(at + 18.0, y - 8.0, 52.0, 8.0, 0xaeb9d2, alpha=0.35)
  }
  canvas.rect(0.0, 250.0, 960.0, 90.0, 0x1f4a63)
  for i in 0..<14 {
    let at = (i.to_double() * 76.0 + tick * 0.2) % 1040.0 - 60.0
    canvas.rect(at, 256.0 + (i * 7 % 3).to_double() * 7.0, 34.0, 2.0, 0x4d86a0)
  }
}

///|
/// Waves in front of both keels.
fn draw_foam(canvas : @kit.Canvas) -> Unit {
  let tick = canvas.tick.to_double()
  canvas.rect(0.0, 304.0, 960.0, 36.0, 0x173b52)
  for i in 0..<33 {
    let x = i.to_double() * 32.0 - 32.0 + tick * 0.35 % 32.0
    let rise = (@math.sin(tick / 26.0 + i.to_double() * 0.9) * 3.0).round()
    canvas.circle(x, 306.0 + rise, 12.0, 0x173b52)
    canvas.rect(x - 9.0, 296.0 + rise, 18.0, 2.0, 0x8cc3d8, alpha=0.8)
  }
}

///|
/// A funnel with smoke, or none while the engine is stopped.
fn draw_funnel(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  h : Double,
  color : Int32,
  smoke~ : Bool,
) -> Unit {
  if smoke {
    for i in 0..<5 {
      let age = ((canvas.tick + i * 16) % 80).to_double()
      canvas.circle(
        x + 12.0 - age * 0.5,
        y - 4.0 - age * 0.45,
        5.0 + age * 0.12,
        0xd9deea,
        alpha=0.4 * (1.0 - age / 80.0),
      )
    }
  }
  canvas.rect(x, y, 26.0, h, color)
  canvas.rect(x, y + 6.0, 26.0, 7.0, @kit.darken(color, 0.45))
  canvas.rect(x - 2.0, y, 30.0, 4.0, @kit.lighten(color, 0.3))
}

///|
fn draw_our_hull(canvas : @kit.Canvas, ship : @sim.Ship) -> Unit {
  let wood = 0x7a5836
  let right = ship_x + room_w * 3.0
  canvas.polygon(
    [
      (ship_x - 24.0, hold_y - 6.0),
      (right + 44.0, hold_y - 6.0),
      (right + 14.0, hold_y + room_h + 26.0),
      (ship_x - 8.0, hold_y + room_h + 26.0),
    ],
    @kit.darken(wood, 0.25),
  )
  canvas.rect(ship_x - 24.0, hold_y - 8.0, 380.0, 6.0, @kit.lighten(wood, 0.25))
  canvas.rect(
    ship_x + room_w - 6.0,
    deck_y - 6.0,
    room_w * 2.0 + 12.0,
    room_h + 8.0,
    wood,
  )
  canvas.rect(right + 4.0, deck_y + 20.0, 24.0, 12.0, 0x3b4252)
  canvas.rect(right + 24.0, deck_y + 17.0, 8.0, 18.0, 0x59637a)
  draw_funnel(
    canvas,
    ship_x + 40.0,
    deck_y + 14.0,
    room_h - 20.0,
    0xc65b4a,
    smoke=ship.room(Engine).working() > 0,
  )
  canvas.tile((17, 8), ship_x - 14.0, hold_y - 38.0, 0xf4f1e4)
}

///|
fn foe_paint(kind : @sim.FoeKind) -> Int32 {
  match kind {
    Skiff => 0x8a6a45
    Ironclad => 0x707a8c
    Brander => 0x8c3b30
    Swift => 0x3f7f6b
    Hooker => 0x5e4a7a
    Flagship => 0x2c2f3a
  }
}

///|
/// Each enemy has its own silhouette above the same rooms.
fn draw_foe_hull(canvas : @kit.Canvas, foe : @sim.Foe) -> Unit {
  let paint = foe_paint(foe.kind)
  let small = foe.kind == Skiff
  let width = if small { room_w } else { room_w * 2.0 }
  let right = foe_x + width
  let (bow, stern) = match foe.kind {
    Skiff => (26.0, 26.0)
    Swift => (52.0, 44.0)
    Flagship => (34.0, 96.0)
    _ => (32.0, 48.0)
  }
  let sail = 0xe9e2cc
  match foe.kind {
    Skiff => {
      canvas.rect(right + 6.0, deck_y - 46.0, 5.0, 126.0, 0x5a4630)
      canvas.polygon(
        [
          (right + 13.0, deck_y - 42.0),
          (right + 62.0, deck_y + 52.0),
          (right + 13.0, deck_y + 58.0),
        ],
        sail,
      )
    }
    Ironclad =>
      draw_funnel(canvas, right + 8.0, deck_y + 6.0, 74.0, 0x4b5466, smoke=true)
    Brander => {
      draw_funnel(canvas, right + 8.0, deck_y + 6.0, 74.0, 0x5a2620, smoke=true)
      let flare = if canvas.tick / 8 % 2 == 0 { 0.0 } else { 3.0 }
      canvas.tile((15, 10), foe_x + 20.0, deck_y - 38.0 - flare, @kit.orange)
      canvas.tile((15, 10), foe_x + 150.0, deck_y - 38.0 + flare, @kit.orange)
    }
    Swift =>
      for i in 0..<2 {
        let x = right + 2.0 + i.to_double() * 26.0
        canvas.polygon(
          [(x, deck_y - 30.0), (x + 34.0, deck_y + 66.0), (x, deck_y + 72.0)],
          if i == 0 {
            sail
          } else {
            0xc9d8c4
          },
        )
      }
    Hooker => {
      canvas.rect(right + 12.0, deck_y - 34.0, 5.0, 112.0, 0x3b3050)
      canvas.line(
        right + 14.0,
        deck_y - 30.0,
        foe_x + 40.0,
        deck_y - 4.0,
        0xb9a7d6,
      )
      canvas.tile((12, 13), right + 18.0, deck_y - 6.0, 0xd9ccec)
      canvas.tile((12, 13), right + 18.0, deck_y + 28.0, 0xd9ccec)
    }
    Flagship => {
      draw_funnel(
        canvas,
        right + 14.0,
        deck_y - 6.0,
        84.0,
        0x4a4e5c,
        smoke=true,
      )
      draw_funnel(
        canvas,
        right + 52.0,
        deck_y + 8.0,
        70.0,
        0x4a4e5c,
        smoke=true,
      )
      canvas.tile((38, 11), right + 78.0, deck_y + 36.0, @kit.bad)
    }
  }
  canvas.polygon(
    [
      (foe_x - bow, hold_y - 6.0),
      (right + stern, hold_y - 6.0),
      (right + stern * 0.6, hold_y + room_h + 26.0),
      (foe_x - bow * 0.3, hold_y + room_h + 26.0),
    ],
    @kit.darken(paint, 0.3),
  )
  canvas.rect(
    foe_x - bow,
    hold_y - 8.0,
    width + bow + stern,
    6.0,
    if foe.kind == Flagship {
      @kit.gold
    } else {
      @kit.lighten(paint, 0.3)
    },
  )
  canvas.rect(foe_x - 6.0, deck_y - 6.0, width + 12.0, room_h + 8.0, paint)
  canvas.rect(foe_x - 24.0, deck_y + 20.0, 20.0, 12.0, 0x3b4252)
  canvas.rect(foe_x - 28.0, deck_y + 17.0, 8.0, 18.0, 0x59637a)
  if foe.kind == Flagship {
    canvas.rect(foe_x - 24.0, deck_y + 48.0, 20.0, 12.0, 0x3b4252)
    canvas.rect(foe_x - 28.0, deck_y + 45.0, 8.0, 18.0, 0x59637a)
  }
}

///|
/// Standing walls of water. A returning layer grows from the sea.
fn ShipGame::draw_shield(
  self : ShipGame,
  canvas : @kit.Canvas,
  barrier : @sim.Barrier,
  limit : Int32,
  ours~ : Bool,
) -> Unit {
  let ripple = self.ripples[if ours { 0 } else { 1 }].to_double() / 16.0
  let tick = canvas.tick.to_double()
  for i in 0..<limit.max(barrier.layers) {
    let step = i.to_double() * 11.0
    let x = if ours { 392.0 + step } else { 574.0 - step }
    let full = i < barrier.layers
    let grown = if full {
      1.0
    } else if i == barrier.layers {
      barrier.refill / barrier.period.to_double()
    } else {
      0.0
    }
    let top = 302.0 - 184.0 * grown
    if grown < 1.0 {
      for k in 0..<12 {
        canvas.rect(
          x + 2.0,
          122.0 + k.to_double() * 15.0,
          2.0,
          5.0,
          @kit.sky,
          alpha=0.3,
        )
      }
    }
    for k in 0..<12 {
      let y = 118.0 + k.to_double() * 15.3
      if y >= top - 1.0 {
        let sway = @math.sin(tick / 9.0 + k.to_double() * 0.8 + i.to_double()) *
          (2.0 + ripple * 4.0)
        canvas.rect(
          x + sway,
          y,
          7.0,
          15.3,
          if full {
            @kit.mix(0x4fb4e8, 0xffffff, ripple)
          } else {
            0x3a7ea6
          },
          alpha=if full { 0.75 } else { 0.5 },
        )
      }
    }
  }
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
      @kit.bad
    } else if i < room.power {
      @kit.good
    } else {
      0x5a6480
    }
    canvas.rect(x, y, 6.0, 9.0, color)
    if i < room.damage {
      canvas.line(x, y, x + 6.0, y + 9.0, 0x3a1016)
    }
  }
}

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
  let base = @kit.mix(0x2a3348, part_color(room.part), 0.14)
  let wall = if broken { @kit.mix(base, 0x000000, 0.45) } else { base }
  canvas.rect(
    x,
    y,
    room_w,
    room_h,
    if hovered {
      @kit.lighten(wall, 0.1)
    } else {
      wall
    },
  )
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
  if room.damage > 0 {
    // Cracks spread with each broken pip.
    for i in 0..<room.damage.min(3) {
      let cx = x + 34.0 + i.to_double() * 24.0
      canvas.line(cx, y + 20.0, cx + 9.0, y + 34.0, 0x0a0d16, width=3.0)
      canvas.line(cx + 9.0, y + 34.0, cx + 2.0, y + 46.0, 0x0a0d16, width=3.0)
      canvas.line(cx + 9.0, y + 34.0, cx + 18.0, y + 41.0, 0x0a0d16)
    }
  }
  canvas.frame(x, y, room_w, room_h, 0x0d111c)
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
    canvas.rect(x + 2.0, y + room_h - 2.0 - h, room_w - 4.0, 2.0, 0xbfe6ff)
  }
  if room.hole > 0.0 {
    let size = 5.0 + room.hole / 16.0
    canvas.circle(x + room_w - 14.0, y + 32.0, size + 2.0, 0x0a0d16)
    canvas.circle(x + room_w - 14.0, y + 32.0, size, 0x2f7fd0)
    let fall = (canvas.tick % 12).to_double() * 1.6
    canvas.rect(x + room_w - 18.0, y + 34.0 + fall, 8.0, 5.0, 0xbfe6ff)
  }
  if room.fire > 0.0 {
    let flames = 1 + (room.fire / 34.0).to_int()
    canvas.rect(
      x,
      y,
      room_w,
      room_h,
      @kit.orange,
      alpha=0.1 + room.fire / 600.0,
    )
    for i in 0..<flames {
      let beat = (canvas.tick / 6 + i * 3) % 4
      let color = if beat % 2 == 0 { @kit.orange } else { @kit.gold }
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
