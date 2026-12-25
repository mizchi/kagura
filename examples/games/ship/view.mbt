///|
/// Pictures of what does not work now.
let faded : Int32 = 0x547078

///|
let spray : Int32 = 0xbfe6ff

///|
fn offer_fill(fine : Bool) -> Int32 {
  if fine {
    ui.button
  } else {
    ui.off
  }
}

///|
/// The hotkey of the button with this index in a row.
fn letter(row : String, index : Int32) -> @kit.Key {
  Char(row[index].unsafe_to_char())
}

///|
impl @kit.Game for ShipGame with fn draw(self, canvas) {
  let camera = self.cutscenes.view(@kit.Camera::new())
  canvas.through(camera, () => self.draw_voyage(canvas))
  match self.screen.current() {
    Title => draw_title(canvas)
    Teach =>
      if lesson(self.voyage.column) is Some(lesson) {
        draw_lesson(canvas, lesson)
      }
    Over => {
      let won = self.voyage.stage == Arrived
      let title = if won { "港に着いた" } else { "船が沈んだ" }
      @kit.result_card(canvas, won~, title~, lines=self.review())
    }
    Play => ()
  }
  self.cutscenes.draw(canvas)
}

///|
/// The battle or the chart with everything around it: a scene looks at all of
/// it.
fn ShipGame::draw_voyage(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  canvas.rect(0.0, 0.0, 960.0, 540.0, ui.page)
  match self.voyage.battle {
    Some(battle) => self.draw_battle(canvas, battle)
    None =>
      match self.voyage.stage {
        Choose => self.draw_deals(canvas)
        News => self.draw_news(canvas)
        Trade => self.draw_market(canvas)
        _ => self.draw_chart(canvas)
      }
  }
  self.draw_status(canvas)
  let (line, urgent) = if self.notice.text() != "" {
    (self.notice.text(), self.notice.is_warning())
  } else {
    self.hint()
  }
  let color = if urgent { ui.orange } else { ui.sky }
  @kit.hint_bar(canvas, 8.0, 491.0, 944.0, 44.0, line, color~)
}

///|
fn draw_title(canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="遠い港まで",
    goal="蒸気船「かもめ号」で、じゃまをする船と撃ち合いながら10の区画を進みます。港に着けば勝ち、船体が0になると負けです。",
    steps=[
      {
        icon: (22, 14),
        color: ui.gold,
        text: "敵の船の部屋をクリックして、狙いを決めます。部屋によって効果が違います。",
      },
      {
        icon: gun_icon(Light),
        color: gun_color(Light),
        text: "装填が終わったら「撃つ」。敵の船体を0にすると勝ちです。",
      },
      {
        icon: (39, 12),
        color: ui.sky,
        text: "いつでも一時停止して、止めたまま指示を出せます。",
      },
    ],
    controls="マウスかタッチ  /  Enter 撃つ   Space 一時停止   G 倍速   M 消音",
  )
}

///|
fn draw_lesson(canvas : @kit.Canvas, lesson : Lesson) -> Unit {
  let w = 600.0
  let h = 132.0 + lesson.steps.length().to_double() * 58.0
  let (x, y) = @kit.window(canvas, w, h, lesson.title, head=18.0, dim=0.6)
  for i, step in lesson.steps {
    let top = y + 66.0 + i.to_double() * 58.0
    canvas.tile(step.icon, x + 26.0, top + 2.0, step.color)
    canvas.paragraph(x + 74.0, top, w - 100.0, step.text) |> ignore
  }
  canvas.button(
    "ready",
    370.0,
    y + h - 58.0,
    220.0,
    42.0,
    "戦いへ  [Enter]",
    hotkey=Enter,
    color=ui.go,
  )
}

///|
fn ShipGame::draw_status(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  let ship = self.voyage.ship
  canvas.rect(0.0, 0.0, 960.0, 34.0, ui.well)
  canvas.tile((39, 10), 8.0, 1.0, ui.bad)
  let low = ship.hull * 3 <= ship.max_hull
  let color = if low { ui.bad } else { ui.good }
  draw_hull_bar(canvas, 44.0, ship.hull, ship.max_hull, color)
  canvas.text(
    202.0,
    9.0,
    "船体 \{ship.hull}/\{ship.max_hull}",
    color=if low { ui.bad } else { ui.ink },
  )
  canvas.tile((41, 4), 304.0, 1.0, ui.gold)
  canvas.text(342.0, 9.0, "金貨 \{self.voyage.coins}", color=ui.gold)
  canvas.text(
    480.0,
    9.0,
    "区画 \{(self.voyage.column + 1).max(1)} / \{@sim.columns}",
    align=Center,
    color=ui.dim,
  )
  if self.voyage.battle is Some({ foe, .. }) {
    canvas.text(
      718.0,
      9.0,
      (if foe.bounty { "手ごわい" } else { "" }) + foe_name(foe.kind),
      align=Right,
      color=if foe.bounty { ui.bad } else { ui.orange },
    )
    draw_hull_bar(canvas, 728.0, foe.hull, foe.max_hull, ui.orange)
    canvas.text(952.0, 9.0, "\{foe.hull.max(0)}/\{foe.max_hull}", align=Right)
  } else {
    canvas.text(
      950.0,
      9.0,
      "動力 \{ship.reactor}   大砲 \{ship.guns.length()}門   乗員 \{ship.crew.length()}人",
      align=Right,
      color=ui.dim,
    )
  }
}

///|
fn draw_hull_bar(
  canvas : @kit.Canvas,
  x : Double,
  hull : Int32,
  whole : Int32,
  color : Int32,
) -> Unit {
  let ratio = hull.to_double() / whole.to_double()
  canvas.bar(x, 11.0, 150.0, 12.0, ratio, color, back=0x3a2029)
}
