///|
impl @kit.Game for Farm with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, 0x16210f)
  let at_home = self.world.floor == 0
  self.fx.shaken(canvas, () => {
    if at_home {
      self.draw_valley(canvas)
    } else {
      self.draw_cave(canvas)
    }
    self.draw_errands(canvas)
    self.draw_hero(canvas)
    self.draw_swing(canvas)
    if at_home {
      self.draw_sky(canvas)
    }
    if self.window is Closed {
      self.fx.draw(canvas)
    }
  })
  let hovering = board.area(canvas, "board")
  self.draw_status(canvas)
  self.draw_side(canvas)
  self.notice.bar(canvas, board.x, 488.0, 720.0, 46.0, hint=() => self.hint())
  if self.screen.current() == Play && self.window is Closed && self.fade == 0 {
    self.draw_pointed(canvas, hovering)
  }
  if self.fade > 0 {
    let left = self.fade.to_double() / fade_ticks.to_double()
    canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night, alpha=1.0 - left)
  }
  match self.screen.current() {
    Title => draw_title(canvas)
    Over => self.draw_result(canvas)
    Play => {
      self.draw_window(canvas)
      if self.window is (Seeds | Tools) {
        self.fx.draw(canvas)
      }
    }
  }
}

///|
/// One set of numbers at a time underground: all ores, or the pointed way.
fn Farm::draw_pointed(
  self : Farm,
  canvas : @kit.Canvas,
  hovering : Bool,
) -> Unit {
  let (x, y) = if self.by_keys {
    self.key_target()
  } else {
    let (x, y) = canvas.pointer()
    board.cell_at(x, y)
  }
  let pointing = hovering || self.by_keys
  match self.world.cave() {
    Some(cave) =>
      if pointing && cave.at(x, y) is (Rock | Ore(_) | Stairs) {
        self.draw_dig_plan(canvas, x, y)
      } else {
        self.draw_ore_costs(canvas)
      }
    None => if pointing { self.draw_cursor(canvas, x, y) }
  }
}

///|
fn Farm::draw_hero(self : Farm, canvas : @kit.Canvas) -> Unit {
  let (left, top) = board.point((self.hero_x, self.hero_y))
  let (x, y) = (left + 4.0, top + 2.0)
  let moving = self.hero_x != self.world.x.to_double() ||
    self.hero_y != self.world.y.to_double()
  let bob = if moving && canvas.tick / 3 % 2 == 0 { -3.0 } else { 0.0 }
  canvas.circle(x + 16.0, y + 31.0, 11.0, 0x000000, alpha=0.3)
  let flip = self.faces_left
  // An outline, so the hero stands out from plants and buildings.
  for side in [(-2.0, 0.0), (2.0, 0.0), (0.0, -2.0), (0.0, 2.0)] {
    canvas.tile((27, 4), x + side.0, y + bob + side.1, 0x2a1a10, flip~)
  }
  canvas.tile((27, 4), x, y + bob, 0xfff3c4, flip~)
}

///|
fn Farm::draw_swing(self : Farm, canvas : @kit.Canvas) -> Unit {
  if self.swing_ticks > 0 && self.swing is Some((tile, x, y)) {
    let part = self.swing_ticks.to_double() / work_ticks.to_double()
    stamp(canvas, tile, x - 16.0, y - 20.0 - part * 12.0, @kit.ink)
  }
}

///|
/// Mark the cells still waiting, in order.
fn Farm::draw_errands(self : Farm, canvas : @kit.Canvas) -> Unit {
  let side = board.cell - 4.0
  for errand in self.errands {
    let (left, top) = board.corner(errand.x, errand.y)
    canvas.frame(left + 2.0, top + 2.0, side, side, @kit.gold, alpha=0.85)
  }
}

///|
/// Say what a click on a cell of the valley, or Space, would do before it is
/// made.
fn Farm::draw_cursor(
  self : Farm,
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
) -> Unit {
  let (left, top) = board.corner(x, y)
  let task = self.world.task_at(x, y, self.hand)
  if task is Some({ job: Place, .. }) {
    self.draw_reach(canvas, x, y)
    canvas.frame(left, top, board.cell, board.cell, @kit.sky)
    let fresh = self.world.relieved(x, y)
    let text = "散水機を置く  新しく届く耕地 \{fresh}"
    draw_label(canvas, x, y, text, @kit.sky)
    return
  }
  let (text, color) = match task {
    Some({ problem: "", .. } as task) => (task_text(task), @kit.ink)
    Some(task) => (task.problem, @kit.bad)
    None => {
      let plot = self.world.plot(x, y)
      let text = if plot.crop is Some(crop) {
        "\{crop_name(crop)}  あと\{plot.nights_left()}回寝ると採れる"
      } else {
        ""
      }
      (text, @kit.ink)
    }
  }
  canvas.frame(left, top, board.cell, board.cell, color, alpha=0.8)
  if text != "" {
    draw_label(canvas, x, y, text, color)
  }
}

///|
/// The cells a sprinkler would water from here, and those that have one already.
fn Farm::draw_reach(
  self : Farm,
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
) -> Unit {
  for cell in @sim.around(x, y) {
    let (cx, cy) = board.center(cell.0, cell.1)
    let color = if self.world.covered(cell.0, cell.1) {
      @kit.bad
    } else {
      @kit.sky
    }
    canvas.rect(cx - 19.0, cy - 19.0, 38.0, 38.0, color, alpha=0.35)
  }
}

///|
/// One line of text over a cell, kept on the board.
fn draw_label(
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
  text : String,
  color : Int32,
) -> Unit {
  let (middle, _) = board.center(x, y)
  let (_, top) = board.corner(x, y)
  let w = @kit.text_width(text) + 16.0
  let right = board.x + board.width()
  let left = (middle - w / 2.0).max(board.x + 2.0).min(right - w - 2.0)
  let y = if top < board.y + 30.0 { top + board.cell + 4.0 } else { top - 28.0 }
  canvas.rect(left, y, w, 24.0, 0x141a12, alpha=0.92)
  canvas.frame(left, y, w, 24.0, color, line=1.0)
  canvas.text(left + 8.0, y + 4.0, text, color~)
}
