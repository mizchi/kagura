///|
let belt_edge : Int32 = 0x1b202b

///|
let belt_face : Int32 = 0x4a5368

///|
let belt_arrow : Int32 = 0x7f8ba8

///|
/// Where a load is, in pixels from the center of its cell.
fn on_belt(from : Int32, out : Int32, at : Double) -> (Double, Double) {
  let (direction, amount) = if at < 0.5 {
    (from, 0.5 - at)
  } else {
    (out, at - 0.5)
  }
  if direction < 0 {
    return (0.0, 0.0)
  }
  let (dx, dy) = @sim.steps[direction]
  (dx.to_double() * amount * board.cell, dy.to_double() * amount * board.cell)
}

///|
/// A strip from the center of a cell to one of its edges.
fn draw_arm(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  direction : Int32,
  half : Double,
  color : Int32,
) -> Unit {
  match direction {
    0 => canvas.rect(x - half, y - half, half + 18.0, half * 2.0, color)
    1 => canvas.rect(x - half, y - half, half * 2.0, half + 18.0, color)
    2 => canvas.rect(x - 18.0, y - half, half + 18.0, half * 2.0, color)
    _ => canvas.rect(x - half, y - 18.0, half * 2.0, half + 18.0, color)
  }
}

///|
fn draw_chevron(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  direction : Int32,
  color : Int32,
) -> Unit {
  let (dx, dy) = @sim.steps[direction]
  let (dx, dy) = (dx.to_double(), dy.to_double())
  for side in [-1.0, 1.0] {
    canvas.line(
      x + dx * 3.0,
      y + dy * 3.0,
      x - dx * 3.0 - dy * 7.0 * side,
      y - dy * 3.0 + dx * 7.0 * side,
      color,
    )
  }
}

///|
fn Factory::draw_belts(self : Factory, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  // The arrows ride along at the speed of the belt.
  let phase = (world.clock % 40).to_double() / 40.0
  for belt in world.belts {
    if belt.cross {
      draw_crossing(canvas, world, belt, phase)
    } else {
      draw_belt(canvas, world, belt, phase)
      draw_open_ends(canvas, world, belt)
    }
  }
  for belt in world.belts {
    let (x, y) = board.center(belt.x, belt.y)
    for cargo in belt.cargo {
      let (px, py) = on_belt(cargo.from, cargo.out, cargo.at)
      draw_item(canvas, cargo.item, x + px, y + py)
    }
  }
}

///|
/// The sides from which something sends its items onto this belt.
fn feeders(world : @sim.World, belt : @sim.Belt) -> Array[Int32] {
  [0, 1, 2, 3].filter(side => {
    !belt.leads(side) && world.feeds(belt.x, belt.y, side)
  })
}

///|
/// The edge and the face of a belt that reaches these sides of its cell.
fn draw_strip(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  sides : Array[Int32],
) -> Unit {
  for layer in [(15.0, belt_edge), (12.0, belt_face)] {
    for side in sides {
      draw_arm(canvas, x, y, side, layer.0, layer.1)
    }
  }
}

///|
fn draw_crossing(
  canvas : @kit.Canvas,
  world : @sim.World,
  belt : @sim.Belt,
  phase : Double,
) -> Unit {
  let (x, y) = board.center(belt.x, belt.y)
  draw_strip(canvas, x, y, [1, 3])
  draw_strip(canvas, x, y, [0, 2])
  for side in feeders(world, belt) {
    let out = @sim.opposite(side)
    let (px, py) = on_belt(side, out, phase)
    draw_chevron(canvas, x + px, y + py, out, belt_arrow)
  }
}

///|
/// A belt with one way out, or a fork.
fn draw_belt(
  canvas : @kit.Canvas,
  world : @sim.World,
  belt : @sim.Belt,
  phase : Double,
) -> Unit {
  let (x, y) = board.center(belt.x, belt.y)
  let outs = belt.ways()
  let ins = match feeders(world, belt) {
    [] if outs.length() == 1 => [@sim.opposite(outs[0])]
    ins => ins
  }
  draw_strip(canvas, x, y, [..outs, ..ins])
  if belt.is_fork() {
    canvas.polygon(
      around(x, y, 10.0, [(-1.0, 0.0), (0.0, -1.0), (1.0, 0.0), (0.0, 1.0)]),
      0xb08d3a,
    )
    for direction in outs {
      let (px, py) = on_belt(0, direction, 0.86)
      draw_chevron(canvas, x + px, y + py, direction, @kit.gold)
    }
  } else {
    let (px, py) = on_belt(ins[0], outs[0], phase)
    let facing = if phase < 0.5 { @sim.opposite(ins[0]) } else { outs[0] }
    draw_chevron(canvas, x + px, y + py, facing, belt_arrow)
  }
}

///|
/// Red where a belt leads nowhere.
fn draw_open_ends(
  canvas : @kit.Canvas,
  world : @sim.World,
  belt : @sim.Belt,
) -> Unit {
  let (x, y) = board.center(belt.x, belt.y)
  for direction in belt.ways() {
    if !world.links(belt.x, belt.y, direction) {
      let (px, py) = on_belt(0, direction, 0.96)
      let (w, h) = if direction % 2 == 0 { (6.0, 28.0) } else { (28.0, 6.0) }
      canvas.rect(x + px - w / 2.0, y + py - h / 2.0, w, h, @kit.bad)
    }
  }
}
