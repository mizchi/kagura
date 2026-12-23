///|
let side_x : Double = 736.0

///|
let side_w : Double = 216.0

///|
/// The right side: the order, the palette, what is selected, and time. Returns
/// what the pointed choice would add to the demand and supply of power.
fn Factory::draw_side(self : Factory, canvas : @kit.Canvas) -> (Int32, Int32) {
  self.draw_order(canvas)
  let mut change = self.draw_palette(canvas)
  canvas.panel(side_x, 282.0, side_w, 202.0)
  match self.chosen {
    Some(at) =>
      match self.world.cell(at.0, at.1) {
        Works(machine) => {
          let other = self.draw_inspector(canvas, machine)
          if other != (0, 0) {
            change = other
          }
        }
        Line(belt) => self.draw_belt_info(canvas, belt)
        _ => self.draw_help(canvas)
      }
    None => self.draw_help(canvas)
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
  |> ignore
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
  |> ignore
  change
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
  canvas.panel(
    side_x,
    8.0,
    side_w,
    122.0,
    border=if late { @kit.orange } else { @kit.panel_border },
  )
  canvas.text(x, 18.0, "注文の期限まで", color=@kit.dim)
  canvas.text(
    right,
    18.0,
    duration(left),
    align=Right,
    color=if left < 30 || late { @kit.bad } else { @kit.gold },
  )
  draw_item(canvas, order.item, x + 12.0, 50.0, size=11.0)
  canvas.text(x + 32.0, 42.0, order.item.name())
  canvas.text(
    right,
    42.0,
    "\{world.delivered} / \{order.count}",
    align=Right,
    color=@kit.ink,
  )
  canvas.bar(
    x,
    66.0,
    side_w - 24.0,
    8.0,
    world.delivered.to_double() / order.count.to_double(),
    @kit.good,
  )
  let pace = forecast.pace.round().to_int()
  let needed = forecast.needed.ceil().to_int()
  canvas.text(
    x,
    82.0,
    "今 \{pace}/分",
    color=if !forecast.known {
      @kit.dim
    } else if late {
      @kit.bad
    } else {
      @kit.good
    },
  )
  canvas.text(right, 82.0, "必要 \{needed}/分", align=Right, color=@kit.dim)
  let (text, color) = if world.delivered == 0 {
    ("まだ届いていません", @kit.dim)
  } else if !forecast.known {
    ("速さを測っています", @kit.dim)
  } else if late {
    (
      if forecast.late > 600 {
        "間に合いそうにない"
      } else {
        "\{forecast.late}秒 遅れる見込み"
      },
      @kit.bad,
    )
  } else {
    ("\{-forecast.late}秒 早く終わる見込み", @kit.good)
  }
  canvas.text(x, 104.0, text, color~)
}

///|
/// The things that can be placed, two in a row.
fn Factory::draw_palette(
  self : Factory,
  canvas : @kit.Canvas,
) -> (Int32, Int32) {
  let world = self.world
  let mut change = (0, 0)
  fn slot(index : Int32) -> (Double, Double) {
    (
      side_x + (index % 2).to_double() * 110.0,
      136.0 + (index / 2).to_double() * 48.0,
    )
  }

  fn card(
    x : Double,
    y : Double,
    name : String,
    price : String,
    key : String,
    fine : Bool,
  ) {
    canvas.text(x + 40.0, y + 5.0, name)
    canvas.text(
      x + 40.0,
      y + 23.0,
      price,
      color=if fine { @kit.gold } else { @kit.bad },
    )
    canvas.text(x + 101.0, y + 23.0, "[\{key}]", align=Right, color=@kit.dim)
  }

  let (x, y) = slot(0)
  canvas.button(
    "lay",
    x,
    y,
    106.0,
    42.0,
    "",
    selected=self.tool == Lay,
    hotkey=Char('1'),
  )
  |> ignore
  draw_arm(canvas, x + 20.0, y + 21.0, 0, 9.0, belt_edge)
  draw_arm(canvas, x + 20.0, y + 21.0, 2, 9.0, belt_edge)
  draw_chevron(canvas, x + 14.0, y + 21.0, 0, @kit.ink)
  draw_chevron(canvas, x + 26.0, y + 21.0, 0, @kit.ink)
  card(x, y, "ベルト", "\{@sim.belt_cost}", "1", world.money > 0)
  for i, kind in @sim.kinds {
    let (x, y) = slot(i + 1)
    let open = world.unlocked(kind)
    let held = self.tool == Build(kind)
    let hovered = canvas.button(
      build_id(kind),
      x,
      y,
      106.0,
      42.0,
      "",
      enabled=open,
      selected=held,
      hotkey=Char("2345"[i].unsafe_to_char()),
    )
    if !open {
      canvas.tile((0, 10), x + 4.0, y + 5.0, 0x5c6680)
      canvas.text(x + 40.0, y + 5.0, kind.name(), color=@kit.dim)
      canvas.text(
        x + 40.0,
        y + 23.0,
        if kind == Miner {
          "次に"
        } else {
          "注文\{kind.unlocked_at() + 1}"
        },
        color=@kit.dim,
      )
      continue
    }
    draw_face(
      canvas,
      kind,
      world.fresh_product(),
      x + 20.0,
      y + 21.0,
      0.3,
      true,
    )
    let cost = world.place_cost(kind)
    card(x, y, kind.name(), "\{cost}", "\{i + 2}", world.money >= cost)
    if hovered || (held && self.chosen is None) {
      change = match kind {
        Generator => (0, @sim.generator_output)
        Assembler if world.fresh_product().recipe().electric =>
          (@sim.electric_draw, 0)
        _ => (0, 0)
      }
    }
  }
  let (x, y) = slot(5)
  canvas.button(
    "take",
    x,
    y,
    106.0,
    42.0,
    "",
    selected=self.tool == Take,
    hotkey=Char('X'),
    color=0x6b3a3a,
  )
  |> ignore
  canvas.tile((40, 13), x + 4.0, y + 5.0, @kit.bad)
  card(x, y, "撤去", "全額", "X", true)
  change
}

///|
/// Nothing is selected: explain the tool in hand and the marks.
fn Factory::draw_help(self : Factory, canvas : @kit.Canvas) -> Unit {
  let x = side_x + 12.0
  let (title, body) = match self.tool {
    Look =>
      (
        "調べる", "設備かベルトをクリック\nすると、くわしく\n見られます。",
      )
    Lay =>
      (
        "ベルト", "なぞって引きます。\nクリックなら、\n1マスだけ置きます。",
      )
    Take => ("撤去", "払った額が全部戻ります。")
    Build(kind) => (kind.name(), kind_text(kind))
  }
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
    |> ignore
  }
  if self.tool is Build(kind) {
    let loads = self.world.workload(kind)
    if loads.length() > 0 {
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
      return
    }
  }
  if self.world.order > 0 || self.world.miner_ready {
    let marks : Array[@sim.Mark] = if self.world.order >= 3 {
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
}
