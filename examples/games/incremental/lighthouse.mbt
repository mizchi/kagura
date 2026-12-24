///|
/// Center of the lighthouse, in the scene.
let tower_x : Double = 540.0

///|
let floor_height : Double = 38.0

///|
/// Where the ship ties up, beside the third part of the lighthouse.
let pier_x : Double = 470.0

///|
let pier_y : Double = 262.0

///|
/// Top edge of a part of the lighthouse.
fn tower_top(floor : Int32) -> Double {
  horizon + 14.0 - floor.to_double() * floor_height
}

///|
fn Workshop::draw_beam(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let y = tower_top(6) + 18.0
  let glow = (self.ended.to_double() / 60.0).min(1.0)
  for side in 0..<2 {
    let angle = canvas.tick.to_double() * 0.012 + side.to_double() * @math.PI
    for part in 0..<3 {
      let spread = 0.1 + part.to_double() * 0.06
      canvas.polygon(
        [(tower_x, y), clip_ray(y, angle - spread), clip_ray(y, angle + spread)],
        0xfff0b8,
        alpha=0.16 * glow,
      )
    }
  }
}

///|
/// The point where a ray from the lamp leaves the sky.
fn clip_ray(y : Double, angle : Double) -> (Double, Double) {
  let (dx, dy) = (@math.cos(angle), @math.sin(angle))
  let across = if dx > 0.001 {
    (@sim.sky_width - tower_x) / dx
  } else if dx < -0.001 {
    tower_x / (0.0 - dx)
  } else {
    1.0e6
  }
  let down = if dy > 0.001 {
    (horizon - y) / dy
  } else if dy < -0.001 {
    y / (0.0 - dy)
  } else {
    1.0e6
  }
  let far = across.min(down)
  (tower_x + dx * far, y + dy * far)
}

///|
fn Workshop::draw_lighthouse(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  for floor in 1..<(world.floor + 1) {
    draw_part(canvas, floor, world.done())
  }
  if world.done() {
    return
  }
  // The next part, filling up with the stardust in hand.
  let next = world.floor + 1
  let w = part_width(next)
  let y = tower_top(next)
  let full = (world.dust / @sim.floors[world.floor]).min(1.0)
  let color = if world.floor_problem() == "" { @kit.gold } else { 0xb8c4e8 }
  canvas.rect(
    tower_x - w / 2.0,
    y + floor_height * (1.0 - full),
    w,
    floor_height * full,
    color,
    alpha=0.3,
  )
  canvas.frame(
    tower_x - w / 2.0,
    y,
    w,
    floor_height,
    color,
    line=1.0,
    alpha=0.8,
  )
}

///|
fn part_width(floor : Int32) -> Double {
  match floor {
    4 => 92.0
    5 => 48.0
    6 => 54.0
    7 => 60.0
    _ => 100.0 - floor.to_double() * 8.0
  }
}

///|
let pale_stone : Int32 = 0xd8d3c4

///|
let red_stone : Int32 = 0xb7584c

///|
let wood : Int32 = 0x8a6240

///|
let dark_blue : Int32 = 0x35506e

///|
/// A finished part of the lighthouse. Its lamp is `lit` once all are built.
fn draw_part(canvas : @kit.Canvas, floor : Int32, lit : Bool) -> Unit {
  let y = tower_top(floor)
  match floor {
    1 | 2 | 3 => draw_masonry(canvas, floor, y)
    4 => draw_lookout(canvas, y)
    5 => draw_lens(canvas, y)
    6 => draw_lamp_room(canvas, y, lit)
    _ => draw_roof(canvas, y)
  }
}

///|
/// The walls at the bottom, with the door in the first and the pier on the
/// third.
fn draw_masonry(canvas : @kit.Canvas, floor : Int32, y : Double) -> Unit {
  let (x, h) = (tower_x, floor_height)
  let below = part_width(floor) / 2.0
  let above = below - 4.0
  let stone = if floor % 2 == 1 { pale_stone } else { red_stone }
  canvas.polygon(
    [(x - above, y), (x + above, y), (x + below, y + h), (x - below, y + h)],
    stone,
  )
  canvas.polygon(
    [
      (x + above * 0.5, y),
      (x + above, y),
      (x + below, y + h),
      (x + below * 0.5, y + h),
    ],
    @kit.darken(stone, 0.2),
  )
  if floor == 1 {
    canvas.rect(x - 9.0, y + 10.0, 18.0, h - 10.0, 0x4d3425)
  } else {
    canvas.rect(x - 5.0, y + 10.0, 10.0, 16.0, 0xffd98a)
  }
  if floor == 3 {
    let wall = x - below
    canvas.rect(pier_x - 24.0, y + 20.0, wall - pier_x + 28.0, 5.0, wood)
    canvas.line(pier_x - 10.0, y + 25.0, wall, y + h, wood)
  }
}

///|
fn draw_lookout(canvas : @kit.Canvas, y : Double) -> Unit {
  let w = part_width(4)
  let left = tower_x - w / 2.0
  canvas.rect(tower_x - 32.0, y + 12.0, 64.0, floor_height - 12.0, red_stone)
  canvas.rect(left, y + 6.0, w, 8.0, pale_stone)
  for i in 0..<9 {
    let x = left + 2.0 + i.to_double() * 11.0
    canvas.rect(x, y - 4.0, 3.0, 10.0, pale_stone)
  }
}

///|
fn draw_lens(canvas : @kit.Canvas, y : Double) -> Unit {
  let middle = y + floor_height / 2.0
  canvas.rect(tower_x - 24.0, y, 48.0, floor_height, dark_blue)
  canvas.circle(tower_x, middle, 16.0, 0x9fe3ff)
  canvas.ring(tower_x, middle, 10.0, 0xffffff, alpha=0.7)
  canvas.ring(tower_x, middle, 16.0, 0xffffff)
}

///|
fn draw_lamp_room(canvas : @kit.Canvas, y : Double, lit : Bool) -> Unit {
  canvas.rect(tower_x - 27.0, y, 54.0, floor_height, dark_blue)
  let color = if lit { 0xfff0b8 } else { 0x7f97b8 }
  for i in 0..<3 {
    let x = tower_x - 22.0 + i.to_double() * 16.0
    canvas.rect(x, y + 6.0, 12.0, floor_height - 10.0, color)
  }
}

///|
/// The roof goes on last, and the lamp below it burns.
fn draw_roof(canvas : @kit.Canvas, y : Double) -> Unit {
  let (x, h) = (tower_x, floor_height)
  canvas.polygon(
    [(x - 34.0, y + h), (x, y + 6.0), (x + 34.0, y + h)],
    pale_stone,
  )
  canvas.rect(x - 1.5, y - 8.0, 3.0, 16.0, pale_stone)
  let lamp = tower_top(6) + 18.0
  let glow = 26.0 + @math.sin(canvas.tick.to_double() * 0.08) * 4.0
  canvas.circle(x, lamp, glow, 0xfff0b8, alpha=0.5)
  canvas.circle(x, lamp, 13.0, 0xffffff)
}
