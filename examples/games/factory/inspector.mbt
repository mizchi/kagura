///|
/// What keeps this machine from working, by name.
fn Factory::state_text(self : Factory, machine : @sim.Machine) -> String {
  let world = self.world
  match world.mark(machine) {
    Working => "動いています"
    Dim => "電力が足りません"
    Stuck =>
      if world.links(machine.x, machine.y, machine.direction) {
        "この先が詰まっています"
      } else {
        "出口の先がありません"
      }
    Hungry => {
      if machine.kind == Furnace {
        return "鉱石を待っています"
      }
      let missing = machine
        .inputs()
        .iter()
        .find_first(item => machine.stock[item.index()] == 0)
      match missing {
        Some(item) => "\{item.name()}を待っています"
        None => "材料を待っています"
      }
    }
  }
}

///|
fn Factory::draw_inspector(
  self : Factory,
  canvas : @kit.Canvas,
  machine : @sim.Machine,
) -> (Int32, Int32) {
  let world = self.world
  let x = side_x + 12.0
  let mark = world.mark(machine)
  let mut change = (0, 0)
  let product = machine.product.name()
  let title = match machine.kind {
    Generator => "発電機"
    Furnace if !machine.used => "炉"
    kind => "\{kind.name()}: \{product}"
  }
  canvas.text(x, 292.0, title, color=@kit.gold)
  draw_mark(canvas, mark, x + 8.0, 320.0)
  canvas.text(x + 22.0, 312.0, self.state_text(machine), color=mark_color(mark))
  let pace = machine.pace().round().to_int()
  let capacity = machine.capacity()
  canvas.text(x, 334.0, "今 \{pace}/分")
  canvas.text(
    side_x + side_w - 12.0,
    334.0,
    "能力 \{capacity}/分",
    align=Right,
    color=@kit.dim,
  )
  canvas.bar(
    x,
    354.0,
    side_w - 24.0,
    6.0,
    pace.to_double() / capacity.to_double(),
    mark_color(mark),
  )
  let inputs = machine.inputs()
  if inputs.length() > 0 {
    canvas.text(x, 366.0, "中の材料", color=@kit.dim)
    for i, item in inputs {
      let left = x + 76.0 + i.to_double() * 60.0
      draw_item(canvas, item, left + 8.0, 374.0, size=7.0)
      canvas.text(
        left + 20.0,
        366.0,
        "\{machine.stock[item.index()]}/\{@sim.stock_limit}",
      )
    }
  }
  if machine.kind == Assembler {
    let open = @sim.assembled.filter(item => {
      @sim.orders.iter().any(order => order.item == item) &&
      world.order >= item.index() - 3
    })
    for i, item in open {
      let left = side_x + 8.0 + i.to_double() * 68.0
      canvas.button(
        make_id(item),
        left,
        388.0,
        64.0,
        28.0,
        "",
        selected=machine.product == item,
      )
      let hovered = canvas.points_at(make_id(item))
      draw_item(canvas, item, left + 32.0, 402.0, size=9.0)
      if hovered && item.recipe().electric && !machine.electric {
        change = (@sim.electric_draw, 0)
      }
    }
  } else {
    let text = match machine.kind {
      Miner => "掘る物はなくなりません。"
      Furnace =>
        "鉄鉱石は鉄板に、\n銅鉱石は銅板になります。"
      _ =>
        "燃えている間、電力 \{@sim.generator_output} を出します。"
    }
    canvas.paragraph(x, 384.0, side_w - 22.0, text, color=@kit.dim) |> ignore
  }
  if machine.kind != Generator && world.order >= 3 {
    let fixed = !machine.can_switch_drive()
    canvas.button(
      "drive",
      side_x + 8.0,
      422.0,
      side_w - 16.0,
      26.0,
      if fixed {
        "電動 (この品に必要)"
      } else if machine.electric {
        "電動をやめる +\{@sim.electric_cost} [E]"
      } else {
        "電動で2倍 -\{@sim.electric_cost} [E]"
      },
      enabled=!fixed,
      hotkey=Char('E'),
      color=0x62509a,
    )
    let hovered = canvas.points_at("drive")
    if hovered && !fixed {
      change = if machine.electric {
        (-@sim.electric_draw, 0)
      } else {
        (@sim.electric_draw, 0)
      }
    }
  }
  self.draw_edit(canvas, machine.spent, machine.kind != Generator)
  change
}

///|
/// Turn and remove, for whatever is selected.
fn Factory::draw_edit(
  _self : Factory,
  canvas : @kit.Canvas,
  refund : Int32,
  turns : Bool,
) -> Unit {
  canvas.button(
    "turn",
    side_x + 8.0,
    453.0,
    96.0,
    26.0,
    "回す [R]",
    enabled=turns,
    hotkey=Char('R'),
  )
  canvas.button(
    "remove",
    side_x + 112.0,
    453.0,
    96.0,
    26.0,
    "撤去 +\{refund}",
    color=0x6b3a3a,
  )
}

///|
fn Factory::draw_belt_info(
  self : Factory,
  canvas : @kit.Canvas,
  belt : @sim.Belt,
) -> Unit {
  let x = side_x + 12.0
  let (title, body) = if belt.cross {
    (
      "立体交差", "2本のベルトが、混ざらずにまっすぐ通ります。",
    )
  } else if belt.is_fork() {
    (
      "分かれ道", "受け取れる行き先へ、順番に1個ずつ送ります。",
    )
  } else {
    ("ベルト", "横から入る品物は、交互に合流します。")
  }
  canvas.text(x, 292.0, title, color=@kit.gold)
  let pace = belt.pace().round().to_int()
  canvas.text(x, 314.0, "今 \{pace}/分")
  canvas.text(
    side_x + side_w - 12.0,
    314.0,
    "最大 \{@sim.belt_pace}/分",
    align=Right,
    color=@kit.dim,
  )
  canvas.bar(
    x,
    334.0,
    side_w - 24.0,
    6.0,
    pace.to_double() / @sim.belt_pace.to_double(),
    @kit.sky,
  )
  canvas.paragraph(x, 348.0, side_w - 22.0, body, color=@kit.dim) |> ignore
  canvas.button(
    "clear",
    side_x + 8.0,
    420.0,
    side_w - 16.0,
    28.0,
    "上の品物を除く [C]",
    hotkey=Char('C'),
  )
  self.draw_edit(canvas, @sim.belt_cost, !belt.cross)
}
