///|
impl @kit.Game for ShipGame with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night)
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
  let (hint, alarm) = if self.notice.text() != "" {
    (self.notice.text(), self.notice.is_warning())
  } else {
    self.hint()
  }
  @kit.hint_bar(
    canvas,
    8.0,
    491.0,
    944.0,
    44.0,
    hint,
    color=if alarm { @kit.orange } else { @kit.sky },
  )
  match self.screen.current() {
    Title =>
      @kit.title_card(
        canvas,
        title="遠い港まで",
        goal="蒸気船「かもめ号」で、じゃまをする船と撃ち合いながら10の区画を進みます。港に着けば勝ち、船体が0になると負けです。",
        steps=[
          {
            icon: (22, 14),
            color: @kit.gold,
            text: "敵の船の部屋をクリックして、狙いを決めます。部屋によって効果が違います。",
          },
          {
            icon: gun_icon(Light),
            color: gun_color(Light),
            text: "装填が終わったら「撃つ」。敵の船体を0にすると勝ちです。",
          },
          {
            icon: (39, 12),
            color: @kit.sky,
            text: "いつでも一時停止して、止めたまま指示を出せます。",
          },
        ],
        controls="マウスかタッチ  /  Enter 撃つ   Space 一時停止   G 倍速   M 消音",
      )
    Teach =>
      if lesson(self.voyage.column) is Some(lesson) {
        draw_lesson(canvas, lesson)
      }
    Over =>
      @kit.result_card(
        canvas,
        won=self.voyage.stage == Arrived,
        title=if self.voyage.stage == Arrived {
          "港に着いた"
        } else {
          "船が沈んだ"
        },
        lines=self.review(),
      )
    Play => ()
  }
}

///|
fn draw_lesson(canvas : @kit.Canvas, lesson : Lesson) -> Unit {
  canvas.modal(alpha=0.6)
  let w = 600.0
  let x = 180.0
  let h = 132.0 + lesson.steps.length().to_double() * 58.0
  let y = ((540.0 - h) / 2.0).round()
  canvas.panel(x, y, w, h, border=@kit.gold)
  canvas.text(
    480.0,
    y + 18.0,
    lesson.title,
    size=2.0,
    align=Center,
    color=@kit.gold,
  )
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
    color=0x3c7a4e,
  )
}

///|
fn ShipGame::draw_status(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  let ship = self.voyage.ship
  canvas.rect(0.0, 0.0, 960.0, 34.0, 0x141b2b)
  canvas.tile((39, 10), 8.0, 1.0, @kit.bad)
  let low = ship.hull * 3 <= ship.max_hull
  canvas.bar(
    44.0,
    11.0,
    150.0,
    12.0,
    ship.hull.to_double() / ship.max_hull.to_double(),
    if low {
      @kit.bad
    } else {
      @kit.good
    },
    back=0x3a2029,
  )
  canvas.text(
    202.0,
    9.0,
    "船体 \{ship.hull}/\{ship.max_hull}",
    color=if low { @kit.bad } else { @kit.ink },
  )
  canvas.tile((41, 4), 304.0, 1.0, @kit.gold)
  canvas.text(342.0, 9.0, "金貨 \{self.voyage.coins}", color=@kit.gold)
  canvas.text(
    480.0,
    9.0,
    "区画 \{(self.voyage.column + 1).max(1)} / \{@sim.columns}",
    align=Center,
    color=@kit.dim,
  )
  guard self.voyage.battle is Some(battle) else {
    canvas.text(
      950.0,
      9.0,
      "動力 \{ship.reactor}   大砲 \{ship.guns.length()}門   乗員 \{ship.crew.length()}人",
      align=Right,
      color=@kit.dim,
    )
    return
  }
  let foe = battle.foe
  canvas.text(
    718.0,
    9.0,
    (if foe.bounty { "手ごわい" } else { "" }) + foe_name(foe.kind),
    align=Right,
    color=if foe.bounty { @kit.bad } else { @kit.orange },
  )
  canvas.bar(
    728.0,
    11.0,
    150.0,
    12.0,
    foe.hull.to_double() / foe.max_hull.to_double(),
    @kit.orange,
    back=0x3a2029,
  )
  canvas.text(952.0, 9.0, "\{foe.hull.max(0)}/\{foe.max_hull}", align=Right)
}
