///|
/// What is selected, and what the button would do where the pointer is.
fn Factory::draw_pointed(self : Factory, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  if self.chosen is Some(at) {
    let (x, y) = board.center(at.0, at.1)
    canvas.frame(x - 20.0, y - 20.0, 40.0, 40.0, @kit.gold, line=3.0)
  }
  if world.order == 0 && world.belts.length() == 0 && self.path.length() == 0 {
    self.draw_first_stroke(canvas)
  }
  if self.path.length() > 1 && self.tool != Take {
    self.draw_path(canvas)
  } else {
    self.draw_cursor(canvas)
  }
}

///|
/// Show the first stroke to make: dots from the miner to the depot.
fn Factory::draw_first_stroke(self : Factory, canvas : @kit.Canvas) -> Unit {
  let site = self.world.site
  let (dx, dy) = site.depot
  let side = if site.flip_x { dx + 1 } else { dx }
  let row = if site.flip_y { dy + 1 } else { dy }
  let path = [site.first_miner]
  self.world.stretch(path, (side, site.first_miner.1))
  self.world.stretch(path, (side, row))
  let head = canvas.tick / 4 % (path.length() + 6)
  // The depot itself is left out: a dot would cover its name.
  for i, at in path[:path.length() - 1] {
    let (x, y) = board.center(at.0, at.1)
    let (radius, alpha) = if (head - i).abs() < 3 {
      (6.0, 0.95)
    } else {
      (4.0, 0.35)
    }
    canvas.circle(x, y, radius, @kit.ink, alpha~)
  }
}

///|
/// The belt that letting go would build.
fn Factory::draw_path(self : Factory, canvas : @kit.Canvas) -> Unit {
  let plan = self.world.plan(self.path)
  let path = plan.path
  let color = if plan.problem == "" { @kit.good } else { @kit.bad }
  for i in 1..<path.length() {
    let (x0, y0) = board.center(path[i - 1].0, path[i - 1].1)
    let (x1, y1) = board.center(path[i].0, path[i].1)
    canvas.line(x0, y0, x1, y1, color, width=16.0, alpha=0.45)
    let direction = @sim.heading(path[i - 1], path[i])
    draw_chevron(canvas, (x0 + x1) / 2.0, (y0 + y1) / 2.0, direction, @kit.ink)
  }
  let last = path[path.length() - 1]
  let (left, top) = board.corner(last.0, last.1)
  canvas.frame(left, top, board.cell, board.cell, color, line=3.0)
}

///|
/// Show what a click would do at the pointed cell.
fn Factory::draw_cursor(self : Factory, canvas : @kit.Canvas) -> Unit {
  let (px, py) = canvas.pointer()
  guard pick(px, py) is Some(at) else { return }
  let world = self.world
  let (x, y) = board.center(at.0, at.1)
  let (left, top) = board.corner(at.0, at.1)
  let cell = board.cell
  let here = world.cell(at.0, at.1)
  fn outline(color : Int32) {
    canvas.frame(left, top, cell, cell, color)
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
        canvas.rect(left, top, cell, cell, color, alpha=0.25)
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
  let left = (x - w / 2.0).max(board.x).min(board.x + board.width() - w)
  let top = if y < 100.0 { y + 24.0 } else { y - 48.0 }
  canvas.panel(left, top, w, 24.0, fill=0x0f1522, border=mark_color(mark))
  canvas.text(left + 8.0, top + 4.0, text)
}
