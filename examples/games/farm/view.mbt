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
  let hovering = canvas.area(
    "board",
    board_x,
    board_y,
    @sim.columns.to_double() * cell,
    @sim.rows.to_double() * cell,
  )
  self.draw_status(canvas)
  self.draw_side(canvas)
  let urgent = self.notice_ticks > 0
  @kit.hint_bar(
    canvas,
    board_x,
    488.0,
    720.0,
    46.0,
    if urgent {
      self.notice
    } else {
      self.hint()
    },
    color=if urgent { @kit.orange } else { @kit.sky },
  )
  if self.screen == Play && self.window is Closed && self.fade == 0 {
    let (x, y) = if self.by_keys {
      self.key_target()
    } else {
      to_cell(canvas.pointer().0, canvas.pointer().1)
    }
    let pointing = hovering || self.by_keys
    // One set of numbers at a time underground: all ores, or the pointed way.
    if self.world.cave() is Some(cave) &&
      !(pointing && cave.at(x, y) is (Rock | Ore(_) | Stairs)) {
      self.draw_ore_costs(canvas)
    } else if pointing {
      self.draw_cursor(canvas, x, y)
    }
  }
  if self.fade > 0 {
    canvas.rect(
      0.0,
      0.0,
      960.0,
      540.0,
      @kit.night,
      alpha=1.0 - self.fade.to_double() / fade_ticks.to_double(),
    )
  }
  match self.screen {
    Title => self.draw_title(canvas)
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
fn Farm::draw_hero(self : Farm, canvas : @kit.Canvas) -> Unit {
  let x = board_x + self.hero_x * cell + 4.0
  let y = board_y + self.hero_y * cell + 2.0
  let moving = self.hero_x != self.world.x.to_double() ||
    self.hero_y != self.world.y.to_double()
  let bob = if moving && canvas.tick / 3 % 2 == 0 { -3.0 } else { 0.0 }
  canvas.circle(x + 16.0, y + 31.0, 11.0, 0x000000, alpha=0.3)
  // An outline, so the hero stands out from plants and buildings.
  for side in [(-2.0, 0.0), (2.0, 0.0), (0.0, -2.0), (0.0, 2.0)] {
    canvas.tile(
      (27, 4),
      x + side.0,
      y + bob + side.1,
      0x2a1a10,
      flip=self.faces_left,
    )
  }
  canvas.tile((27, 4), x, y + bob, 0xfff3c4, flip=self.faces_left)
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
  for errand in self.errands {
    let left = board_x + errand.x.to_double() * cell
    let top = board_y + errand.y.to_double() * cell
    canvas.frame(
      left + 2.0,
      top + 2.0,
      cell - 4.0,
      cell - 4.0,
      @kit.gold,
      alpha=0.85,
    )
  }
}

///|
/// Say what a click on a cell, or Space, would do before it is made.
fn Farm::draw_cursor(
  self : Farm,
  canvas : @kit.Canvas,
  x : Int32,
  y : Int32,
) -> Unit {
  let world = self.world
  let left = board_x + x.to_double() * cell
  let top = board_y + y.to_double() * cell
  if world.floor > 0 {
    self.draw_dig_plan(canvas, x, y)
    return
  }
  let task = world.task_at(x, y, self.hand)
  let (text, color) = match task {
    Some(task) =>
      if task.problem == "" {
        (task_text(task), @kit.ink)
      } else {
        (task.problem, @kit.bad)
      }
    None =>
      if world.plot(x, y).crop is Some(crop) {
        (
          "\{crop_name(crop)}  あと\{world.plot(x, y).nights_left()}回寝ると採れる",
          @kit.ink,
        )
      } else {
        ("", @kit.ink)
      }
  }
  if task is Some({ job: Place, .. }) {
    for cell_ in @sim.around(x, y) {
      let (cx, cy) = to_screen(cell_.0, cell_.1)
      let fresh = !world.covered(cell_.0, cell_.1)
      canvas.rect(
        cx - 19.0,
        cy - 19.0,
        38.0,
        38.0,
        if fresh {
          @kit.sky
        } else {
          @kit.bad
        },
        alpha=0.35,
      )
    }
    canvas.frame(left, top, cell, cell, @kit.sky)
    draw_label(
      canvas,
      left + cell / 2.0,
      top,
      "散水機を置く  新しく届く耕地 \{world.relieved(x, y)}",
      @kit.sky,
    )
    return
  }
  canvas.frame(left, top, cell, cell, color, alpha=0.8)
  if text != "" {
    draw_label(canvas, left + cell / 2.0, top, text, color)
  }
}

///|
/// One line of text over a cell, kept on the board.
fn draw_label(
  canvas : @kit.Canvas,
  x : Double,
  top : Double,
  text : String,
  color : Int32,
) -> Unit {
  let w = @kit.text_width(text) + 16.0
  let right = board_x + @sim.columns.to_double() * cell
  let left = (x - w / 2.0).max(board_x + 2.0).min(right - w - 2.0)
  let y = if top < board_y + 30.0 { top + cell + 4.0 } else { top - 28.0 }
  canvas.rect(left, y, w, 24.0, 0x141a12, alpha=0.92)
  canvas.frame(left, y, w, 24.0, color, line=1.0)
  canvas.text(left + 8.0, y + 4.0, text, color~)
}
