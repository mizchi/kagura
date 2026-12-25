///|
/// A tile with a dark copy under it, so it reads on any ground.
fn stamp(
  canvas : @kit.Canvas,
  tile : (Int32, Int32),
  x : Double,
  y : Double,
  color : Int32,
  size~ : Double = 2.0,
  flip~ : Bool = false,
) -> Unit {
  canvas.tile(tile, x + size, y + size, 0x1d2417, size~, alpha=0.55, flip~)
  canvas.tile(tile, x, y, color, size~, flip~)
}

///|
let leaf : Int32 = 0x5fb548

///|
let dark_leaf : Int32 = 0x3d8a3a

///|
/// A pair of leaves opening from one point.
fn draw_leaves(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  reach : Double,
) -> Unit {
  canvas.polygon(
    [(x, y), (x - reach, y - reach * 0.5), (x - reach * 0.5, y - reach * 1.1)],
    dark_leaf,
  )
  canvas.polygon(
    [(x, y), (x + reach, y - reach * 0.5), (x + reach * 0.5, y - reach * 1.1)],
    leaf,
  )
  canvas.polygon(
    [(x - reach * 0.25, y), (x + reach * 0.25, y), (x, y - reach * 1.4)],
    leaf,
  )
}

///|
/// The picked crop, about 28 px across, centered on a point.
fn draw_produce(
  canvas : @kit.Canvas,
  crop : @sim.Crop,
  x : Double,
  y : Double,
) -> Unit {
  match crop {
    Radish => {
      draw_leaves(canvas, x, y - 2.0, 9.0)
      canvas.circle(x, y + 4.0, 8.0, 0xe0466a)
      canvas.circle(x - 2.5, y + 1.5, 2.5, 0xf7a3b8)
      canvas.rect(x - 1.0, y + 11.0, 2.0, 4.0, 0xf7dfe4)
    }
    Turnip => {
      draw_leaves(canvas, x, y - 3.0, 9.0)
      canvas.circle(x, y + 4.0, 9.5, 0xf3eedd)
      canvas.circle(x, y + 1.0, 6.5, 0xb98ad0)
      canvas.rect(x - 1.0, y + 12.0, 2.0, 4.0, 0xf3eedd)
    }
    Potato => {
      draw_leaves(canvas, x + 1.0, y - 3.0, 8.0)
      canvas.circle(x - 5.0, y + 5.0, 7.0, 0xb98a4e)
      canvas.circle(x + 5.0, y + 6.0, 7.5, 0xd3a663)
      canvas.rect(x + 3.0, y + 4.0, 2.0, 2.0, 0x8b6433)
      canvas.rect(x + 7.0, y + 8.0, 2.0, 2.0, 0x8b6433)
      canvas.rect(x - 7.0, y + 5.0, 2.0, 2.0, 0x7a5629)
    }
    Strawberry => {
      draw_leaves(canvas, x, y - 1.0, 10.0)
      for berry in [(-8.0, 4.0), (8.0, 4.0), (0.0, 8.0)] {
        canvas.circle(x + berry.0, y + berry.1, 5.5, 0xe8322f)
        canvas.rect(x + berry.0 - 2.0, y + berry.1 - 1.0, 1.5, 1.5, 0xffe08a)
        canvas.rect(x + berry.0 + 1.0, y + berry.1 + 1.0, 1.5, 1.5, 0xffe08a)
      }
    }
    Pumpkin => {
      canvas.rect(x - 2.0, y - 12.0, 4.0, 7.0, dark_leaf)
      canvas.circle(x - 7.0, y + 3.0, 9.0, 0xd9701c)
      canvas.circle(x + 7.0, y + 3.0, 9.0, 0xd9701c)
      canvas.circle(x, y + 3.0, 9.5, 0xf5922e)
      canvas.rect(x - 4.0, y - 2.0, 2.0, 8.0, 0xffc074)
    }
  }
}

///|
/// A plant in the ground: seeds, then a sprout that grows, then the crop.
fn draw_plant(
  canvas : @kit.Canvas,
  plot : @sim.Plot,
  x : Double,
  y : Double,
) -> Unit {
  guard plot.crop is Some(crop) else { return }
  if plot.ripe() {
    let lift = if canvas.tick / 16 % 4 == 0 { 2.0 } else { 0.0 }
    draw_produce(canvas, crop, x, y - lift)
    if (canvas.tick / 10 + x.to_int()) % 7 == 0 {
      canvas.rect(x + 9.0, y - 12.0, 2.0, 8.0, 0xffffff)
      canvas.rect(x + 6.0, y - 9.0, 8.0, 2.0, 0xffffff)
    }
    return
  }
  if plot.grown == 0 {
    canvas.circle(x, y + 5.0, 8.0, 0x8d6240)
    for dot in [(-4.0, 3.0), (3.0, 2.0), (0.0, 7.0)] {
      canvas.rect(x + dot.0, y + dot.1, 3.0, 3.0, 0xf0dfae)
    }
    return
  }
  let part = plot.grown.to_double() / crop.info().nights.to_double()
  draw_leaves(canvas, x, y + 9.0, 7.0 + part * 8.0)
  if part > 0.55 {
    let bud = match crop {
      Radish | Strawberry => 0xffffff
      Turnip => 0xe4c4f2
      Potato => 0xf5f0ff
      Pumpkin => 0xffd84a
    }
    canvas.circle(x - 5.0, y - 1.0, 3.0, bud)
    canvas.circle(x + 6.0, y + 2.0, 3.0, bud)
  }
}

///|
/// A sprinkler with its arms turning.
fn draw_sprinkler(canvas : @kit.Canvas, x : Double, y : Double) -> Unit {
  canvas.circle(x, y + 6.0, 10.0, 0x39424f)
  canvas.circle(x, y + 3.0, 9.0, 0x9fb2c4)
  canvas.rect(x - 2.0, y - 8.0, 4.0, 12.0, 0xdfe9f2)
  // The arms seen edge on: they shorten, cross and lengthen again.
  let turn = [11.0, 8.0, 3.0, -3.0, -8.0, -11.0, -8.0, -3.0, 3.0, 8.0]
  let phase = canvas.tick / 5
  let (dx, dy) = (turn[phase % 10], turn[(phase + 3) % 10] * 0.35)
  canvas.line(x - dx, y - 8.0 - dy, x + dx, y - 8.0 + dy, 0xdfe9f2, width=3.0)
  canvas.circle(x - dx, y - 8.0 - dy, 2.5, @kit.sky)
  canvas.circle(x + dx, y - 8.0 + dy, 2.5, @kit.sky)
}

///|
fn good_color(good : @sim.Good) -> Int32 {
  match good {
    Produce(Radish) => 0xf0708c
    Produce(Turnip) => 0xe2c6f0
    Produce(Potato) => 0xd3a663
    Produce(Strawberry) => 0xff6a5e
    Produce(Pumpkin) => 0xf5922e
    Egg => 0xfff2d6
    Grass => 0x9fd65f
    Crystal => 0x8fe7ff
    Gold => 0xffd75e
    Copper => 0xe8894a
  }
}

///|
/// Any good as a 32 px icon with its top left at a point.
fn draw_good(
  canvas : @kit.Canvas,
  good : @sim.Good,
  x : Double,
  y : Double,
) -> Unit {
  let color = ui.legible(good_color(good), ratio=3.0)
  match good {
    Produce(crop) => draw_produce(canvas, crop, x + 16.0, y + 15.0)
    Egg => canvas.tile((34, 17), x, y, color)
    Grass => canvas.tile((0, 2), x, y, color)
    Crystal => canvas.tile((34, 10), x, y, color)
    Gold | Copper => canvas.tile((5, 2), x, y, color)
  }
}

///|
/// Something the shop sells, as a 32 px icon.
fn draw_ware(
  canvas : @kit.Canvas,
  ware : @sim.Ware,
  x : Double,
  y : Double,
) -> Unit {
  fn picture(tile : (Int32, Int32), color : Int32) {
    canvas.tile(tile, x, y, ui.legible(color, ratio=3.0))
  }

  match ware {
    Sprinkler => draw_sprinkler(canvas, x + 16.0, y + 16.0)
    WateringCan => picture((46, 3), 0x9fd0ff)
    Pickaxe => picture((43, 5), 0xe6e9ef)
    Coop => picture((2, 21), 0xf2b98a)
    Hen => picture((26, 7), 0xfff2d6)
  }
}
