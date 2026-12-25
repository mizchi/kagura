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
/// The same as text and pictures on the paper beside the map.
fn team_ink(side : @sim.Side) -> Int32 {
  match side {
    Blue => ui.sky
    Red => ui.bad
  }
}

///|
/// Leaves, on the map and in the notes about it.
let leaves : Int32 = 0x8fd07a

///|
/// A building nobody owns.
let unowned : Int32 = 0xe9e6da

///|
/// The board in the middle of the space left of the panel and below the status
/// line. The first map is smaller, so its cells are larger.
fn Tactics::board(self : Tactics) -> @kit.Board {
  let { columns, rows, } = self.world.grid
  let cell = if columns <= 9 { 60.0 } else { 48.0 }
  {
    x: 8.0 + (720.0 - columns.to_double() * cell) / 2.0,
    y: 48.0 + (432.0 - rows.to_double() * cell) / 2.0,
    cell,
    columns,
    rows,
  }
}

///|
/// Top left corner of a cell on screen.
fn Tactics::corner(self : Tactics, cell : Int32) -> (Double, Double) {
  let (column, row) = self.world.grid.place(cell)
  self.board().corner(column, row)
}

///|
impl @kit.Game for Tactics with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, ui.page)
  self.fx.shaken(canvas, () => {
    self.draw_ground(canvas)
    self.draw_marks(canvas)
    self.draw_actors(canvas)
    self.draw_targets(canvas)
    self.fx.draw(canvas)
  })
  let size = self.board().cell
  for cell in 0..<self.world.grid.size() {
    let (x, y) = self.corner(cell)
    canvas.area(cell_id(cell), x, y, size, size) |> ignore
  }
  self.draw_status(canvas)
  self.draw_panel(canvas)
  self.notice.bar(
    canvas,
    8.0,
    486.0,
    720.0,
    46.0,
    hint=() => self.hint(),
    color=if self.world.turn == Red { team_ink(Red) } else { ui.sky },
  )
  match self.screen.current() {
    Title => draw_title(canvas)
    Briefing => self.draw_briefing(canvas)
    Over => self.draw_result(canvas)
    Play => ()
  }
}

///|
/// How much a 16-pixel picture is enlarged to fill a cell, and the margin this
/// leaves around it.
fn picture_fit(size : Double) -> (Double, Double) {
  let scale = if size > 50.0 { 3.0 } else { 2.0 }
  (scale, (size - 16.0 * scale) / 2.0)
}

///|
fn Tactics::draw_ground(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let board = self.board()
  let size = board.cell
  let (scale, inset) = picture_fit(size)
  for cell, terrain in self.world.terrain {
    let (column, row) = self.world.grid.place(cell)
    let (x, y) = board.corner(column, row)
    let shade = if (column + row) % 2 == 0 {
      grass
    } else {
      @kit.darken(grass, 0.07)
    }
    canvas.rect(x, y, size, size, shade)
    match terrain {
      Plain =>
        if (column * 7 + row * 13) % 5 == 0 {
          let tuft = @kit.lighten(grass, 0.18)
          canvas.tile((5, 0), x + inset, y + inset, tuft, size=scale)
        }
      Forest => {
        canvas.rect(x, y, size, size, 0x3f6f3f)
        canvas.tile((3, 1), x + inset, y + inset, leaves, size=scale)
      }
      Mountain => draw_mountain(canvas, x, y, size)
      River => draw_river(canvas, x, y, size)
      Bridge => {
        draw_river(canvas, x, y, size)
        draw_bridge(canvas, x, y, size)
      }
      House | Factory | Base =>
        draw_building(canvas, terrain, self.reel.owners[cell], x, y, size)
    }
  }
}

///|
fn draw_mountain(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
) -> Unit {
  let base = y + size - 5.0
  canvas.polygon(
    [
      (x + size * 0.36, base),
      (x + size * 0.7, y + size * 0.12),
      (x + size, base),
    ],
    0x7c6a58,
  )
  canvas.polygon(
    [(x, base), (x + size * 0.36, y + size * 0.24), (x + size * 0.72, base)],
    0x97836c,
  )
  canvas.polygon(
    [
      (x + size * 0.27, y + size * 0.4),
      (x + size * 0.36, y + size * 0.24),
      (x + size * 0.45, y + size * 0.4),
    ],
    0xf0ece0,
  )
}

///|
fn draw_river(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
) -> Unit {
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
}

///|
fn draw_bridge(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  size : Double,
) -> Unit {
  canvas.rect(x, y + 7.0, size, size - 14.0, 0xa9845a)
  for i in 0..<4 {
    let plank = x + i.to_double() * size / 4.0
    canvas.rect(plank, y + 7.0, 2.0, size - 14.0, 0x7a5c3c)
  }
}

///|
fn draw_building(
  canvas : @kit.Canvas,
  terrain : @sim.Terrain,
  owner : @sim.Side?,
  x : Double,
  y : Double,
  size : Double,
) -> Unit {
  let color = owner.map_or(unowned, team_color)
  // The ground under a building carries its owner's color even when a unit
  // stands on it.
  canvas.rect(x, y, size, size, @kit.darken(color, 0.55))
  canvas.frame(x, y, size, size, color)
  let (scale, inset) = picture_fit(size)
  let (x, y) = (x + inset, y + inset)
  match terrain {
    Factory => draw_factory(canvas, x, y, scale, color)
    Base => canvas.tile((6, 19), x, y, color, size=scale)
    _ => canvas.tile((0, 19), x, y, color, size=scale)
  }
}

///|
/// Tints under the units: where the chosen one can go, or an enemy can strike.
fn Tactics::draw_marks(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let size = self.board().cell
  fn tint(cell : Int32, color : Int32, alpha : Double) {
    let (x, y) = self.corner(cell)
    canvas.rect(x + 1.0, y + 1.0, size - 2.0, size - 2.0, color, alpha~)
    canvas.frame(x + 1.0, y + 1.0, size - 2.0, size - 2.0, color, alpha=0.8)
  }

  match self.focus {
    Picked(unit, reach) => {
      for cell in reach.cells {
        tint(cell, 0x8fe3ff, 0.38)
      }
      if self.stage > 0 {
        self.draw_danger(canvas, reach)
      }
      if unit.kind == Cannon {
        self.draw_gun_range(canvas, unit, reach)
      }
    }
    Placed(_, reach, _, _) =>
      for cell in reach.cells {
        tint(cell, 0x8fe3ff, 0.12)
      }
    Foe(foe) =>
      for cell, marked in self.world.threat(foe) {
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
  if self.aim >= 0 && self.screen.current() == Play {
    let (x, y) = self.corner(self.aim)
    canvas.frame(x, y, size, size, @kit.ink, alpha=0.8)
  }
}

///|
/// A red corner on every cell in reach where an enemy could strike next turn.
fn Tactics::draw_danger(
  self : Tactics,
  canvas : @kit.Canvas,
  reach : @sim.Reach,
) -> Unit {
  let size = self.board().cell
  let threats = self.world.army(Red).map(foe => self.world.threat(foe))
  for cell in reach.cells {
    if threats.iter().any(marks => marks[cell]) {
      let (x, y) = self.corner(cell)
      let (right, top) = (x + size - 3.0, y + 3.0)
      canvas.polygon(
        [(right, top), (right, top + 12.0), (right - 12.0, top)],
        @kit.bad,
      )
    }
  }
}

///|
/// Cells a cannon can fire at, other than those it can move to.
fn Tactics::draw_gun_range(
  self : Tactics,
  canvas : @kit.Canvas,
  unit : @sim.Troop,
  reach : @sim.Reach,
) -> Unit {
  let side = self.board().cell - 8.0
  for cell, marked in self.world.threat(unit) {
    if marked && !reach.can_stop(cell) {
      let (x, y) = self.corner(cell)
      canvas.frame(x + 4.0, y + 4.0, side, side, @kit.bad, line=1.0, alpha=0.7)
    }
  }
}

///|
/// Frames and damage on every enemy the chosen unit can strike.
fn Tactics::draw_targets(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  if self.reel.busy() {
    return
  }
  match self.focus {
    Picked(unit, reach) =>
      for foe in world.army(Red) {
        if self.approach(unit, reach, foe) is Some(from) {
          let damage = world.forecast(unit, from, foe).dealt
          self.draw_target(canvas, foe, damage, false)
        }
      }
    Placed(unit, _, cell, target) =>
      for foe in world.targets(unit, cell) {
        let damage = world.forecast(unit, cell, foe).dealt
        let picked = target is Some(chosen) && chosen.id == foe.id
        self.draw_target(canvas, foe, damage, picked)
      }
    _ => ()
  }
}

///|
fn Tactics::draw_target(
  self : Tactics,
  canvas : @kit.Canvas,
  foe : @sim.Troop,
  damage : Int32,
  picked : Bool,
) -> Unit {
  let (x, y) = self.corner(foe.cell)
  // Outside the cell, so that the strength in its corner stays readable.
  let grow = if canvas.tick / 16 % 2 == 0 { 2.0 } else { 4.0 }
  let side = self.board().cell + grow * 2.0
  let (color, line) = if picked { (@kit.gold, 4.0) } else { (@kit.bad, 3.0) }
  canvas.frame(x - grow, y - grow, side, side, color, line~)
  let label = "-\{damage}"
  canvas.rect(x + 2.0, y + 1.0, @kit.text_width(label) + 8.0, 18.0, 0x5a1512)
  canvas.text(x + 6.0, y + 2.0, label, color=@kit.gold)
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
fn Tactics::draw_status(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let left = world.turns_left()
  canvas.text(
    12.0,
    14.0,
    "残り\{left}ターン",
    color=if left <= 3 { ui.orange } else { ui.gold },
  )
  canvas.text(136.0, 14.0, "家", color=ui.dim)
  let mut x = 158.0
  for side in [@sim.Side::Blue, Red] {
    canvas.tile((0, 19), x, 14.0, team_ink(side), size=1.0)
    canvas.text(
      x + 20.0,
      14.0,
      "\{self.reel.houses(side)}",
      color=team_ink(side),
    )
    x += 40.0
  }
  canvas.text(
    x + 6.0,
    14.0,
    "期限になったら、家の多い方が勝ち",
    color=ui.dim,
  )
  if world.stage.market.length() > 0 {
    canvas.text(
      724.0,
      14.0,
      "資金 \{world.gold(Blue)} (毎ターン+\{world.houses(Blue) * @sim.income})",
      color=ui.gold,
      align=Right,
    )
  }
}

///|
/// Houses as drawn, which lags the rules while a capture is replayed.
fn Reel::houses(self : Reel, side : @sim.Side) -> Int32 {
  let mut count = 0
  for cell, terrain in self.world.terrain {
    if terrain == House && self.owners[cell] == Some(side) {
      count += 1
    }
  }
  count
}
