///|
/// Color of the button that goes on, or buys.
let go_on : Int32 = 0x3c7a4e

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
fn draw_title(canvas : @kit.Canvas) -> Unit {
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
  let lines = @kit.wrap(body, 440.0)
  let h = 150.0 + lines.length().to_double() * 18.0
  let (x, y) = @kit.open_box(canvas, 560.0, h, border=color, dim=0.55)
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
    color=go_on,
  )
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
  let color = @kit.orange
  let (x, y) = @kit.open_box(canvas, 520.0, 180.0, border=color, dim=0.55)
  canvas.text(x + 260.0, y + 24.0, title, align=Center, color~)
  canvas.text(x + 260.0, y + 54.0, body, align=Center)
  canvas.button(
    "stay",
    x + 30.0,
    y + 116.0,
    220.0,
    42.0,
    "畑に戻る [Esc]",
    color=go_on,
  )
  canvas.button(
    "sleep",
    x + 270.0,
    y + 116.0,
    220.0,
    42.0,
    "このまま寝る",
  )
}

///|
fn Farm::draw_gate(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let w = 560.0
  let (x, y) = @kit.open_box(
    canvas,
    w,
    330.0,
    y=100.0,
    border=0xb98a4e,
    dim=0.55,
  )
  canvas.text(x + 24.0, y + 20.0, "鉱山", color=@kit.gold)
  canvas.text(
    x + w - 24.0,
    y + 20.0,
    "体力 \{world.stamina}   時刻 \{@kit.clock(world.minute)}",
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
    self.draw_gate_floor(canvas, floor, x + 16.0, top, w - 32.0)
  }
  canvas.button(
    "close",
    x + w / 2.0 - 80.0,
    y + 274.0,
    160.0,
    40.0,
    "戻る [Esc]",
  )
}

///|
/// One floor of the mine: what it holds, or how to get there first.
fn Farm::draw_gate_floor(
  self : Farm,
  canvas : @kit.Canvas,
  floor : Int32,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let known = floor <= self.world.deepest
  canvas.panel(x, y, w, 54.0, fill=0x222b40)
  let color = if known { @kit.ink } else { @kit.dim }
  canvas.text(x + 14.0, y + 9.0, "地下\{floor}階", color~)
  let cost = self.world.break_cost(floor)
  canvas.text(x + 14.0, y + 29.0, "岩1つ 体力\{cost}", color=@kit.dim)
  if !known {
    let text = "地下\{floor - 1}階の階段を見つけると入れます"
    canvas.text(x + 144.0, y + 19.0, text, color=@kit.dim)
    return
  }
  for i, ore in @sim.cave_ores(floor) {
    let left = x + 144.0 + i.to_double() * 84.0
    let text = "\{good_name(ore.0)} \{ore.1}"
    canvas.text(left, y + 19.0, text, color=good_color(ore.0))
  }
  let id = "floor_\{floor}"
  canvas.button(id, x + w - 110.0, y + 7.0, 100.0, 38.0, "入る", color=go_on)
}

///|
/// The books of the day, then what tomorrow brings.
fn Farm::draw_evening(
  self : Farm,
  canvas : @kit.Canvas,
  report : @sim.Report,
) -> Unit {
  let world = self.world
  // Tall enough for whatever ripens overnight.
  let rows = report.ripe.length() + (if report.eggs > 0 { 1 } else { 0 })
  let body = (rows.to_double() * 32.0 + 70.0).max(136.0)
  let h = body + 206.0
  let title = "\{report.day}日目の終わり"
  let (x, y) = @kit.window(
    canvas,
    580.0,
    h,
    title,
    border=0x6a6ab0,
    head=18.0,
    dim=0.86,
  )
  self.draw_books(canvas, report, x + 40.0, y + 70.0)
  canvas.rect(x + 290.0, y + 66.0, 1.0, body, @kit.panel_border)
  let (right, top) = (x + 312.0, y + 70.0)
  match world.status {
    Playing => self.draw_tomorrow(canvas, report, right, top)
    Won => {
      let text = "目標のお金がたまりました。\n谷の畑を買い取れます。"
      canvas.text(right, top, text, color=@kit.good)
    }
    Lost => {
      let text = "期限の\{@sim.last_day}日が終わりました。\n谷の畑は買い取れません。"
      canvas.text(right, top, text, color=@kit.orange)
    }
  }
  let wrong = report.dry > 0 || report.late
  for i, line in self.evening_notes(report) {
    canvas.text(
      480.0,
      y + body + 84.0 + i.to_double() * 22.0,
      line,
      align=Center,
      color=if wrong { @kit.orange } else { @kit.ink },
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
    color=go_on,
  )
}

///|
/// Money that came and went today, and how far the goal is.
fn Farm::draw_books(
  self : Farm,
  canvas : @kit.Canvas,
  report : @sim.Report,
  x : Double,
  y : Double,
) -> Unit {
  fn row(at : Double, name : String, value : String, color : Int32) {
    canvas.text(x, at, name, color=@kit.dim)
    canvas.text(x + 228.0, at, value, align=Right, color~)
  }

  let money = self.world.money
  row(y, "売上", "+\{report.earned}", @kit.good)
  let shipped = "うち かごを夜に売った分 \{report.shipped}"
  canvas.text(x, y + 20.0, shipped, color=@kit.dim)
  row(y + 44.0, "使ったお金", "-\{report.spent}", @kit.orange)
  row(y + 68.0, "所持金", "\{money}", @kit.gold)
  let part = money.to_double() / @sim.goal.to_double()
  canvas.bar(x, y + 94.0, 228.0, 10.0, part, @kit.gold)
  let short = @sim.goal - money
  canvas.text(
    x,
    y + 110.0,
    if short > 0 {
      "目標まで あと \{short}"
    } else {
      "目標に届きました"
    },
  )
}

///|
/// What went wrong, or else where the field is heading.
fn Farm::evening_notes(self : Farm, report : @sim.Report) -> Array[String] {
  let notes : Array[String] = []
  if report.dry > 0 {
    notes.push(
      "水のない株が\{report.dry}株あり、今夜は育ちませんでした。",
    )
  }
  if report.late {
    notes.push(
      "外で夜になり、疲れが残りました。明日の体力は\{@sim.tired_stamina}から始まります。",
    )
  }
  if notes.is_empty() && self.world.status == Playing {
    let value = self.world.field_value()
    notes.push(
      if value > 0 {
        "今の畑を世話し続けると、最終日までに あと\{value}コイン分採れます。"
      } else {
        "畑が空です。明日は店で種を買ってまきましょう。"
      },
    )
  }
  notes
}

///|
fn Farm::draw_tomorrow(
  self : Farm,
  canvas : @kit.Canvas,
  report : @sim.Report,
  x : Double,
  y : Double,
) -> Unit {
  canvas.text(x, y, "明日の見込み", color=@kit.dim)
  let (weather, color) = if self.world.raining() {
    ("天気は雨。水やりは要りません", @kit.sky)
  } else {
    ("天気は晴れ", @kit.ink)
  }
  canvas.text(x, y + 24.0, weather, color~)
  if report.ripe.is_empty() && report.eggs == 0 {
    canvas.text(
      x,
      y + 52.0,
      "明日採れるものはありません",
      color=@kit.dim,
    )
    return
  }
  canvas.text(x, y + 48.0, "明日採れるもの", color=@kit.dim)
  fn row(top : Double, name : String, worth : Int32) {
    canvas.text(x + 36.0, top + 6.0, name)
    let right = x + 238.0
    canvas.text(right, top + 6.0, "+\{worth}", align=Right, color=@kit.gold)
  }

  for i, entry in report.ripe {
    let (crop, count) = entry
    let top = y + 66.0 + i.to_double() * 32.0
    draw_produce(canvas, crop, x + 14.0, top + 13.0)
    row(top, "\{crop_name(crop)} ×\{count}", crop.info().price * count)
  }
  if report.eggs > 0 {
    let top = y + 66.0 + report.ripe.length().to_double() * 32.0
    canvas.tile((34, 17), x - 2.0, top - 2.0, good_color(Egg))
    let worth = @sim.Good::Egg.price() * report.eggs
    row(top, "卵 ×\{report.eggs}", worth)
  }
}

///|
fn Farm::draw_result(self : Farm, canvas : @kit.Canvas) -> Unit {
  let won = self.world.status == Won
  let lines = self.review()
  canvas.shifted(0.0, -72.0, () => {
    @kit.result_card(
      canvas,
      won~,
      title=if won {
        "谷の畑を買い取った"
      } else {
        "目標に届かなかった"
      },
      lines~,
    )
  })
  draw_income(canvas, self.world.books)
}

///|
/// Name and color of each of `@sim.trades` in the chart.
let trade_marks : Array[(String, Int32)] = [
  ("畑", 0x7bd88f),
  ("鉱山", 0xe8894a),
  ("卵", 0xfff2d6),
  ("野草", 0xcdf09a),
]

///|
/// Every day's income, one bar a day.
fn draw_income(canvas : @kit.Canvas, books : Array[@sim.DayBook]) -> Unit {
  let (x, y, w, h) = (200.0, 404.0, 560.0, 126.0)
  canvas.panel(x, y, w, h)
  canvas.text(x + 14.0, y + 10.0, "日ごとの売上", color=@kit.dim)
  for i, mark in trade_marks {
    let left = x + 330.0 + i.to_double() * 58.0
    canvas.rect(left, y + 12.0, 10.0, 10.0, mark.1)
    canvas.text(left + 14.0, y + 10.0, mark.0, color=@kit.dim)
  }
  let most = books.fold(init=1, (most, book) => most.max(book.income()))
  for i, book in books {
    let left = x + 16.0 + i.to_double() * 45.0
    let mut base = y + h - 24.0
    for kind, amount in book.earned {
      let tall = amount.to_double() / most.to_double() * 54.0
      base -= tall
      canvas.rect(left + 3.0, base, 28.0, tall, trade_marks[kind].1)
    }
    let middle = left + 17.0
    if book.income() == most {
      canvas.text(middle, base - 17.0, "\{most}", align=Center)
    }
    let day = "\{i + 1}"
    canvas.text(middle, y + h - 20.0, day, align=Center, color=@kit.dim)
  }
}
