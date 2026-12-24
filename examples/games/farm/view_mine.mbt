///|
fn floor_tint(floor : Int32) -> Int32 {
  match floor {
    1 => 0x5a4c3e
    2 => 0x43505f
    _ => 0x54404f
  }
}

///|
fn Farm::draw_cave(self : Farm, canvas : @kit.Canvas) -> Unit {
  guard self.world.cave() is Some(cave) else { return }
  let ground = floor_tint(cave.floor)
  for y in 0..<@sim.rows {
    for x in 0..<@sim.columns {
      let left = board_x + x.to_double() * cell
      let top = board_y + y.to_double() * cell
      let kind = cave.at(x, y)
      if kind == Wall {
        canvas.rect(left, top, cell, cell, @kit.darken(ground, 0.62))
        canvas.tile((2, 0), left + 4.0, top + 4.0, @kit.darken(ground, 0.45))
        continue
      }
      canvas.rect(
        left,
        top,
        cell,
        cell,
        if (x + y) % 2 == 0 {
          ground
        } else {
          @kit.darken(ground, 0.08)
        },
      )
      match kind {
        Rock =>
          stamp(
            canvas,
            (20, 5),
            left + 4.0,
            top + 4.0,
            @kit.lighten(ground, 0.38),
          )
        Ore(good) => {
          let color = good_color(good)
          canvas.circle(left + 20.0, top + 20.0, 17.0, color, alpha=0.2)
          stamp(canvas, (20, 5), left + 4.0, top + 4.0, color)
          if (canvas.tick / 12 + x * 3 + y) % 6 == 0 {
            canvas.rect(left + 26.0, top + 6.0, 2.0, 10.0, 0xffffff)
            canvas.rect(left + 22.0, top + 10.0, 10.0, 2.0, 0xffffff)
          }
        }
        Stairs => {
          canvas.rect(left + 3.0, top + 3.0, 34.0, 34.0, 0x15120f)
          canvas.tile((2, 6), left + 4.0, top + 4.0, @kit.gold)
        }
        Exit => {
          canvas.rect(left + 3.0, top + 3.0, 34.0, 34.0, 0xbfe3ff, alpha=0.35)
          canvas.tile((21, 1), left + 4.0, top + 4.0, 0xffe9b8)
        }
        _ => ()
      }
    }
  }
}

///|
/// The price of every ore from here, for choosing between them.
fn Farm::draw_ore_costs(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  guard world.cave() is Some(cave) else { return }
  for y in 0..<@sim.rows {
    for x in 0..<@sim.columns {
      if cave.at(x, y) is (Ore(_) | Stairs) &&
        world.dig_plan(x, y) is Some((_, cost)) {
        let (sx, sy) = to_screen(x, y)
        let w = @kit.text_width("\{cost}") + 4.0
        canvas.rect(sx + 20.0 - w, sy + 4.0, w, 16.0, 0x0d0b09, alpha=0.8)
        canvas.text(
          sx + 18.0,
          sy + 4.0,
          "\{cost}",
          align=Right,
          color=if cost <= world.stamina { @kit.ink } else { @kit.bad },
        )
      }
    }
  }
}

///|
/// Show the way to the pointed cell and what digging it costs.
fn Farm::draw_dig_plan(
  self : Farm,
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
) -> Unit {
  let world = self.world
  guard world.cave() is Some(cave) && cave.at(x, y) != Wall else { return }
  guard world.dig_plan(x, y) is Some((path, cost)) else { return }
  let fine = cost <= world.stamina
  let color = if fine { @kit.gold } else { @kit.bad }
  for step in path {
    let (sx, sy) = to_screen(step.0, step.1)
    if cave.at(step.0, step.1) is (Rock | Ore(_)) {
      canvas.frame(sx - 18.0, sy - 18.0, 36.0, 36.0, color)
    } else {
      canvas.circle(sx, sy, 4.0, color, alpha=0.8)
    }
  }
  let name = match cave.at(x, y) {
    Ore(good) => "\{good_name(good)} \{good.price()}コイン  "
    Stairs => "下への階段  "
    Exit => "地上へ  "
    _ => ""
  }
  let text = if cost == 0 {
    "\{name}体力は使わない"
  } else if fine {
    "\{name}体力\{cost}"
  } else {
    "\{name}体力\{cost}(足りません)"
  }
  let (_, sy) = to_screen(x, y)
  draw_label(
    canvas,
    board_x + (x.to_double() + 0.5) * cell,
    sy - cell / 2.0,
    text,
    color,
  )
}

///|
/// The side panel underground: what each color is worth and how much is left.
fn Farm::draw_cave_side(
  self : Farm,
  canvas : @kit.Canvas,
  x : Double,
  w : Double,
) -> Unit {
  let world = self.world
  guard world.cave() is Some(cave) else { return }
  canvas.text(x + 12.0, 102.0, "鉱山 地下\{cave.floor}階", color=@kit.gold)
  canvas.text(
    x + 12.0,
    126.0,
    "岩1つ 体力\{world.break_cost(cave.floor)}  20分",
    color=@kit.dim,
  )
  let goods : Array[@sim.Good] = [Copper, Crystal, Gold]
  for i, good in goods {
    let mut left = 0
    for ore in cave.cells {
      if ore == Ore(good) {
        left += 1
      }
    }
    let y = 154.0 + i.to_double() * 44.0
    canvas.tile((20, 5), x + 12.0, y, good_color(good))
    canvas.text(x + 54.0, y, good_name(good))
    canvas.text(x + 54.0, y + 18.0, "\{good.price()}コイン", color=@kit.dim)
    canvas.text(x + w - 12.0, y + 8.0, "残り\{left}", align=Right)
  }
  canvas.button(
    "leave",
    x + 8.0,
    292.0,
    w - 16.0,
    38.0,
    "はしごで地上へ",
    color=0x5a5140,
  )
  |> ignore
}
