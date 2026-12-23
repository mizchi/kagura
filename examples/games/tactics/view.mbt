///|
let grass : Int32 = 0x5c8f4e

///|
let water : Int32 = 0x3f77b8

///|
fn team_color(side : @sim.Side) -> Int32 {
  match side {
    Blue => 0x5aa9ff
    Red => 0xff7466
  }
}

///|
/// Board area to the left of the panel, below the status line.
let field_w : Double = 720.0

///|
let field_h : Double = 432.0

///|
/// Side of a cell. The first map is smaller, so its cells are larger.
fn Tactics::cell(self : Tactics) -> Double {
  if self.world.width <= 9 {
    60.0
  } else {
    48.0
  }
}

///|
/// Top left corner of the board on screen.
fn Tactics::origin(self : Tactics) -> (Double, Double) {
  let cell = self.cell()
  (
    8.0 + (field_w - self.world.width.to_double() * cell) / 2.0,
    48.0 + (field_h - self.world.height.to_double() * cell) / 2.0,
  )
}

///|
fn Tactics::center(self : Tactics, x : Double, y : Double) -> (Double, Double) {
  let cell = self.cell()
  let (ox, oy) = self.origin()
  (ox + (x + 0.5) * cell, oy + (y + 0.5) * cell)
}

///|
fn Tactics::corner(self : Tactics, cell : Int32) -> (Double, Double) {
  let (x, y) = self.world.spot(cell)
  let (ox, oy) = self.origin()
  (ox + x.to_double() * self.cell(), oy + y.to_double() * self.cell())
}

///|
impl @kit.Game for Tactics with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night)
  self.fx.shaken(canvas, () => {
    self.draw_ground(canvas)
    self.draw_marks(canvas)
    self.draw_actors(canvas)
    self.draw_targets(canvas)
    self.fx.draw(canvas)
  })
  for cell in 0..<self.world.terrain.length() {
    let (x, y) = self.corner(cell)
    canvas.area(cell_id(cell), x, y, self.cell(), self.cell()) |> ignore
  }
  self.draw_status(canvas)
  self.draw_panel(canvas)
  let urgent = self.notice_ticks > 0
  @kit.hint_bar(
    canvas,
    8.0,
    486.0,
    720.0,
    46.0,
    if urgent {
      self.notice
    } else {
      self.hint()
    },
    color=if urgent {
      @kit.orange
    } else if self.world.turn == Red {
      team_color(Red)
    } else {
      @kit.sky
    },
  )
  match self.screen {
    Title => self.draw_title(canvas)
    Briefing => self.draw_briefing(canvas)
    Over => self.draw_result(canvas)
    Play => ()
  }
}

///|
fn Tactics::draw_ground(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let size = self.cell()
  let icon = if size > 50.0 { 3.0 } else { 2.0 }
  let inset = (size - 16.0 * icon) / 2.0
  for cell, terrain in world.terrain {
    let (x, y) = self.corner(cell)
    let (column, row) = world.spot(cell)
    let shade = if (column + row) % 2 == 0 {
      grass
    } else {
      @kit.darken(grass, 0.07)
    }
    canvas.rect(x, y, size, size, shade)
    match terrain {
      Plain =>
        if (column * 7 + row * 13) % 5 == 0 {
          canvas.tile(
            (5, 0),
            x + inset,
            y + inset,
            @kit.lighten(grass, 0.18),
            size=icon,
          )
        }
      Forest => {
        canvas.rect(x, y, size, size, 0x3f6f3f)
        canvas.tile((3, 1), x + inset, y + inset, 0x8fd07a, size=icon)
      }
      Mountain => {
        let (w, base) = (size, y + size - 5.0)
        canvas.polygon(
          [(x + w * 0.36, base), (x + w * 0.7, y + w * 0.12), (x + w, base)],
          0x7c6a58,
        )
        canvas.polygon(
          [(x, base), (x + w * 0.36, y + w * 0.24), (x + w * 0.72, base)],
          0x97836c,
        )
        canvas.polygon(
          [
            (x + w * 0.27, y + w * 0.4),
            (x + w * 0.36, y + w * 0.24),
            (x + w * 0.45, y + w * 0.4),
          ],
          0xf0ece0,
        )
      }
      River | Bridge => {
        canvas.rect(x, y, size, size, water)
        let drift = (canvas.tick / 12 % 8).to_double()
        for i in 0..<3 {
          canvas.rect(
            x + 6.0 + (i * 13 % 22).to_double() + drift,
            y + 8.0 + i.to_double() * 14.0,
            10.0,
            2.0,
            0x8fc3f2,
          )
        }
        if terrain == Bridge {
          canvas.rect(x, y + 7.0, size, size - 14.0, 0xa9845a)
          for i in 0..<4 {
            canvas.rect(
              x + i.to_double() * size / 4.0,
              y + 7.0,
              2.0,
              size - 14.0,
              0x7a5c3c,
            )
          }
        }
      }
      House | Factory | Base =>
        self.draw_building(canvas, cell, terrain, x, y, icon, inset)
    }
  }
}

///|
fn Tactics::draw_building(
  self : Tactics,
  canvas : @kit.Canvas,
  cell : Int32,
  terrain : @sim.Terrain,
  x : Double,
  y : Double,
  icon : Double,
  inset : Double,
) -> Unit {
  let size = self.cell()
  let color = match self.reel.owners[cell] {
    Some(side) => team_color(side)
    None => 0xe9e6da
  }
  // The ground under a building carries its owner's color even when a unit
  // stands on it.
  canvas.rect(x, y, size, size, @kit.darken(color, 0.55))
  canvas.frame(x, y, size, size, color)
  if terrain == Factory {
    draw_factory(canvas, x + inset, y + inset, icon, color)
  } else {
    canvas.tile(
      if terrain == Base {
        (6, 19)
      } else {
        (0, 19)
      },
      x + inset,
      y + inset,
      color,
      size=icon,
    )
  }
}

///|
/// Tints under the units: where the chosen one can go, or an enemy can strike.
fn Tactics::draw_marks(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let size = self.cell()
  fn tint(cell : Int32, color : Int32, alpha : Double) {
    let (x, y) = self.corner(cell)
    canvas.rect(x + 1.0, y + 1.0, size - 2.0, size - 2.0, color, alpha~)
    canvas.frame(x + 1.0, y + 1.0, size - 2.0, size - 2.0, color, alpha=0.8)
  }

  match self.focus {
    Picked(unit, reach) | Placed(unit, reach, _, _) => {
      let chosen = self.focus is Placed(_, _, _, _)
      for cell in reach.cells {
        tint(cell, 0x8fe3ff, if chosen { 0.12 } else { 0.38 })
      }
      if !chosen && self.stage > 0 {
        let threats = world.army(Red).map(foe => world.threat(foe))
        for cell in reach.cells {
          if threats.iter().any(marks => marks[cell]) {
            let (x, y) = self.corner(cell)
            canvas.polygon(
              [
                (x + size - 3.0, y + 3.0),
                (x + size - 3.0, y + 15.0),
                (x + size - 15.0, y + 3.0),
              ],
              @kit.bad,
            )
          }
        }
      }
      if unit.kind == Cannon && !chosen {
        for cell, marked in world.threat(unit) {
          if marked && !reach.can_stop(cell) {
            let (x, y) = self.corner(cell)
            canvas.frame(
              x + 4.0,
              y + 4.0,
              size - 8.0,
              size - 8.0,
              @kit.bad,
              line=1.0,
              alpha=0.7,
            )
          }
        }
      }
    }
    Foe(foe) =>
      for cell, marked in world.threat(foe) {
        if marked {
          tint(cell, @kit.bad, 0.34)
        }
      }
    Shop(cell) | Ground(cell) => {
      let (x, y) = self.corner(cell)
      canvas.frame(x, y, size, size, @kit.gold, line=3.0)
    }
    Nothing => ()
  }
  if self.aim >= 0 && self.screen == Play {
    let (x, y) = self.corner(self.aim)
    canvas.frame(x, y, size, size, @kit.ink, alpha=0.8)
  }
}

///|
/// Frames and damage on every enemy the chosen unit can strike.
fn Tactics::draw_targets(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let size = self.cell()
  fn target_frame(foe : @sim.Troop, damage : Int32, picked : Bool) {
    let (x, y) = self.corner(foe.cell)
    // Outside the cell, so that the strength in its corner stays readable.
    let grow = if canvas.tick / 16 % 2 == 0 { 2.0 } else { 4.0 }
    canvas.frame(
      x - grow,
      y - grow,
      size + grow * 2.0,
      size + grow * 2.0,
      if picked {
        @kit.gold
      } else {
        @kit.bad
      },
      line=if picked { 4.0 } else { 3.0 },
    )
    let label = "-\{damage}"
    let w = @kit.text_width(label) + 8.0
    canvas.rect(x + 2.0, y + 1.0, w, 18.0, 0x5a1512)
    canvas.text(x + 6.0, y + 2.0, label, color=@kit.gold)
  }

  if self.reel.busy() {
    return
  }
  match self.focus {
    Picked(unit, reach) =>
      for foe in world.army(Red) {
        if self.approach(unit, reach, foe) is Some(from) {
          target_frame(foe, world.forecast(unit, from, foe).dealt, false)
        }
      }
    Placed(unit, _, cell, target) =>
      for foe in world.targets(unit, cell) {
        target_frame(
          foe,
          world.forecast(unit, cell, foe).dealt,
          target is Some(chosen) && chosen.id == foe.id,
        )
      }
    _ => ()
  }
}

///|
/// A factory in a box of 16 by 16 units of `u` pixels: the tile sheet has
/// nothing that reads as one next to the houses.
fn draw_factory(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  u : Double,
  color : Int32,
) -> Unit {
  canvas.rect(x + 11.0 * u, y + 1.0 * u, 3.0 * u, 7.0 * u, color)
  for i in 0..<3 {
    let left = x + (1 + i * 4).to_double() * u
    canvas.polygon(
      [
        (left, y + 8.0 * u),
        (left + 4.0 * u, y + 4.0 * u),
        (left + 4.0 * u, y + 8.0 * u),
      ],
      color,
    )
  }
  canvas.rect(x + 1.0 * u, y + 8.0 * u, 14.0 * u, 7.0 * u, color)
  for i in 0..<3 {
    canvas.rect(
      x + (3 + i * 4).to_double() * u,
      y + 10.0 * u,
      2.0 * u,
      3.0 * u,
      @kit.darken(color, 0.65),
    )
  }
}

///|
fn draw_house(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  color : Int32,
) -> Unit {
  canvas.tile((0, 19), x, y, color, size=1.0)
}

///|
fn Tactics::draw_status(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let left = world.turns_left()
  canvas.text(
    12.0,
    14.0,
    "残り\{left}ターン",
    color=if left <= 3 { @kit.orange } else { @kit.gold },
  )
  canvas.text(136.0, 14.0, "家", color=@kit.dim)
  let mut x = 158.0
  for side in [@sim.Side::Blue, Red] {
    draw_house(canvas, x, 14.0, team_color(side))
    canvas.text(
      x + 20.0,
      14.0,
      "\{self.reel.owners_of(world, side)}",
      color=team_color(side),
    )
    x += 40.0
  }
  canvas.text(
    x + 6.0,
    14.0,
    "期限になったら、家の多い方が勝ち",
    color=@kit.dim,
  )
  if world.stage.market.length() > 0 {
    canvas.text(
      724.0,
      14.0,
      "資金 \{world.gold(Blue)} (毎ターン+\{world.houses(Blue) * @sim.income})",
      color=@kit.gold,
      align=Right,
    )
  }
}

///|
/// Houses as drawn, which lags the rules while a capture is replayed.
fn Reel::owners_of(self : Reel, world : @sim.World, side : @sim.Side) -> Int32 {
  let mut count = 0
  for cell, terrain in world.terrain {
    if terrain == House && self.owners[cell] == Some(side) {
      count += 1
    }
  }
  count
}
