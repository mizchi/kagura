///|
impl @kit.Game for Rogue with fn draw(self, canvas) {
  let camera = self.cutscenes.view(@kit.Camera::new())
  canvas.through(camera, () => self.draw_play(canvas))
  match self.screen.current() {
    Title => self.draw_title(canvas)
    Over => {
      let won = self.world.status == Won
      @kit.result_card(
        canvas,
        won~,
        title=if won {
          "灯にたどり着いた"
        } else {
          "\{floor_name(self.world.depth)}で倒れた"
        },
        lines=self.review(),
      )
      draw_notes_button(canvas, 492.0, 34.0)
    }
    Play => ()
  }
  if self.reading {
    self.draw_notes(canvas)
  }
  self.cutscenes.draw(canvas)
}

///|
/// The board and everything around it: a scene looks at all of it.
fn Rogue::draw_play(self : Rogue, canvas : @kit.Canvas) -> Unit {
  canvas.rect(0.0, 0.0, 960.0, 540.0, ui.page)
  self.fx.shaken(canvas, () => {
    self.draw_board(canvas)
    self.draw_marks(canvas)
    self.draw_people(canvas)
    self.fx.draw(canvas)
  })
  let hovering = view.area(canvas, "board")
  self.draw_edges(canvas)
  self.draw_status(canvas)
  self.draw_side(canvas)
  self.draw_log(canvas)
  let (hint, color) = self.hint()
  @kit.hint_bar(canvas, view.x, 494.0, 704.0, 42.0, hint, color~)
  if self.screen.current() == Play && self.world.status == Playing {
    self.draw_cards(canvas, hovering)
    if self.world.perks > 0 {
      self.draw_perks(canvas)
    }
  }
}

///|
fn Rogue::draw_title(self : Rogue, canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="地の底の灯",
    goal="地下\{@sim.depth_count}階にある灯を目指すローグライク。1手動くと敵も1手動きます。倒れると最初からです。",
    steps=[
      {
        icon: (27, 0),
        color: 0xffe9b0,
        text: "「探索」で歩きます。敵が見えると必ず止まるので、そこから1手ずつ考えます。",
      },
      {
        icon: monster_icon(Ogre),
        color: monster_color(Ogre),
        text: "敵が見えると、倒すまでと倒されるまでの回数が出ます。危ない時は通路や階段へ下がります。",
      },
      {
        icon: (33, 13),
        color: 0xf0706a,
        text: "薬と巻物は、使うまで中身が分かりません。安全な時に試すか、危ない時の賭けに残すかを選びます。",
      },
    ],
    controls="クリックで移動・攻撃  /  矢印 WASD  斜め QEZC  Space 探索  M 消音",
  )
  if self.world.knowledge.facts() > 0 {
    draw_notes_button(canvas, 484.0, 36.0)
  }
}

///|
/// The way into the notes from the first and the last screen.
fn draw_notes_button(canvas : @kit.Canvas, y : Double, h : Double) -> Unit {
  canvas.button(
    "notes",
    390.0,
    y,
    180.0,
    h,
    "手帳を見る  [K]",
    hotkey=Char('K'),
  )
}

///|
/// Cover what the scrolling board spills, and ring it red when it is serious.
fn Rogue::draw_edges(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let right = view.x + view.width()
  let bottom = view.y + view.height()
  canvas.rect(0.0, 0.0, 960.0, view.y, ui.page)
  canvas.rect(0.0, 0.0, view.x, 540.0, ui.page)
  canvas.rect(right, 0.0, 960.0 - right, 540.0, ui.page)
  canvas.rect(0.0, bottom, 960.0, 540.0 - bottom, ui.page)
  if self.world.danger() is (Grave | Lethal) {
    canvas.frame(view.x, view.y, view.width(), view.height(), ui.bad, line=3.0)
  }
}

///|
fn Rogue::draw_log(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let count = self.log.length()
  for row in 0..<2 {
    let index = count - 2 + row
    if self.log.get(index) is Some(entry) {
      canvas.text(
        view.x + 4.0,
        459.0 + row.to_double() * 17.0,
        @kit.wrap(entry.text, 696.0)[0],
        color=entry.color,
        alpha=if row == 1 { 1.0 } else { 0.7 },
      )
    }
  }
}

///|
fn range_text(low : Int32, high : Int32) -> String {
  if low == high {
    "\{low}"
  } else {
    "\{low}〜\{high}"
  }
}

///|
fn Rogue::draw_status(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  self.draw_health(canvas)
  canvas.text(190.0, 12.0, "レベル\{world.level}")
  let next = @sim.level_cost(world.level).to_double()
  canvas.bar(256.0, 16.0, 44.0, 8.0, world.xp.to_double() / next, ui.gold)
  let (low, high) = world.attack_range()
  canvas.text(
    314.0,
    12.0,
    "攻撃 \{range_text(low, high)}",
    color=if world.might > 0 { ui.gold } else { ui.ink },
  )
  canvas.text(414.0, 12.0, "守り \{world.armor}")
  self.draw_torch(canvas)
  let mut x = 612.0
  for
    status in [
      ("毒", world.poison, 0xb8e05a),
      ("速", world.haste, ui.sky),
      ("力", world.might, ui.gold),
    ] {
    if status.1 > 0 {
      let text = "\{status.0}\{status.1}"
      canvas.text(x, 12.0, text, color=status.2)
      x += @kit.text_width(text) + 4.0
    }
  }
}

///|
fn Rogue::draw_health(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let ratio = world.hp.to_double() / world.max_hp.to_double()
  canvas.tile((39, 10), 8.0, 12.0, ui.bad, size=1.0)
  let color = if ratio < 0.34 {
    ui.bad
  } else if ratio < 0.67 {
    0x7d6016
  } else {
    0x2f7a48
  }
  canvas.bar(28.0, 9.0, 150.0, 22.0, ratio, color)
  // What the fight in view is expected to cost.
  if world.foes().length() > 0 {
    let left = world.outlook().max(0).to_double() / world.max_hp.to_double()
    if left < ratio {
      let lost = 150.0 * (ratio - left)
      canvas.rect(28.0 + 150.0 * left, 26.0, lost, 5.0, ui.orange)
    }
  }
  canvas.text(103.0, 12.0, "HP \{world.hp}/\{world.max_hp}", align=Center)
}

///|
fn Rogue::draw_torch(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let left = self.world.torch
  let low = left <= 150
  let icon = if low { ui.bad } else { ui.orange }
  canvas.tile((4, 15), 474.0, 11.0, icon, size=1.0)
  let ratio = left.to_double() / @sim.start_torch.to_double()
  let color = if low { ui.bad } else { 0xd08a3a }
  canvas.bar(494.0, 14.0, 72.0, 12.0, ratio, color)
  let ink = if low { ui.bad } else { ui.ink }
  canvas.text(572.0, 12.0, "\{left}", color=ink)
}
