///|
let grass : Int32 = 0x33483a

///|
impl @kit.Game for Factory with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night)
  self.fx.shaken(canvas, () => {
    self.draw_ground(canvas)
    self.draw_belts(canvas)
    self.draw_depot(canvas)
    for machine in self.world.machines {
      self.draw_machine(canvas, machine)
    }
    self.fx.draw(canvas)
  })
  for y in 0..<board.rows {
    for x in 0..<board.columns {
      let (left, top) = board.corner(x, y)
      canvas.area("c_\{x}_\{y}", left, top, board.cell, board.cell) |> ignore
    }
  }
  if self.screen.current() == Play {
    self.draw_pointed(canvas)
    if self.paused {
      draw_pause(canvas)
    }
  }
  self.draw_side(canvas)
  let change = self.pointed_change(canvas)
  self.draw_status(canvas, change)
  let (text, color) = self.advice_line(change)
  @kit.hint_bar(canvas, board.x, 486.0, board.width(), 46.0, text, color~)
  match self.screen.current() {
    Title => draw_title(canvas)
    Brief => self.draw_brief(canvas)
    Over => self.draw_result(canvas)
    Play => ()
  }
}

///|
/// What the line under the board says: a shortage of power that the pointed
/// choice would cause, else the news, else the hint.
fn Factory::advice_line(
  self : Factory,
  change : (Int32, Int32),
) -> (String, Int32) {
  if self.path.length() < 2 {
    if change != (0, 0) &&
      self.world.power_with(change.0, change.1) < @sim.enough_power {
      return (self.power_warning(change), @kit.orange)
    }
    if self.notice.text() != "" {
      return (self.notice.text(), @kit.orange)
    }
  }
  self.hint()
}

///|
fn draw_pause(canvas : @kit.Canvas) -> Unit {
  let w = board.width()
  canvas.rect(board.x, board.y, w, 26.0, @kit.night, alpha=0.85)
  canvas.text(
    board.x + w / 2.0,
    board.y + 5.0,
    "一時停止中。止めたまま建てられます。",
    align=Center,
    color=@kit.gold,
  )
}

///|
fn Factory::draw_ground(self : Factory, canvas : @kit.Canvas) -> Unit {
  let site = self.world.site
  let cell = board.cell
  canvas.rect(board.x, board.y, board.width(), board.height(), grass)
  for y in 0..<board.rows {
    for x in 0..<board.columns {
      let (left, top) = board.corner(x, y)
      if (x + y) % 2 == 0 {
        canvas.rect(left, top, cell, cell, @kit.darken(grass, 0.07))
      }
      match site.ground_at(x, y) {
        Grass => {
          let tuft = (x * 7 + y * 13) % 11
          if tuft < 2 {
            canvas.tile((5 + tuft, 0), left + 2.0, top + 2.0, 0x456150)
          }
        }
        Rock =>
          if (x + y) % 2 == 0 {
            canvas.tile((20, 5), left + 2.0, top + 2.0, 0x8b93a3)
          } else {
            canvas.tile((19, 5), left + 2.0, top + 2.0, 0x7c8494)
          }
        Water => draw_water(canvas, left, top, (canvas.tick / 30 + x) % 2)
        Ore(item) => {
          canvas.rect(left, top, cell, cell, ore_ground(item))
          for i, spot in [(9.0, 10.0), (25.0, 14.0), (14.0, 26.0)] {
            let nudge = ((x + i) % 2).to_double() * 3.0
            let (px, py) = (left + spot.0 + nudge, top + spot.1)
            draw_item(canvas, item, px, py, size=5.5)
          }
        }
      }
    }
  }
}

///|
/// Water in the cell at `(x, y)` on the screen. `drift` is 0 or 1 by turns.
fn draw_water(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  drift : Int32,
) -> Unit {
  let drift = drift.to_double() * 6.0
  let wave = 0x6fa8cf
  canvas.rect(x, y, board.cell, board.cell, 0x2c5f86)
  canvas.rect(x + 6.0 + drift, y + 12.0, 14.0, 2.0, wave)
  canvas.rect(x + 14.0 - drift, y + 24.0, 12.0, 2.0, wave)
}

///|
fn ore_ground(item : @sim.Item) -> Int32 {
  match item {
    IronOre => 0x3b4b60
    CopperOre => 0x5a3e2e
    _ => 0x30323c
  }
}

///|
fn Factory::draw_depot(self : Factory, canvas : @kit.Canvas) -> Unit {
  let (x, y) = depot_center(self.world)
  canvas.rect(x - 34.0, y - 30.0, 70.0, 68.0, 0x000000, alpha=0.35)
  canvas.rect(x - 35.0, y - 35.0, 70.0, 70.0, 0x6e5730)
  canvas.rect(x - 35.0, y - 35.0, 70.0, 20.0, 0x2a2214)
  canvas.frame(x - 35.0, y - 35.0, 70.0, 70.0, @kit.gold)
  canvas.circle(x, y + 10.0, 21.0, 0x2a2214)
  draw_item(canvas, self.world.current().item, x, y + 10.0, size=13.0)
  canvas.text(x, y - 32.0, "納品所", align=Center, color=@kit.gold)
}

///|
fn Factory::draw_machine(
  self : Factory,
  canvas : @kit.Canvas,
  machine : @sim.Machine,
) -> Unit {
  let world = self.world
  let (x, y) = board.center(machine.x, machine.y)
  let mark = world.mark(machine)
  let lit = machine.making is Some(_) && mark != Stuck
  // The moving part turns once per item, so a slow machine looks slow.
  draw_face(
    canvas,
    machine.kind,
    machine.product,
    x,
    y,
    machine.progress * @math.PI * 2.0,
    lit,
  )
  canvas.rect(x - 15.0, y + 12.0, 30.0, 3.0, 0x10141f)
  canvas.rect(
    x - 15.0,
    y + 12.0,
    30.0 * machine.progress.min(1.0),
    3.0,
    @kit.sky,
  )
  if machine.kind != Generator {
    draw_exit(canvas, x, y, machine.direction, @kit.ink)
  }
  if machine.electric {
    canvas.circle(x - 11.0, y + 7.0, 6.0, @kit.night)
    draw_bolt(canvas, x - 11.0, y + 7.0, 6.0, @kit.gold)
  }
  draw_mark(canvas, mark, x + 11.0, y - 11.0)
  if machine.kind != Generator &&
    self.screen.current() == Play &&
    !world.links(machine.x, machine.y, machine.direction) &&
    canvas.tick / 20 % 2 == 0 {
    canvas.frame(x - 20.0, y - 20.0, 40.0, 40.0, @kit.ink, line=3.0)
  }
}

///|
/// Money, trust and power along the top. `change` is what the pointed choice
/// would add to demand and supply.
fn Factory::draw_status(
  self : Factory,
  canvas : @kit.Canvas,
  change : (Int32, Int32),
) -> Unit {
  let world = self.world
  canvas.tile((41, 4), 10.0, 6.0, @kit.gold)
  canvas.text(46.0, 14.0, "資金 \{world.money}", color=@kit.gold)
  canvas.text(160.0, 14.0, "信用", color=@kit.dim)
  for i in 0..<@sim.start_trust {
    let color = if i < world.trust { @kit.bad } else { 0x3a4156 }
    canvas.tile((39, 10), 196.0 + i.to_double() * 26.0, 14.0, color, size=1.0)
  }
  if world.unlocked(Generator) {
    self.draw_power(canvas, change)
  }
  canvas.text(
    728.0,
    14.0,
    "注文 \{world.order + 1} / \{@sim.orders.length()}",
    align=Right,
  )
}
