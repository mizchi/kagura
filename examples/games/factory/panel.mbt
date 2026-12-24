///|
let side_x : Double = 736.0

///|
let side_w : Double = 216.0

///|
/// The right side: the order, the palette, what is selected, and time.
fn Factory::draw_side(self : Factory, canvas : @kit.Canvas) -> Unit {
  self.draw_order(canvas)
  self.draw_palette(canvas)
  canvas.panel(side_x, 282.0, side_w, 202.0)
  let here = match self.chosen {
    Some(at) => self.world.cell(at.0, at.1)
    None => Free
  }
  match here {
    Works(machine) => self.draw_inspector(canvas, machine)
    Line(belt) => draw_belt_info(canvas, belt)
    _ => self.draw_help(canvas)
  }
  canvas.button(
    "pause",
    side_x,
    490.0,
    124.0,
    42.0,
    if self.paused {
      "再開\n[Space]"
    } else {
      "一時停止\n[Space]"
    },
    selected=self.paused,
    hotkey=Space,
    color=0x3c7a4e,
  )
  canvas.button(
    "fast",
    side_x + 130.0,
    490.0,
    86.0,
    42.0,
    if self.fast {
      "4倍速\n[F]"
    } else {
      "早送り\n[F]"
    },
    selected=self.fast,
    hotkey=Char('F'),
  )
}

///|
/// The current order: how much is left, and whether it will make it.
fn Factory::draw_order(self : Factory, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let order = world.current()
  let forecast = world.forecast()
  let late = forecast.known && forecast.late > 0
  let left = world.left.max(0) / 60
  let (x, right) = (side_x + 12.0, side_x + side_w - 12.0)
  let border = if late { @kit.orange } else { @kit.panel_border }
  canvas.panel(side_x, 8.0, side_w, 122.0, border~)
  canvas.text(x, 18.0, "注文の期限まで", color=@kit.dim)
  canvas.text(
    right,
    18.0,
    @kit.clock(left),
    align=Right,
    color=if left < 30 || late { @kit.bad } else { @kit.gold },
  )
  draw_item(canvas, order.item, x + 12.0, 50.0, size=11.0)
  canvas.text(x + 32.0, 42.0, order.item.name())
  let count = "\{world.delivered} / \{order.count}"
  canvas.text(right, 42.0, count, align=Right)
  canvas.bar(
    x,
    66.0,
    side_w - 24.0,
    8.0,
    world.delivered.to_double() / order.count.to_double(),
    @kit.good,
  )
  canvas.text(
    x,
    82.0,
    "今 \{forecast.pace.round().to_int()}/分",
    color=if !forecast.known {
      @kit.dim
    } else if late {
      @kit.bad
    } else {
      @kit.good
    },
  )
  let needed = "必要 \{forecast.needed.ceil().to_int()}/分"
  canvas.text(right, 82.0, needed, align=Right, color=@kit.dim)
  let (text, color) = self.outlook(forecast)
  canvas.text(x, 104.0, text, color~)
}

///|
/// Whether the order will be filled in time.
fn Factory::outlook(
  self : Factory,
  forecast : @sim.Forecast,
) -> (String, Int32) {
  if self.world.delivered == 0 {
    ("まだ届いていません", @kit.dim)
  } else if !forecast.known {
    ("速さを測っています", @kit.dim)
  } else if forecast.late > hopeless {
    ("間に合いそうにない", @kit.bad)
  } else if forecast.late > 0 {
    ("\{forecast.late}秒 遅れる見込み", @kit.bad)
  } else {
    ("\{-forecast.late}秒 早く終わる見込み", @kit.good)
  }
}

///|
/// Nothing is selected: explain the tool in hand and the marks.
fn Factory::draw_help(self : Factory, canvas : @kit.Canvas) -> Unit {
  let x = side_x + 12.0
  let (title, body) = tool_help(self.tool)
  canvas.text(x, 292.0, title, color=@kit.gold)
  canvas.paragraph(x, 312.0, side_w - 22.0, body) |> ignore
  if self.tool is (Lay | Build(_)) {
    canvas.button(
      "turn",
      side_x + 118.0,
      286.0,
      90.0,
      24.0,
      "向き\{["→", "↓", "←", "↑"][self.hand]} [R]",
      hotkey=Char('R'),
    )
  }
  let loads = match self.tool {
    Build(kind) => self.world.workload(kind)
    _ => []
  }
  if loads.length() > 0 {
    draw_workload(canvas, loads)
  } else if self.world.miner_ready {
    self.draw_marks(canvas)
  }
}

///|
/// How hard the machines of the kind in hand work already.
fn draw_workload(canvas : @kit.Canvas, loads : Array[@sim.Workload]) -> Unit {
  let x = side_x + 12.0
  canvas.text(x, 376.0, "今ある台数と働き", color=@kit.dim)
  for i, load in loads {
    let y = 397.0 + i.to_double() * 20.0
    let share = (load.busy * 100.0).round().to_int()
    draw_item(canvas, load.item, x + 8.0, y + 8.0, size=7.0)
    canvas.text(x + 24.0, y, "\{load.item.name()} \{load.count}台")
    canvas.text(
      side_x + side_w - 12.0,
      y,
      "\{share}%",
      align=Right,
      color=if share >= 95 { @kit.gold } else { @kit.dim },
    )
  }
  canvas.text(x, 460.0, "100%なら増やす目安です", color=@kit.dim)
}

///|
/// What the marks on the machines mean.
fn Factory::draw_marks(self : Factory, canvas : @kit.Canvas) -> Unit {
  let x = side_x + 12.0
  let marks : Array[@sim.Mark] = if self.world.unlocked(Generator) {
    [Working, Hungry, Stuck, Dim]
  } else {
    [Working, Hungry, Stuck]
  }
  let top = 478.0 - marks.length().to_double() * 19.0
  for i, mark in marks {
    let y = top + i.to_double() * 19.0
    draw_mark(canvas, mark, x + 8.0, y + 8.0)
    canvas.text(x + 24.0, y, mark_name(mark), color=@kit.dim)
  }
}
