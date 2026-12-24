///|
/// Ice, and whatever it holds still.
let ice : Int32 = 0x9fe3ff

///|
/// The button that takes the game forward.
let go_on : Int32 = 0x3c7a4e

///|
/// The mark on a rule that has not opened yet.
let locked : (Int32, Int32) = (0, 10)

///|
fn feature_icon(feature : @sim.Feature) -> (Int32, Int32) {
  match feature {
    Orders => (30, 11)
    Bonds => (43, 13)
    Slots => (44, 16)
    Interest => (42, 4)
    Reroll => (45, 14)
    Advance => (41, 4)
    Ward => (37, 3)
  }
}

///|
/// Color says how a unit fights: blues up close, ambers from afar, violets by
/// magic. The shade tells the kinds of one craft apart.
fn kind_color(kind : @sim.Kind) -> Int32 {
  match kind {
    Shield => 0x8fb4ff
    Blade => 0xe4ecff
    Spear => 0x86dcea
    Shadow => 0xa3a8d8
    Hammer => 0xb4c6d6
    Archer => 0xffd166
    Cannon => 0xf0b080
    Crossbow => 0xfff0a0
    Flame => 0xe08cff
    Healer => 0xf5b8e8
    Frost => 0xb9b4ff
    Banner => 0xd9a0c8
    Warlord => 0xff7b6b
  }
}

///|
fn bond_color(bond : @sim.Bond) -> Int32 {
  match bond {
    Mountain => 0xd9a066
    Forest => 0x86d17c
    Harbor => 0x6cc4ff
    Steel => 0xb9cdf5
    Shot => 0xffcf70
    Spell => 0xd3a4ff
  }
}

///|
/// The figure of a unit, and the gear laid over it when the figure alone does
/// not show what it carries.
fn kind_look(kind : @sim.Kind) -> ((Int32, Int32), (Int32, Int32)?) {
  match kind {
    Shield => ((28, 0), None)
    Blade => ((26, 0), None)
    Archer => ((30, 1), Some((37, 6)))
    Spear => ((26, 3), Some((36, 3)))
    Shadow => ((24, 2), Some((34, 6)))
    Cannon => ((27, 4), Some((41, 2)))
    Flame => ((24, 5), Some((28, 11)))
    Healer => ((24, 4), Some((39, 10)))
    Hammer => ((31, 6), Some((37, 7)))
    Crossbow => ((26, 4), Some((39, 5)))
    Frost => ((24, 0), Some((36, 11)))
    Banner => ((30, 9), Some((17, 8)))
    Warlord => ((28, 3), None)
  }
}

///|
/// Draw a unit centered on a point. Enemies face left.
fn draw_piece(
  canvas : @kit.Canvas,
  kind : @sim.Kind,
  x : Double,
  y : Double,
  size~ : Double = 3.0,
  flip~ : Bool = false,
  color~ : Int32 = kind_color(kind),
  alpha~ : Double = 1.0,
) -> Unit {
  let (body, gear) = kind_look(kind)
  let half = 8.0 * size
  let lean = if gear is Some(_) {
    if flip {
      2.0 * size
    } else {
      -2.0 * size
    }
  } else {
    0.0
  }
  canvas.tile(body, x - half + lean, y - half, color, size~, alpha~, flip~)
  if gear is Some(gear) {
    let small = (size - 1.0).max(1.0)
    let left = if flip {
      x - half - size
    } else {
      x + half + size - 16.0 * small
    }
    let top = y + half - 16.0 * small
    for shift in [(-2.0, 0.0), (2.0, 0.0), (0.0, -2.0), (0.0, 2.0)] {
      canvas.tile(
        gear,
        left + shift.0,
        top + shift.1,
        @kit.night,
        size=small,
        alpha~,
        flip~,
      )
    }
    canvas.tile(gear, left, top, gear_color(kind), size=small, alpha~, flip~)
  }
}

///|
fn gear_color(kind : @sim.Kind) -> Int32 {
  match kind {
    Flame => @kit.orange
    Frost => ice
    Healer => @kit.good
    Banner => @kit.bad
    Archer | Crossbow => 0xf0dcb0
    _ => @kit.ink
  }
}

///|
/// A small square with the bond's character.
fn draw_chip(
  canvas : @kit.Canvas,
  bond : @sim.Bond,
  x : Double,
  y : Double,
  lit~ : Bool = true,
) -> Unit {
  let color = bond_color(bond)
  canvas.rect(x, y, 20.0, 20.0, if lit { color } else { 0x2a3348 })
  canvas.text(
    x + 2.0,
    y + 2.0,
    bond_name(bond),
    color=if lit { @kit.night } else { color },
  )
}

///|
fn ellipse(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  rx : Double,
  ry : Double,
  color : Int32,
  alpha~ : Double = 1.0,
) -> Unit {
  // Eight corners are enough at this size.
  let k = 0.72
  canvas.polygon(
    [
      (x - rx, y),
      (x - rx * k, y - ry * k),
      (x, y - ry),
      (x + rx * k, y - ry * k),
      (x + rx, y),
      (x + rx * k, y + ry * k),
      (x, y + ry),
      (x - rx * k, y + ry * k),
    ],
    color,
    alpha~,
  )
}

///|
/// Stars under a unit; nothing for one star, which is the normal case.
fn draw_stars(
  canvas : @kit.Canvas,
  stars : Int32,
  x : Double,
  y : Double,
) -> Unit {
  if stars < 2 {
    return
  }
  let w = stars.to_double() * 13.0
  for i in 0..<stars {
    let cx = x - w / 2.0 + i.to_double() * 13.0 + 6.5
    canvas.circle(cx, y, 7.5, @kit.night)
    star(canvas, cx, y, 7.0, @kit.gold)
  }
}

///|
/// Offsets of the ten corners of a star of radius 1, tip first. Its middle is
/// slimmer than that of the kit's star, which would fill up at this size.
let star_corners : Array[(Double, Double)] = [
  (0.0, -1.0),
  (0.24, -0.32),
  (0.95, -0.31),
  (0.38, 0.12),
  (0.59, 0.81),
  (0.0, 0.4),
  (-0.59, 0.81),
  (-0.38, 0.12),
  (-0.95, -0.31),
  (-0.24, -0.32),
]

///|
fn star(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  radius : Double,
  color : Int32,
) -> Unit {
  for i, from in star_corners {
    let to = star_corners[(i + 1) % star_corners.length()]
    canvas.polygon(
      [
        (x, y),
        (x + from.0 * radius, y + from.1 * radius),
        (x + to.0 * radius, y + to.1 * radius),
      ],
      color,
    )
  }
}
