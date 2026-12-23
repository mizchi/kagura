///|
fn Factory::draw_selection(self : Factory, canvas : @kit.Canvas) -> Unit {
  if self.chosen is Some(at) {
    let (x, y) = center(at.0, at.1)
    canvas.frame(x - 20.0, y - 20.0, 40.0, 40.0, @kit.gold, line=3.0)
  }
  // Show the first stroke to make, until it is made.
  let world = self.world
  if world.order == 0 && world.belts.length() == 0 && self.path.length() == 0 {
    let path = [world.site.first_miner]
    let (dx, dy) = world.site.depot
    let side = if world.site.flip_x { dx + 1 } else { dx }
    let row = if world.site.flip_y { dy + 1 } else { dy }
    world.stretch(path, (side, world.site.first_miner.1))
    world.stretch(path, (side, row))
    let head = canvas.tick / 4 % (path.length() + 6)
    // The depot itself is left out: a dot would cover its name.
    for i, at in path[:path.length() - 1] {
      let (x, y) = center(at.0, at.1)
      let near = (head - i).abs() < 3
      canvas.circle(
        x,
        y,
        if near {
          6.0
        } else {
          4.0
        },
        @kit.ink,
        alpha=if near { 0.95 } else { 0.35 },
      )
    }
  }
}

///|
/// The belt that letting go would build.
fn Factory::draw_path(self : Factory, canvas : @kit.Canvas) -> Unit {
  let plan = self.world.plan(self.path)
  let color = if plan.problem == "" { @kit.good } else { @kit.bad }
  for i in 1..<plan.path.length() {
    let (x0, y0) = center(plan.path[i - 1].0, plan.path[i - 1].1)
    let (x1, y1) = center(plan.path[i].0, plan.path[i].1)
    canvas.line(x0, y0, x1, y1, color, width=16.0, alpha=0.45)
    let direction = if x1 > x0 {
      0
    } else if x1 < x0 {
      2
    } else if y1 > y0 {
      1
    } else {
      3
    }
    draw_chevron(canvas, (x0 + x1) / 2.0, (y0 + y1) / 2.0, direction, @kit.ink)
  }
  let last = plan.path[plan.path.length() - 1]
  let (x, y) = center(last.0, last.1)
  canvas.frame(x - 18.0, y - 18.0, 36.0, 36.0, color, line=3.0)
}

///|
/// Show what a click would do at the pointed cell.
fn Factory::draw_cursor(self : Factory, canvas : @kit.Canvas) -> Unit {
  let (px, py) = canvas.pointer()
  guard pick(px, py) is Some(at) else { return }
  let world = self.world
  let (x, y) = center(at.0, at.1)
  let here = world.cell(at.0, at.1)
  fn outline(color : Int32) {
    canvas.frame(x - 18.0, y - 18.0, 36.0, 36.0, color)
  }

  match self.tool {
    Take => outline(if here is (Free | Depot) { @kit.dim } else { @kit.bad })
    Build(kind) if here is (Free | Line(_)) => {
      let fine = world.place_problem(kind, at.0, at.1) == ""
      let color = if fine { @kit.good } else { @kit.bad }
      if fine {
        draw_face(canvas, kind, world.fresh_product(), x, y, 0.0, false)
        if kind != Generator {
          let direction = match here {
            Line(belt) if belt.direction() >= 0 => belt.direction()
            _ => self.hand
          }
          draw_exit(canvas, x, y, direction, @kit.good)
        }
      } else {
        canvas.rect(x - 18.0, y - 18.0, 36.0, 36.0, color, alpha=0.25)
      }
      outline(color)
    }
    Lay if here is Free => {
      draw_chevron(canvas, x, y, self.hand, @kit.ink)
      outline(
        if world.site.ground_at(at.0, at.1) is (Rock | Water) {
          @kit.bad
        } else {
          @kit.good
        },
      )
    }
    _ => {
      outline(@kit.ink)
      if here is Works(machine) {
        self.draw_name(canvas, machine, x, y)
      }
    }
  }
}

///|
/// A short label over a machine the pointer rests on.
fn Factory::draw_name(
  self : Factory,
  canvas : @kit.Canvas,
  machine : @sim.Machine,
  x : Double,
  y : Double,
) -> Unit {
  let mark = self.world.mark(machine)
  let text = "\{machine.kind.name()}: \{mark_name(mark)}"
  let w = @kit.text_width(text) + 16.0
  let left = (x - w / 2.0).max(board_x).min(board_x + 720.0 - w)
  let top = if y < 100.0 { y + 24.0 } else { y - 48.0 }
  canvas.panel(left, top, w, 24.0, fill=0x0f1522, border=mark_color(mark))
  canvas.text(left + 8.0, top + 4.0, text)
}
