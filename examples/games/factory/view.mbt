///|
let grass : Int32 = 0x33483a

///|
let belt_edge : Int32 = 0x1b202b

///|
let belt_face : Int32 = 0x4a5368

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
  for y in 0..<@sim.rows {
    for x in 0..<@sim.columns {
      canvas.area(
        "c_\{x}_\{y}",
        board_x + x.to_double() * cell,
        board_y + y.to_double() * cell,
        cell,
        cell,
      )
      |> ignore
    }
  }
  if self.screen.current() == Play {
    self.draw_selection(canvas)
    if self.path.length() > 1 && self.tool != Take {
      self.draw_path(canvas)
    } else {
      self.draw_cursor(canvas)
    }
    if self.paused {
      canvas.rect(board_x, board_y, 720.0, 26.0, @kit.night, alpha=0.85)
      canvas.text(
        368.0,
        board_y + 5.0,
        "一時停止中。止めたまま建てられます。",
        align=Center,
        color=@kit.gold,
      )
    }
  }
  let change = self.draw_side(canvas)
  self.draw_status(canvas, change)
  let (text, color) = if self.path.length() < 2 &&
    change != (0, 0) &&
    self.world.power_with(change.0, change.1) < 0.98 {
    (self.power_warning(change), @kit.orange)
  } else if self.notice.text() != "" && self.path.length() < 2 {
    (self.notice.text(), @kit.orange)
  } else {
    self.hint()
  }
  @kit.hint_bar(canvas, board_x, 486.0, 720.0, 46.0, text, color~)
  match self.screen.current() {
    Title => draw_title(canvas)
    Brief => self.draw_brief(canvas)
    Over =>
      if self.world.status == Won {
        @kit.result_card(
          canvas,
          won=true,
          title="全部の注文を納めた",
          lines=self.review(),
        )
      } else {
        @kit.result_card(
          canvas,
          won=false,
          title="信用がなくなった",
          lines=self.review(),
          retry="始めから",
          next="この注文から",
        )
      }
    Play => ()
  }
}

///|
/// What the grid would do after the change under the pointer.
fn Factory::power_warning(self : Factory, change : (Int32, Int32)) -> String {
  let world = self.world
  let demand = world.demand() + change.0
  let supply = world.supply() + change.1
  let share = (world.power_with(change.0, change.1) * 100.0).to_int()
  if supply == 0 {
    "電動の設備には電力が \{demand} 要りますが、今は発電していません。石炭と発電機を先に用意しましょう。"
  } else {
    "こうすると電力が \{demand} 要り、供給の \{supply} では足りません。電動の設備が全部 \{share}% の力になります。"
  }
}

///|
fn Factory::draw_ground(self : Factory, canvas : @kit.Canvas) -> Unit {
  let site = self.world.site
  canvas.rect(
    board_x,
    board_y,
    @sim.columns.to_double() * cell,
    @sim.rows.to_double() * cell,
    grass,
  )
  for y in 0..<@sim.rows {
    for x in 0..<@sim.columns {
      let left = board_x + x.to_double() * cell
      let top = board_y + y.to_double() * cell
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
        Water => {
          canvas.rect(left, top, cell, cell, 0x2c5f86)
          let drift = (canvas.tick / 30 + x) % 2
          canvas.rect(
            left + 6.0 + drift.to_double() * 6.0,
            top + 12.0,
            14.0,
            2.0,
            0x6fa8cf,
          )
          canvas.rect(
            left + 14.0 - drift.to_double() * 6.0,
            top + 24.0,
            12.0,
            2.0,
            0x6fa8cf,
          )
        }
        Ore(item) => {
          canvas.rect(left, top, cell, cell, ore_ground(item))
          for i, spot in [(9.0, 10.0), (25.0, 14.0), (14.0, 26.0)] {
            draw_item(
              canvas,
              item,
              left + spot.0 + ((x + i) % 2).to_double() * 3.0,
              top + spot.1,
              size=5.5,
            )
          }
        }
      }
    }
  }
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
  (dx.to_double() * amount * cell, dy.to_double() * amount * cell)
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
  let phase = (world.clock % 40).to_double() / 40.0
  let chevron = 0x7f8ba8
  for belt in world.belts {
    let (x, y) = center(belt.x, belt.y)
    let ins = [0, 1, 2, 3].filter(side => {
      !belt.leads(side) && world.feeds(belt.x, belt.y, side)
    })
    if belt.cross {
      for lane in [[1, 3], [0, 2]] {
        for layer in [(15.0, belt_edge), (12.0, belt_face)] {
          for direction in lane {
            draw_arm(canvas, x, y, direction, layer.0, layer.1)
          }
        }
      }
      for side in ins {
        let (px, py) = on_belt(side, @sim.opposite(side), phase)
        draw_chevron(canvas, x + px, y + py, @sim.opposite(side), chevron)
      }
      continue
    }
    let outs = [0, 1, 2, 3].filter(direction => belt.leads(direction))
    let ins = if ins.length() == 0 && outs.length() == 1 {
      [@sim.opposite(outs[0])]
    } else {
      ins
    }
    for layer in [(15.0, belt_edge), (12.0, belt_face)] {
      for direction in outs {
        draw_arm(canvas, x, y, direction, layer.0, layer.1)
      }
      for direction in ins {
        draw_arm(canvas, x, y, direction, layer.0, layer.1)
      }
    }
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
      draw_chevron(canvas, x + px, y + py, facing, chevron)
    }
    // A belt that leads nowhere shows its open end.
    for direction in outs {
      if !world.links(belt.x, belt.y, direction) {
        let (px, py) = on_belt(0, direction, 0.96)
        if direction % 2 == 0 {
          canvas.rect(x + px - 3.0, y + py - 14.0, 6.0, 28.0, @kit.bad)
        } else {
          canvas.rect(x + px - 14.0, y + py - 3.0, 28.0, 6.0, @kit.bad)
        }
      }
    }
  }
  for belt in world.belts {
    let (x, y) = center(belt.x, belt.y)
    for cargo in belt.cargo {
      let (px, py) = on_belt(cargo.from, cargo.out, cargo.at)
      draw_item(canvas, cargo.item, x + px, y + py)
    }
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
  let (x, y) = center(machine.x, machine.y)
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
    canvas.tile(
      (39, 10),
      196.0 + i.to_double() * 26.0,
      14.0,
      if i < world.trust {
        @kit.bad
      } else {
        0x3a4156
      },
      size=1.0,
    )
  }
  if world.order >= @sim.Kind::Generator.unlocked_at() {
    let demand = world.demand() + change.0
    let supply = world.supply() + change.1
    let short = demand > supply
    let color = if short { @kit.bad } else { @kit.good }
    draw_bolt(canvas, 292.0, 22.0, 11.0, @kit.gold)
    canvas.text(
      308.0,
      14.0,
      "電力 使用 \{shift(world.demand(), demand)} / 供給 \{shift(world.supply(), supply)}",
      color=if change == (0, 0) {
        if short {
          @kit.bad
        } else {
          @kit.ink
        }
      } else {
        color
      },
    )
    let full = demand.max(supply).max(12).to_double()
    canvas.rect(540.0, 15.0, 92.0, 14.0, 0x10141f)
    canvas.rect(540.0, 15.0, 92.0 * supply.to_double() / full, 14.0, 0x3f6b4b)
    canvas.rect(
      540.0,
      18.0,
      92.0 * demand.to_double() / full,
      8.0,
      if short {
        @kit.bad
      } else {
        @kit.gold
      },
    )
    if change.0 > 0 && canvas.tick / 12 % 2 == 0 {
      canvas.rect(
        540.0 + 92.0 * world.demand().to_double() / full,
        18.0,
        92.0 * change.0.to_double() / full,
        8.0,
        @kit.ink,
      )
    }
  }
  canvas.text(
    728.0,
    14.0,
    "注文 \{world.order + 1} / \{@sim.orders.length()}",
    align=Right,
  )
}

///|
/// A number, and what it is about to become.
fn shift(now : Int32, next : Int32) -> String {
  if now == next {
    "\{now}"
  } else {
    "\{now}→\{next}"
  }
}
