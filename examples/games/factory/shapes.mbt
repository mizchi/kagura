///|
/// Points of a polygon given as offsets from a center, in units of `size`.
fn around(
  x : Double,
  y : Double,
  size : Double,
  offsets : Array[(Double, Double)],
) -> Array[(Double, Double)] {
  offsets.map(offset => (x + offset.0 * size, y + offset.1 * size))
}

///|
let lump : Array[(Double, Double)] = [
  (-0.95, 0.1),
  (-0.55, -0.75),
  (0.25, -0.9),
  (0.95, -0.25),
  (0.8, 0.6),
  (0.05, 0.9),
  (-0.7, 0.7),
]

///|
/// One item, about `size * 2` pixels across. Shape as well as color tells them
/// apart.
fn draw_item(
  canvas : @kit.Canvas,
  item : @sim.Item,
  x : Double,
  y : Double,
  size~ : Double = 8.0,
) -> Unit {
  match item {
    IronOre => draw_ore(canvas, x, y, size, 0x8fa6c4, 0xdbe6f5)
    CopperOre => draw_ore(canvas, x, y, size, 0xd07a42, 0xffc79a)
    Coal => {
      canvas.polygon(around(x, y, size, lump), 0x9a9db0)
      canvas.polygon(around(x, y, size * 0.8, lump), 0x24252d)
      let (left, top) = (x - size * 0.35, y - size * 0.4)
      canvas.rect(left, top, size * 0.4, size * 0.25, 0x7b7e92)
    }
    IronPlate => draw_plate(canvas, x, y, size, 0xc4d0e0)
    CopperPlate => draw_plate(canvas, x, y, size, 0xf09a5c)
    Gear => {
      draw_gear(canvas, x, y, size, 0.2, @kit.gold)
      canvas.circle(x, y, size * 0.32, 0x5b4718)
    }
    Motor => draw_motor(canvas, x, y, size)
    Clock => {
      canvas.circle(x, y, size, @kit.gold)
      canvas.circle(x, y, size * 0.76, @kit.ink)
      canvas.line(x, y, x, y - size * 0.6, @kit.night, width=size * 0.2)
      canvas.line(x, y, x + size * 0.45, y, @kit.night, width=size * 0.2)
    }
  }
}

///|
fn draw_ore(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
  color : Int32,
  light : Int32,
) -> Unit {
  canvas.polygon(around(x, y, size, lump), @kit.darken(color, 0.45))
  canvas.polygon(around(x, y - size * 0.1, size * 0.82, lump), color)
  canvas.rect(x - size * 0.4, y - size * 0.5, size * 0.45, size * 0.35, light)
  canvas.rect(x + size * 0.15, y, size * 0.35, size * 0.3, light)
}

///|
fn draw_plate(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
  color : Int32,
) -> Unit {
  let (w, h) = (size * 1.9, size * 1.15)
  let (left, top) = (x - w / 2.0, y - h / 2.0)
  canvas.rect(left, top + size * 0.2, w, h, @kit.darken(color, 0.5))
  canvas.rect(left, top - size * 0.1, w, h, color)
  let shine = @kit.lighten(color, 0.5)
  canvas.rect(left + size * 0.2, top + size * 0.1, w * 0.5, size * 0.2, shine)
}

///|
fn draw_motor(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
) -> Unit {
  let top = y - size * 0.7
  let shaft = (x + size * 0.5, y - size * 0.2)
  canvas.rect(shaft.0, shaft.1, size * 0.6, size * 0.4, @kit.ink)
  canvas.rect(x - size * 0.95, top, size * 1.5, size * 1.4, 0x5f7ae0)
  for i in 0..<3 {
    let left = x - size * 0.75 + i.to_double() * size * 0.42
    canvas.rect(left, top, size * 0.2, size * 1.4, 0xaebcff)
  }
}

///|
fn draw_gear(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  radius : Double,
  turn : Double,
  color : Int32,
) -> Unit {
  let teeth = 8
  for i in 0..<teeth {
    let angle = turn + i.to_double() / teeth.to_double() * @math.PI * 2.0
    let (cx, cy) = (@math.cos(angle), @math.sin(angle))
    canvas.line(
      x + cx * radius * 0.5,
      y + cy * radius * 0.5,
      x + cx * radius,
      y + cy * radius,
      color,
      width=radius * 0.34,
    )
  }
  canvas.circle(x, y, radius * 0.76, color)
}

///|
fn draw_bolt(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
  color : Int32,
) -> Unit {
  canvas.polygon(
    around(x, y, size, [(0.25, -1.0), (-0.6, 0.15), (0.05, 0.15)]),
    color,
  )
  canvas.polygon(
    around(x, y, size, [(-0.05, -0.15), (0.6, -0.15), (-0.25, 1.0)]),
    color,
  )
}

///|
/// The state of a machine: a color and a shape.
fn draw_mark(
  canvas : @kit.Canvas,
  mark : @sim.Mark,
  x : Double,
  y : Double,
) -> Unit {
  let color = mark_color(mark)
  canvas.circle(x, y, 7.0, @kit.night)
  match mark {
    Working =>
      canvas.polygon(
        around(x, y, 5.0, [(-0.6, -0.9), (0.9, 0.0), (-0.6, 0.9)]),
        color,
      )
    Hungry => {
      canvas.polygon(
        around(x, y, 5.0, [(-0.8, -0.95), (0.8, -0.95), (0.0, 0.05)]),
        color,
      )
      canvas.polygon(
        around(x, y, 5.0, [(-0.8, 0.95), (0.8, 0.95), (0.0, -0.05)]),
        color,
      )
    }
    Stuck => canvas.rect(x - 4.0, y - 4.0, 8.0, 8.0, color)
    Dim => draw_bolt(canvas, x, y, 6.0, color)
  }
}

///|
/// A triangle on the edge of a cell, pointing out of it.
fn draw_exit(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  direction : Int32,
  color : Int32,
) -> Unit {
  let (dx, dy) = @sim.steps[direction]
  let (dx, dy) = (dx.to_double(), dy.to_double())
  fn corner(along : Double, across : Double) -> (Double, Double) {
    (x + dx * along - dy * across, y + dy * along + dx * across)
  }

  canvas.polygon(
    [corner(20.0, 0.0), corner(11.0, 8.0), corner(11.0, -8.0)],
    @kit.night,
  )
  canvas.polygon(
    [corner(18.0, 0.0), corner(12.0, 5.5), corner(12.0, -5.5)],
    color,
  )
}

///|
fn kind_tile(kind : @sim.Kind) -> (Int32, Int32) {
  match kind {
    Miner => (43, 5)
    Furnace => (15, 10)
    Assembler => (15, 11)
    Generator => (31, 11)
  }
}

///|
/// The face of a machine, for the board, the palette and the cards. `spin` turns
/// the moving part; `lit` says whether it is at work.
fn draw_face(
  canvas : @kit.Canvas,
  kind : @sim.Kind,
  product : @sim.Item,
  x : Double,
  y : Double,
  spin : Double,
  lit : Bool,
) -> Unit {
  let color = kind_color(kind)
  canvas.rect(x - 16.0, y - 14.0, 33.0, 32.0, 0x000000, alpha=0.35)
  canvas.rect(x - 17.0, y - 17.0, 34.0, 33.0, @kit.darken(color, 0.3))
  canvas.rect(x - 17.0, y - 17.0, 34.0, 29.0, color)
  canvas.rect(x - 17.0, y - 17.0, 34.0, 2.0, @kit.lighten(color, 0.4))
  match kind {
    Miner => {
      let bob = if lit { (@math.sin(spin * 4.0) * 2.0).round() } else { 0.0 }
      canvas.tile(kind_tile(Miner), x - 16.0, y - 18.0 + bob, 0xffe6b8)
    }
    Furnace => {
      canvas.circle(x, y - 1.0, 13.0, 0x35160f)
      let flame = if !lit {
        0x7a4f45
      } else if @math.sin(spin * 5.0) > 0.0 {
        0xffb347
      } else {
        0xff8a3c
      }
      canvas.tile(kind_tile(Furnace), x - 16.0, y - 18.0, flame)
    }
    Assembler => {
      draw_gear(canvas, x, y - 2.0, 15.0, spin, 0x9fb6d6)
      canvas.circle(x, y - 2.0, 10.0, 0x1f2f47)
      draw_item(canvas, product, x, y - 2.0, size=7.0)
    }
    Generator => {
      canvas.circle(x, y - 2.0, 13.0, 0x2b2148)
      if lit {
        canvas.ring(x, y - 2.0, 13.0, @kit.gold, alpha=0.7)
      }
      draw_bolt(
        canvas,
        x,
        y - 2.0,
        11.0,
        if lit {
          @kit.gold
        } else {
          0x7a7192
        },
      )
    }
  }
}
