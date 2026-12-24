///|
/// Where the ground begins.
let horizon : Double = 352.0

///|
let star_white : Int32 = 0xfff0b8

///|
let star_blue : Int32 = 0x86d0ff

///|
/// Where the stardust of a kind is handed over.
fn delivery_point(good : @sim.Good) -> (Double, Double) {
  match good {
    Helper => (104.0, 362.0)
    Balloon => (80.0, 300.0)
    Skiff => (46.0, 270.0)
    Mill => (236.0, 330.0)
    _ => (60.0, 330.0)
  }
}

///|
fn Workshop::draw_scene(self : Workshop, canvas : @kit.Canvas) -> Unit {
  self.draw_sky(canvas)
  self.draw_lighthouse(canvas)
  self.draw_ground(canvas)
  self.draw_fleet(canvas)
  self.draw_mill(canvas)
  self.draw_helpers(canvas)
  self.draw_ship(canvas)
  self.draw_stars(canvas)
  for cast in self.casts {
    let age = cast.age.to_double() / 16.0
    let radius = cast.radius * (1.0 - age * 0.5)
    canvas.ring(cast.x, cast.y, radius, cast.color, width=3.0, alpha=1.0 - age)
    draw_mesh(canvas, cast.x, cast.y, radius, cast.color, 0.6 * (1.0 - age))
  }
}

///|
/// Night, warming at the horizon as a dawn becomes worth taking.
fn Workshop::draw_sky(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let ready = if world.can_dawn() {
    (world.new_seeds().to_double() / 16.0).min(0.7)
  } else {
    0.0
  }
  let light = (self.dawn_light.to_double() / 60.0).min(1.0)
  for band in 0..<11 {
    let part = band.to_double() / 10.0
    let night = @kit.mix(0x0c1230, 0x2b3b70, part)
    let warm = @kit.mix(0x3a3f78, 0xf2a66b, part)
    let glow = (ready * part * part).max(light)
    canvas.rect(
      0.0,
      band.to_double() * 32.0,
      616.0,
      32.0,
      @kit.mix(night, warm, glow),
    )
  }
  // Far stars that cannot be caught: single dim pixels.
  for i in 0..<60 {
    let x = (i * 97 % 611).to_double()
    let y = (i * 61 % 331).to_double()
    canvas.rect(
      x,
      y,
      2.0,
      2.0,
      0x8fa0d8,
      alpha=if (canvas.tick / 40 + i) % 5 == 0 { 0.2 } else { 0.45 },
    )
  }
  canvas.circle(420.0, 60.0, 24.0, 0xe9e4c8)
  canvas.circle(410.0, 54.0, 5.0, 0xcfc9a8)
  canvas.circle(427.0, 68.0, 7.0, 0xcfc9a8)
  if world.done() {
    self.draw_beam(canvas)
  }
}

///|
fn Workshop::draw_ground(self : Workshop, canvas : @kit.Canvas) -> Unit {
  canvas.rect(0.0, horizon, 616.0, scene_h - horizon, 0x26402f)
  canvas.rect(0.0, horizon, 616.0, 5.0, 0x3b6247)
  for i in 0..<26 {
    let x = (i * 83 % 590).to_double()
    let y = horizon + 12.0 + (i * 37 % 54).to_double()
    canvas.tile((5 + i % 2, 0), x, y, 0x36583f, size=1.0)
  }
  // The workshop: everything is brought here.
  canvas.rect(20.0, 312.0, 74.0, 52.0, 0x6b4a35)
  canvas.rect(20.0, 312.0, 74.0, 4.0, 0x4d3425)
  canvas.polygon([(10.0, 314.0), (57.0, 276.0), (104.0, 314.0)], 0xa65a48)
  canvas.rect(28.0, 270.0, 14.0, 30.0, 0x57403a)
  canvas.rect(66.0, 332.0, 20.0, 32.0, 0x33231a)
  let busy = self.world.rush > 0 && canvas.tick / 8 % 2 == 0
  canvas.rect(30.0, 326.0, 24.0, 18.0, if busy { @kit.gold } else { 0xffd98a })
  canvas.rect(41.0, 326.0, 2.0, 18.0, 0x6b4a35)
  // Smoke while anything is working.
  if self.world.machine_rate() > 0.0 {
    for i in 0..<3 {
      let age = ((canvas.tick + i * 40) % 120).to_double() / 120.0
      canvas.circle(
        35.0 + age * 14.0,
        266.0 - age * 34.0,
        3.0 + age * 5.0,
        0xaab4d0,
        alpha=0.35 * (1.0 - age),
      )
    }
  }
}

///|
/// 0 at home, 1 at the far end, 0 again.
fn there_and_back(trip : Double) -> Double {
  @math.sin(trip * @math.PI)
}

///|
fn Workshop::draw_helpers(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let trips = self.world.trips[0]
  for slot, trip in trips {
    let far = 60.0 + (slot * 71 % 300).to_double()
    let y = horizon + 4.0 + (slot * 29 % 44).to_double()
    let walk = if trip < 0.5 { trip * 2.0 } else { 2.0 - trip * 2.0 }
    let x = 88.0 + far * walk
    let step = if (canvas.tick / 6 + slot) % 2 == 0 { 0.0 } else { -2.0 }
    if trip < 0.5 {
      small_star(canvas, 104.0 + far, y + 26.0, 5.0, star_white)
    }
    canvas.tile((25, 4), x, y + step, 0xffd9a0, flip=trip < 0.5)
    if trip >= 0.5 {
      small_star(canvas, x + 16.0, y - 6.0 + step, 6.0, star_white)
    }
  }
}

///|
fn Workshop::draw_fleet(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  for slot, trip in world.trips[1] {
    let go = there_and_back(trip)
    let height = 120.0 + (slot * 53 % 130).to_double()
    let x = 78.0 + go * (110.0 + (slot * 67 % 190).to_double())
    let y = 290.0 -
      height * (go * 1.7).min(1.0) +
      @math.sin(canvas.tick.to_double() * 0.04 + slot.to_double()) * 3.0
    let color = [0xe8705f, 0xe8a75f, 0x7fb86a, 0x6a9fd8, 0xb57fd0][slot % 5]
    draw_balloon(canvas, x, y, color, 1.0)
    if trip > 0.5 {
      small_star(canvas, x, y + 20.0, 6.0, star_white)
    }
  }
  for slot, trip in world.trips[2] {
    let go = there_and_back(trip)
    let x = 50.0 + go * (250.0 + (slot * 59 % 120).to_double())
    let y = 262.0 -
      (90.0 + (slot * 47 % 110).to_double()) * (go * 1.4).min(1.0) +
      @math.sin(canvas.tick.to_double() * 0.05 + slot.to_double() * 2.0) * 3.0
    let ahead = if trip < 0.5 { 1.0 } else { -1.0 }
    draw_boat(canvas, x, y, ahead, 0x4f86b8, 0xe6f4ff, 1.0)
    if trip > 0.5 {
      small_star(canvas, x - 8.0, y - 4.0, 6.0, star_blue)
      small_star(canvas, x + 5.0, y - 5.0, 7.0, star_white)
    }
  }
}

///|
fn draw_balloon(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  color : Int32,
  size : Double,
) -> Unit {
  canvas.circle(x, y, 15.0 * size, color)
  canvas.rect(
    x - 5.0 * size,
    y - 14.0 * size,
    10.0 * size,
    28.0 * size,
    @kit.lighten(color, 0.35),
  )
  for side in [-1.0, 1.0] {
    canvas.line(
      x + side * 10.0 * size,
      y + 11.0 * size,
      x + side * 5.0 * size,
      y + 24.0 * size,
      0xcbb890,
      width=1.0,
    )
  }
  canvas.rect(
    x - 7.0 * size,
    y + 22.0 * size,
    14.0 * size,
    9.0 * size,
    0x8a6240,
  )
}

///|
fn draw_boat(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  ahead : Double,
  hull : Int32,
  sail : Int32,
  size : Double,
) -> Unit {
  canvas.polygon(
    [
      (x - 20.0 * size, y),
      (x + 20.0 * size, y),
      (x + 13.0 * size, y + 11.0 * size),
      (x - 13.0 * size, y + 11.0 * size),
    ],
    hull,
  )
  canvas.rect(x - 1.0, y - 26.0 * size, 2.0, 26.0 * size, 0xd9c7a0)
  canvas.polygon(
    [
      (x, y - 26.0 * size),
      (x, y - 4.0 * size),
      (x + ahead * 17.0 * size, y - 6.0 * size),
    ],
    sail,
  )
}

///|
/// A wheel that lifts stardust out of the Milky Way.
fn Workshop::draw_mill(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  if world.count(Mill) == 0 {
    return
  }
  let (x, y) = (236.0, 330.0)
  // The stream it is fed by.
  for i in 0..<16 {
    let fall = ((i * 23 + canvas.tick * 3) % 368).to_double() - 40.0
    let sway = @math.sin(fall * 0.02 + i.to_double()) * 7.0
    if fall > 0.0 && fall < 300.0 {
      canvas.rect(x + 28.0 + sway, fall, 3.0, 7.0, 0xc79bff, alpha=0.6)
    }
  }
  canvas.polygon(
    [(x - 6.0, y), (x + 6.0, y), (x + 26.0, y + 46.0), (x - 26.0, y + 46.0)],
    0x5a4066,
  )
  let speed = if world.rush > 0 { 0.09 } else { 0.045 }
  let turn = canvas.tick.to_double() * speed
  canvas.ring(x, y, 38.0, 0xa77fd6, width=5.0)
  for i in 0..<8 {
    let angle = turn + i.to_double() * @math.PI / 4.0
    let (cx, cy) = (@math.cos(angle), @math.sin(angle))
    canvas.line(x, y, x + cx * 38.0, y + cy * 38.0, 0xa77fd6, width=2.0)
    canvas.rect(x + cx * 38.0 - 5.0, y + cy * 38.0 - 5.0, 10.0, 10.0, 0xd9b8ff)
  }
  canvas.circle(x, y, 7.0, @kit.gold)
}

///|
/// In port, leaving, or coming back. In between only the counter tells of it.
fn Workshop::draw_ship(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  if !world.has_ship() {
    return
  }
  let bob = @math.sin(canvas.tick.to_double() * 0.05) * 2.0
  let (x, y, ahead) = match world.voyage {
    None => (pier_x, pier_y - 6.0 + bob, -1.0)
    Some(voyage) => {
      let gone = (voyage.total - voyage.left).to_double()
      let away = (gone.min(voyage.left.to_double()) / 150.0).min(1.0)
      let ahead = if gone < voyage.left.to_double() { -1.0 } else { 1.0 }
      (pier_x - away * away * 330.0, pier_y - 6.0 + bob - away * 330.0, ahead)
    }
  }
  if y > -20.0 {
    draw_boat(canvas, x, y, ahead, 0xb5773f, 0xffe08a, 1.3)
  }
}

///|
/// Four thin points around a bright middle.
fn small_star(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
  color : Int32,
) -> Unit {
  let thin = size * 0.32
  canvas.polygon(
    [(x, y - size), (x + thin, y), (x, y + size), (x - thin, y)],
    color,
  )
  canvas.polygon(
    [(x - size, y), (x, y - thin), (x + size, y), (x, y + thin)],
    color,
  )
}

///|
fn Workshop::draw_stars(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let stars = self.world.stars
  let pulse = @math.sin(canvas.tick.to_double() * 0.12) * 1.5
  for star in stars {
    if star.kind == Meteor {
      canvas.polygon(
        [
          (star.x, star.y - 6.0),
          (star.x, star.y + 6.0),
          (star.x - 80.0, star.y - 10.0),
        ],
        @kit.gold,
        alpha=0.5,
      )
      canvas.circle(star.x, star.y, 14.0, @kit.gold, alpha=0.4)
      small_star(canvas, star.x, star.y, 15.0, 0xffffff)
    }
  }
  // One pass per color keeps this to a few draw commands.
  for kind in [@sim.StarKind::White, Blue] {
    let color = if kind == Blue { star_blue } else { star_white }
    let size = if kind == Blue { 13.0 } else { 10.0 }
    for star in stars {
      if star.kind == kind {
        canvas.circle(star.x, star.y, size + 1.0, color, alpha=0.16)
      }
    }
    for star in stars {
      if star.kind == kind {
        small_star(canvas, star.x, star.y, size + pulse, color)
      }
    }
  }
}

///|
/// Crossed strings inside a round net.
fn draw_mesh(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  radius : Double,
  color : Int32,
  alpha : Double,
) -> Unit {
  for i in -2..<3 {
    let off = i.to_double() * radius * 0.36
    let half = (radius * radius - off * off).max(0.0).sqrt()
    canvas.line(x - half, y + off, x + half, y + off, color, width=1.0, alpha~)
    canvas.line(x + off, y - half, x + off, y + half, color, width=1.0, alpha~)
  }
}

///|
/// The net under the pointer, and what it would bring in.
fn Workshop::draw_net(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (px, py) = canvas.pointer()
  let found = world.preview(px - scene_x, py - scene_y)
  let radius = world.net_radius()
  let good = found.count >= @sim.chain_catch
  let ready = world.winding == 0
  let color = if !ready {
    0x7d88a8
  } else if good || found.meteors > 0 {
    @kit.gold
  } else {
    @kit.ink
  }
  canvas.circle(px, py, radius, color, alpha=0.08)
  canvas.ring(px, py, radius, color, width=if good { 3.0 } else { 2.0 })
  draw_mesh(canvas, px, py, radius, color, 0.25)
  if !ready {
    let wound = 1.0 - world.winding.to_double() / world.net_ticks().to_double()
    canvas.bar(px - 20.0, py + radius + 6.0, 40.0, 4.0, wound, @kit.sky)
  }
  if found.count > 0 {
    let above = py - radius - 20.0
    canvas.text(
      px,
      if above < 48.0 {
        py + radius + 12.0
      } else {
        above
      },
      "\{found.count}個 +\{amount(found.gain)}",
      align=Center,
      color~,
    )
  }
}
