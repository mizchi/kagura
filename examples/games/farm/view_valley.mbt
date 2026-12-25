///|
/// The valley greens as the days pass: blossom, new leaf, then full summer.
fn grass_color(day : Int32) -> Int32 {
  @kit.mix(0x86b85c, 0x4f9444, day.to_double() / @sim.last_day.to_double())
}

///|
fn tree_color(day : Int32, x : Int32, y : Int32) -> Int32 {
  if (x * 5 + y * 3) % 3 == 0 {
    0x2f7040
  } else if day <= 3 + (x + y * 2) % 4 {
    0xffb7cf
  } else {
    @kit.mix(0x86c95a, 0x3f8a45, (day - 4).to_double() / 6.0)
  }
}

///|
fn Farm::draw_valley(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  for cell in 0..<@sim.grid.size() {
    let (x, y) = @sim.grid.place(cell)
    let (left, top) = board.corner(x, y)
    self.draw_ground(canvas, x, y)
    if @sim.ground(x, y) == Tree {
      let color = tree_color(world.day, x, y)
      stamp(canvas, (4, 2), left + 4.0, top + 2.0, color)
    }
    if world.has_grass(x, y) {
      let sway = if (canvas.tick / 20 + x) % 2 == 0 { 0.0 } else { 1.0 }
      stamp(canvas, (0, 2), left + 4.0 + sway, top + 4.0, 0xe6ff9a)
    }
  }
  self.draw_buildings(canvas)
}

///|
fn Farm::draw_ground(
  self : Farm,
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
) -> Unit {
  let (left, top) = board.corner(x, y)
  let size = board.cell
  match @sim.ground(x, y) {
    Path => {
      canvas.rect(left, top, size, size, 0xcdab72)
      canvas.tile((1, 0), left + 4.0, top + 4.0, 0xb8935a)
    }
    Pond => {
      canvas.rect(left, top, size, size, 0x4aa3d6)
      let drift = ((canvas.tick / 12 + x * 9 + y * 5) % 24).to_double()
      canvas.rect(left + drift, top + 12.0, 12.0, 2.0, 0x9ddcf5)
      canvas.rect(left + 26.0 - drift, top + 28.0, 10.0, 2.0, 0x9ddcf5)
    }
    Cliff | MineMouth => {
      canvas.rect(left, top, size, size, 0x8b8478)
      canvas.tile((2, 0), left + 4.0, top + 4.0, 0x716a60)
    }
    Soil => self.draw_plot(canvas, x, y)
    _ => {
      let day = self.world.day
      let grass = grass_color(day)
      let shade = if (x + y) % 2 == 0 {
        grass
      } else {
        @kit.darken(grass, 0.05)
      }
      canvas.rect(left, top, size, size, shade)
      let speck = (x * 7 + y * 13) % 6
      if speck == 0 {
        let blade = @kit.lighten(grass, 0.18)
        canvas.tile((5, 0), left + 4.0, top + 4.0, blade)
      } else if speck == 3 && day < 9 {
        canvas.circle(left + 12.0, top + 26.0, 2.5, 0xffffff)
        canvas.circle(left + 27.0, top + 13.0, 2.5, 0xffe27a)
      }
    }
  }
}

///|
fn Farm::draw_plot(
  self : Farm,
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
) -> Unit {
  let plot = self.world.plot(x, y)
  let (left, top) = board.corner(x, y)
  let size = board.cell
  if !plot.tilled {
    canvas.rect(left, top, size, size, 0xa9855a)
    if (x * 3 + y * 5) % 4 == 0 {
      canvas.tile((5, 0), left + 4.0, top + 4.0, 0x8fae5c)
    }
    canvas.frame(left, top, size, size, 0x9a784e, line=1.0)
    return
  }
  let soil = if plot.wet { 0x4c3322 } else { 0x7d5535 }
  canvas.rect(left, top, size, size, @kit.darken(soil, 0.25))
  canvas.rect(left + 1.0, top + 1.0, size - 2.0, size - 2.0, soil)
  for row in 0..<3 {
    let y = top + 8.0 + row.to_double() * 11.0
    canvas.rect(left + 4.0, y, size - 8.0, 3.0, @kit.darken(soil, 0.2))
  }
  let (cx, cy) = board.center(x, y)
  if plot.sprinkler {
    draw_sprinkler(canvas, cx, cy)
  } else if plot.crop is None {
    // For the first two mornings, point at where seeds go.
    if self.world.day <= 2 &&
      self.hand is Seed(crop) &&
      self.world.seed_count(crop) > 0 &&
      canvas.tick / 20 % 2 == 0 {
      canvas.frame(left + 3.0, top + 3.0, size - 6.0, size - 6.0, 0xffe9a0)
    }
  } else {
    draw_plant(canvas, plot, cx, cy)
    if plot.thirsty() && canvas.tick / 24 % 3 != 0 {
      // A drop over whatever still needs water.
      canvas.circle(left + 33.0, top + 9.0, 5.0, 0x12304a)
      canvas.circle(left + 33.0, top + 9.0, 3.5, @kit.sky)
      canvas.rect(left + 32.0, top + 3.0, 2.0, 4.0, @kit.sky)
    }
  }
}

///|
/// A two-by-two building: a filled silhouette, then the drawing on top.
fn draw_house(
  canvas : @kit.Canvas,
  at : (Int32, Int32),
  tile : (Int32, Int32),
  wall : Int32,
  line : Int32,
) -> Unit {
  let (left, top) = board.corner(at.0, at.1)
  canvas.rect(left + 6.0, top + 30.0, 68.0, 48.0, wall)
  canvas.polygon(
    [
      (left + 2.0, top + 38.0),
      (left + 40.0, top + 2.0),
      (left + 78.0, top + 38.0),
    ],
    wall,
  )
  canvas.tile(tile, left, top, line, size=5.0)
}

///|
/// A small sign that names a building.
fn draw_sign(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  text : String,
) -> Unit {
  let w = @kit.text_width(text) + 10.0
  canvas.rect(x - w / 2.0, y, w, 20.0, 0x3a2a1c)
  canvas.frame(x - w / 2.0, y, w, 20.0, 0x7b5b3b, line=1.0)
  canvas.text(x, y + 2.0, text, align=Center, color=@kit.ink)
}

///|
/// What cannot be used yet is gray, and its sign says so.
fn Farm::draw_buildings(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  draw_house(canvas, house, (4, 20), 0x7c3b34, 0xffd9b0)
  draw_sign(canvas, 128.0, 146.0, "家")
  let (wall, line, name) = if world.shop_open() {
    (0x2f5c7a, 0xcdeeff, "店")
  } else {
    (0x4a5258, 0x98a4ac, "店 明日から")
  }
  draw_house(canvas, (12, 6), (5, 20), wall, line)
  draw_sign(canvas, 528.0, 266.0, name)
  let (wall, line, name) = if world.coop {
    (0x8a5a2b, 0xffe1a8, "鶏小屋")
  } else {
    (0x5d5a4e, 0xa09b8a, "空き小屋")
  }
  draw_house(canvas, (7, 1), (2, 21), wall, line)
  self.draw_pen(canvas)
  draw_sign(canvas, 328.0, 146.0, name)
  draw_mine_mouth(canvas, world.day >= @sim.mine_opens)
}

///|
/// The pen beside the coop, with the hens and the eggs waiting there.
fn Farm::draw_pen(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (left, top) = board.corner(9, 1)
  let (w, h) = (board.cell * 3.0, board.cell * 2.0)
  canvas.rect(left, top, w, h, if world.coop { 0xc4b06a } else { 0x7f8f55 })
  for rail in [0.0, 70.0] {
    canvas.rect(left, top + rail + 2.0, w, 3.0, 0xd9bd86)
    canvas.rect(left, top + rail + 8.0, w, 3.0, 0xb8955e)
    for i in 0..<7 {
      let x = left + i.to_double() * 19.0
      canvas.rect(x, top + rail - 3.0, 5.0, 16.0, 0xe9d3a0)
    }
  }
  for i in 0..<world.hens {
    let hop = if (canvas.tick / 9 + i * 3) % 8 == 0 { 3.0 } else { 0.0 }
    let x = left + 6.0 + (i % 2).to_double() * 56.0 + (i / 2).to_double() * 24.0
    let y = top + 6.0 + (i / 2).to_double() * 24.0 - hop
    stamp(canvas, (26, 7), x, y, 0xfffaf0, flip=(canvas.tick / 90 + i) % 2 == 0)
    // Still to be fed today.
    if i >= world.fed && canvas.tick / 24 % 2 == 0 {
      canvas.tile((35, 13), x + 16.0, y - 8.0, @kit.orange, size=1.0)
    }
  }
  if world.eggs > 0 {
    stamp(canvas, (34, 17), left - 20.0, top + 46.0, 0xfff2d6)
  }
}

///|
fn draw_mine_mouth(canvas : @kit.Canvas, open : Bool) -> Unit {
  let (x, y) = board.center(15, 1)
  canvas.circle(x, y + 2.0, 19.0, 0x1c1814)
  canvas.rect(x - 19.0, y + 2.0, 38.0, 18.0, 0x1c1814)
  if open {
    canvas.tile((7, 3), x - 18.0, y - 12.0, 0xb98a4e)
    canvas.tile((7, 3), x - 14.0, y - 12.0, 0xb98a4e, flip=true)
  } else {
    stamp(canvas, (20, 5), x - 16.0, y - 12.0, 0xb5ada0)
  }
  draw_sign(
    canvas,
    x,
    y - 40.0,
    if open {
      "鉱山"
    } else {
      "鉱山 3日目から"
    },
  )
}

///|
/// Evening light over the valley, and rain.
fn Farm::draw_sky(self : Farm, canvas : @kit.Canvas) -> Unit {
  fn wash(color : Int32, alpha : Double) {
    canvas.rect(board.x, board.y, board.width(), board.height(), color, alpha~)
  }

  if self.world.raining() {
    wash(0x24405e, 0.26)
    for i in 0..<46 {
      let x = board.x + ((i * 137 + canvas.tick * 2) % 708).to_double()
      let y = board.y + ((i * 71 + canvas.tick * 9) % 420).to_double()
      canvas.line(x + 6.0, y, x, y + 14.0, 0xcfe8ff, width=1.5, alpha=0.5)
    }
  }
  let hour = self.world.minute.to_double() / 60.0
  if hour > 15.0 {
    wash(0xff8a3c, ((hour - 15.0) * 0.06).min(0.16))
  }
  if hour > 17.5 {
    wash(0x101a45, ((hour - 17.5) * 0.17).min(0.42))
  }
}
