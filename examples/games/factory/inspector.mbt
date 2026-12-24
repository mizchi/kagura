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
/// The products an assembler can be set to: those ordered so far. Empty for
/// other machines.
fn Factory::products(
  self : Factory,
  machine : @sim.Machine,
) -> Array[@sim.Item] {
  if machine.kind != Assembler {
    return []
  }
  let asked = @sim.orders[:self.world.order + 1]
  @sim.assembled.filter(item => asked.iter().any(order => order.item == item))
}

///|
/// Whether there is a button for the electric drive.
fn Factory::offers_drive(self : Factory, machine : @sim.Machine) -> Bool {
  machine.kind != Generator && self.world.unlocked(Generator)
}

///|
fn Factory::draw_inspector(
  self : Factory,
  canvas : @kit.Canvas,
  machine : @sim.Machine,
) -> Unit {
  let x = side_x + 12.0
  let mark = self.world.mark(machine)
  let color = mark_color(mark)
  let title = match machine.kind {
    Generator => "発電機"
    Furnace if !machine.used => "炉"
    kind => "\{kind.name()}: \{machine.product.name()}"
  }
  canvas.text(x, 292.0, title, color=@kit.gold)
  draw_mark(canvas, mark, x + 8.0, 320.0)
  canvas.text(x + 22.0, 312.0, self.state_text(machine), color~)
  let most = machine.capacity()
  draw_pace(canvas, 334.0, machine.pace(), most, "能力 \{most}/分", color)
  draw_stock(canvas, machine)
  if machine.kind == Assembler {
    self.draw_products(canvas, machine)
  } else {
    let text = machine_note(machine.kind)
    canvas.paragraph(x, 384.0, side_w - 22.0, text, color=@kit.dim) |> ignore
  }
  if self.offers_drive(machine) {
    draw_drive(canvas, machine)
  }
  draw_edit(canvas, machine.spent, machine.kind != Generator)
}

///|
/// Items per minute now, beside the most there could be.
fn draw_pace(
  canvas : @kit.Canvas,
  y : Double,
  pace : Double,
  most : Int32,
  limit : String,
  color : Int32,
) -> Unit {
  let x = side_x + 12.0
  let w = side_w - 24.0
  let pace = pace.round()
  canvas.text(x, y, "今 \{pace.to_int()}/分")
  canvas.text(x + w, y, limit, align=Right, color=@kit.dim)
  canvas.bar(x, y + 20.0, w, 6.0, pace / most.to_double(), color)
}

///|
/// The materials inside a machine.
fn draw_stock(canvas : @kit.Canvas, machine : @sim.Machine) -> Unit {
  let inputs = machine.inputs()
  if inputs.length() == 0 {
    return
  }
  let x = side_x + 12.0
  canvas.text(x, 366.0, "中の材料", color=@kit.dim)
  for i, item in inputs {
    let left = x + 76.0 + i.to_double() * 60.0
    let held = "\{machine.stock[item.index()]}/\{@sim.stock_limit}"
    draw_item(canvas, item, left + 8.0, 374.0, size=7.0)
    canvas.text(left + 20.0, 366.0, held)
  }
}

///|
fn Factory::draw_products(
  self : Factory,
  canvas : @kit.Canvas,
  machine : @sim.Machine,
) -> Unit {
  for i, item in self.products(machine) {
    let left = side_x + 8.0 + i.to_double() * 68.0
    let selected = machine.product == item
    canvas.button(make_id(item), left, 388.0, 64.0, 28.0, "", selected~)
    draw_item(canvas, item, left + 32.0, 402.0, size=9.0)
  }
}

///|
fn draw_drive(canvas : @kit.Canvas, machine : @sim.Machine) -> Unit {
  let enabled = machine.can_switch_drive()
  canvas.button(
    "drive",
    side_x + 8.0,
    422.0,
    side_w - 16.0,
    26.0,
    if !enabled {
      "電動 (この品に必要)"
    } else if machine.electric {
      "電動をやめる +\{@sim.electric_cost} [E]"
    } else {
      "電動で2倍 -\{@sim.electric_cost} [E]"
    },
    enabled~,
    hotkey=Char('E'),
    color=0x62509a,
  )
}

///|
/// Turn and remove, for whatever is selected.
fn draw_edit(canvas : @kit.Canvas, refund : Int32, turns : Bool) -> Unit {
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
fn draw_belt_info(canvas : @kit.Canvas, belt : @sim.Belt) -> Unit {
  let x = side_x + 12.0
  let (title, body) = belt_help(belt)
  canvas.text(x, 292.0, title, color=@kit.gold)
  let most = @sim.belt_pace
  draw_pace(canvas, 314.0, belt.pace(), most, "最大 \{most}/分", @kit.sky)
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
  draw_edit(canvas, @sim.belt_cost, !belt.cross)
}
