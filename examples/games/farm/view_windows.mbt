///|
fn Farm::draw_window(self : Farm, canvas : @kit.Canvas) -> Unit {
  match self.window {
    Closed => ()
    News => self.draw_news(canvas)
    Seeds | Tools => self.draw_shop(canvas)
    MineGate => self.draw_gate(canvas)
    Bedtime => self.draw_bedtime(canvas)
    Evening(report) => self.draw_evening(canvas, report)
  }
}

///|
fn Farm::draw_title(_self : Farm, canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="谷の畑",
    goal="\{@sim.last_day}日以内に \{@sim.goal} コインをためて、借りている谷の畑を買い取りましょう。作物を育てて売り、もうけを次の種や道具に使います。",
    steps=[
      {
        icon: (14, 6),
        color: leaf,
        text: "耕した土をクリックして種をまき、水をやる。水をもらった株は、寝ている間に育ちます。",
      },
      {
        icon: (41, 4),
        color: @kit.gold,
        text: "実ったら採って売る。店で新しい種を買い、畑を広げます。",
      },
      {
        icon: (39, 10),
        color: @kit.bad,
        text: "作業には体力を使う。時間は、歩くか作業をした時だけ進みます。使い切ったら家で寝ましょう。",
      },
    ],
    controls="マウスかタッチ  /  矢印・WASD 歩く   Space 作業   Z 寝る   M 消音",
  )
}

///|
fn Farm::draw_news(self : Farm, canvas : @kit.Canvas) -> Unit {
  guard news(self.world.day) is Some((icon, color, title, body)) else { return }
  canvas.modal(alpha=0.55)
  let lines = @kit.wrap(body, 440.0)
  let h = 150.0 + lines.length().to_double() * 18.0
  let (x, y) = (200.0, ((540.0 - h) / 2.0).round())
  canvas.panel(x, y, 560.0, h, border=color)
  canvas.tile(icon, x + 24.0, y + 40.0, color, size=3.0)
  canvas.text(
    x + 96.0,
    y + 22.0,
    "\{self.world.day}日目の朝",
    color=@kit.dim,
  )
  canvas.text(x + 96.0, y + 44.0, title, color~)
  canvas.text(x + 96.0, y + 72.0, lines.join("\n"))
  canvas.button(
    "ok",
    x + 190.0,
    y + h - 60.0,
    180.0,
    42.0,
    "わかりました [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}

///|
fn Farm::draw_bedtime(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let dry = world.count_plots(plot => plot.thirsty())
  let (title, body) = if dry > 0 {
    (
      "水がまだの株が\{dry}株あります",
      "このまま寝ると、その株は今夜育ちません。\n残りの体力 \{world.stamina} で、\{(world.stamina / world.water_cost()).min(dry)}株に水をやれます。",
    )
  } else {
    (
      "体力が \{world.stamina} 残っています",
      "寝ると明日の朝になり、今日の残りは使えません。\n畑を耕す、野草を刈る、鉱山へ行くなどに使えます。",
    )
  }
  canvas.modal(alpha=0.55)
  canvas.panel(220.0, 180.0, 520.0, 180.0, border=@kit.orange)
  canvas.text(480.0, 204.0, title, align=Center, color=@kit.orange)
  canvas.text(480.0, 234.0, body, align=Center)
  canvas.button(
    "stay",
    250.0,
    296.0,
    220.0,
    42.0,
    "畑に戻る [Esc]",
    color=0x3c7a4e,
  )
  |> ignore
  canvas.button("sleep", 490.0, 296.0, 220.0, 42.0, "このまま寝る")
  |> ignore
}

///|
fn Farm::draw_gate(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.modal(alpha=0.55)
  let (x, y, w) = (200.0, 100.0, 560.0)
  canvas.panel(x, y, w, 330.0, border=0xb98a4e)
  canvas.text(x + 24.0, y + 20.0, "鉱山", color=@kit.gold)
  canvas.text(
    x + w - 24.0,
    y + 20.0,
    "体力 \{world.stamina}   時刻 \{clock_text(world.minute)}",
    align=Right,
  )
  canvas.text(
    x + 24.0,
    y + 46.0,
    "岩と鉱石の場所は毎朝変わります。一度着いた階へは直接行けます。",
    color=@kit.dim,
  )
  for floor in 1..<=@sim.cave_floors {
    let top = y + 76.0 + (floor - 1).to_double() * 62.0
    let known = floor <= world.deepest
    canvas.panel(x + 16.0, top, w - 32.0, 54.0, fill=0x222b40)
    canvas.text(
      x + 30.0,
      top + 9.0,
      "地下\{floor}階",
      color=if known { @kit.ink } else { @kit.dim },
    )
    canvas.text(
      x + 30.0,
      top + 29.0,
      "岩1つ 体力\{world.break_cost(floor)}",
      color=@kit.dim,
    )
    if known {
      let (copper, crystal, gold) = @sim.cave_ores(floor)
      let mut slot = 0
      for ore in [(@sim.Good::Copper, copper), (Crystal, crystal), (Gold, gold)] {
        if ore.1 > 0 {
          let left = x + 160.0 + slot.to_double() * 84.0
          canvas.text(
            left,
            top + 19.0,
            "\{good_name(ore.0)} \{ore.1}",
            color=good_color(ore.0),
          )
          slot += 1
        }
      }
    } else {
      canvas.text(
        x + 160.0,
        top + 19.0,
        "地下\{floor - 1}階の階段を見つけると入れます",
        color=@kit.dim,
      )
    }
    if known {
      canvas.button(
        "floor_\{floor}",
        x + w - 126.0,
        top + 7.0,
        100.0,
        38.0,
        "入る",
        color=0x3c7a4e,
      )
      |> ignore
    }
  }
  canvas.button(
    "close",
    x + w / 2.0 - 80.0,
    y + 274.0,
    160.0,
    40.0,
    "戻る [Esc]",
  )
  |> ignore
}

///|
/// The books of the day, then what tomorrow brings.
fn Farm::draw_evening(
  self : Farm,
  canvas : @kit.Canvas,
  report : @sim.Report,
) -> Unit {
  let world = self.world
  canvas.modal(alpha=0.86)
  // Tall enough for whatever ripens overnight.
  let rows = report.ripe.length() + (if report.eggs > 0 { 1 } else { 0 })
  let body = (rows.to_double() * 32.0 + 70.0).max(136.0)
  let (x, w, h) = (190.0, 580.0, body + 206.0)
  let y = ((540.0 - h) / 2.0).round()
  canvas.panel(x, y, w, h, border=0x6a6ab0)
  canvas.text(
    480.0,
    y + 18.0,
    "\{report.day}日目の終わり",
    size=2.0,
    align=Center,
    color=@kit.gold,
  )
  fn row(at : Double, name : String, value : String, color : Int32) {
    canvas.text(x + 40.0, at, name, color=@kit.dim)
    canvas.text(x + 268.0, at, value, align=Right, color~)
  }

  row(y + 70.0, "売上", "+\{report.earned}", @kit.good)
  canvas.text(
    x + 40.0,
    y + 90.0,
    "うち かごを夜に売った分 \{report.shipped}",
    color=@kit.dim,
  )
  row(y + 114.0, "使ったお金", "-\{report.spent}", @kit.orange)
  row(y + 138.0, "所持金", "\{world.money}", @kit.gold)
  canvas.bar(
    x + 40.0,
    y + 164.0,
    228.0,
    10.0,
    world.money.to_double() / @sim.goal.to_double(),
    @kit.gold,
  )
  let short = @sim.goal - world.money
  canvas.text(
    x + 40.0,
    y + 180.0,
    if short > 0 {
      "目標まで あと \{short}"
    } else {
      "目標に届きました"
    },
  )
  canvas.rect(x + 290.0, y + 66.0, 1.0, body, @kit.panel_border)
  if world.status == Playing {
    self.draw_tomorrow(canvas, report, x + 312.0, y + 70.0)
  } else {
    canvas.text(
      x + 312.0,
      y + 70.0,
      if world.status == Won {
        "目標のお金がたまりました。\n谷の畑を買い取れます。"
      } else {
        "期限の\{@sim.last_day}日が終わりました。\n谷の畑は買い取れません。"
      },
      color=if world.status == Won { @kit.good } else { @kit.orange },
    )
  }
  // Only what went wrong gets words here.
  let warnings : Array[String] = []
  if report.dry > 0 {
    warnings.push(
      "水のない株が\{report.dry}株あり、今夜は育ちませんでした。",
    )
  }
  if report.late {
    warnings.push(
      "外で夜になり、疲れが残りました。明日の体力は\{@sim.tired_stamina}から始まります。",
    )
  }
  if warnings.length() == 0 && world.status == Playing {
    let value = world.field_value()
    warnings.push(
      if value > 0 {
        "今の畑を世話し続けると、最終日までに あと\{value}コイン分採れます。"
      } else {
        "畑が空です。明日は店で種を買ってまきましょう。"
      },
    )
  }
  for i, line in warnings {
    canvas.text(
      480.0,
      y + body + 84.0 + i.to_double() * 22.0,
      line,
      align=Center,
      color=if report.dry > 0 || report.late { @kit.orange } else { @kit.ink },
    )
  }
  canvas.button(
    "next",
    480.0 - 120.0,
    y + h - 62.0,
    240.0,
    44.0,
    if world.status == Playing {
      "\{world.day}日目へ [Enter]"
    } else {
      "結果を見る [Enter]"
    },
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}

///|
fn Farm::draw_tomorrow(
  self : Farm,
  canvas : @kit.Canvas,
  report : @sim.Report,
  x : Double,
  y : Double,
) -> Unit {
  let rain = self.world.raining()
  canvas.text(x, y, "明日の見込み", color=@kit.dim)
  canvas.text(
    x,
    y + 24.0,
    if rain {
      "天気は雨。水やりは要りません"
    } else {
      "天気は晴れ"
    },
    color=if rain { @kit.sky } else { @kit.ink },
  )
  if report.ripe.length() == 0 && report.eggs == 0 {
    canvas.text(
      x,
      y + 52.0,
      "明日採れるものはありません",
      color=@kit.dim,
    )
    return
  }
  canvas.text(x, y + 48.0, "明日採れるもの", color=@kit.dim)
  for i, entry in report.ripe {
    let top = y + 66.0 + i.to_double() * 32.0
    draw_produce(canvas, entry.0, x + 14.0, top + 13.0)
    canvas.text(x + 36.0, top + 6.0, "\{crop_name(entry.0)} ×\{entry.1}")
    canvas.text(
      x + 238.0,
      top + 6.0,
      "+\{entry.0.info().price * entry.1}",
      align=Right,
      color=@kit.gold,
    )
  }
  if report.eggs > 0 {
    let top = y + 66.0 + report.ripe.length().to_double() * 32.0
    canvas.tile((34, 17), x - 2.0, top - 2.0, good_color(Egg))
    canvas.text(x + 36.0, top + 6.0, "卵 ×\{report.eggs}")
    canvas.text(
      x + 238.0,
      top + 6.0,
      "+\{@sim.Good::Egg.price() * report.eggs}",
      align=Right,
      color=@kit.gold,
    )
  }
}

///|
let trade_colors : Array[Int32] = [0x7bd88f, 0xe8894a, 0xfff2d6, 0xcdf09a]

///|
/// The verdict, with every day's income under it.
fn Farm::draw_result(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let lines = self.review()
  canvas.shifted(0.0, -72.0, () => {
    @kit.result_card(
      canvas,
      won=world.status == Won,
      title=if world.status == Won {
        "谷の畑を買い取った"
      } else {
        "目標に届かなかった"
      },
      lines~,
    )
  })
  let (x, y, w, h) = (200.0, 404.0, 560.0, 126.0)
  canvas.panel(x, y, w, h)
  canvas.text(x + 14.0, y + 10.0, "日ごとの売上", color=@kit.dim)
  for i, name in ["畑", "鉱山", "卵", "野草"] {
    let left = x + 330.0 + i.to_double() * 58.0
    canvas.rect(left, y + 12.0, 10.0, 10.0, trade_colors[i])
    canvas.text(left + 14.0, y + 10.0, name, color=@kit.dim)
  }
  let most = world.books.fold(init=1, (most, book) => most.max(book.income()))
  for i, book in world.books {
    let left = x + 16.0 + i.to_double() * 45.0
    let mut base = y + h - 24.0
    for kind, amount in book.earned {
      let tall = amount.to_double() / most.to_double() * 54.0
      base -= tall
      canvas.rect(left + 3.0, base, 28.0, tall, trade_colors[kind])
    }
    if book.income() == most {
      canvas.text(left + 17.0, base - 17.0, "\{most}", align=Center)
    }
    canvas.text(
      left + 17.0,
      y + h - 20.0,
      "\{i + 1}",
      align=Center,
      color=@kit.dim,
    )
  }
}
