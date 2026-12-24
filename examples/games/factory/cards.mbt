///|
fn draw_title(canvas : @kit.Canvas) -> Unit {
  @kit.title_card(
    canvas,
    title="歯車の谷",
    goal="谷の工場に、5つの注文が順番に届きます。期限までに納品所へ届けてください。全部納めると勝ち、期限を3回過ぎると負けです。",
    steps=[
      {
        icon: (24, 20),
        color: @kit.ink,
        text: "採掘機から納品所までなぞると、ベルトが引けて鉱石が流れます。",
      },
      {
        icon: kind_tile(Assembler),
        color: @kit.gold,
        text: "注文が進むと、炉、組立機、発電機が1つずつ増えます。使い方はその時に説明します。",
      },
      {
        icon: (39, 12),
        color: @kit.orange,
        text: "全体の速さは、いちばん遅い所で決まります。設備の印を見て、そこを直します。撤去すれば全額戻ります。",
      },
    ],
    controls="マウスかタッチ  /  1-5 設備  R 向き  X 撤去  F 早送り  M 消音",
  )
}

///|
fn Factory::draw_result(self : Factory, canvas : @kit.Canvas) -> Unit {
  if self.world.status == Won {
    @kit.result_card(
      canvas,
      won=true,
      title="全部の注文を納めた",
      lines=self.review(),
    )
  } else {
    @kit.result_card(
      canvas,
      won=false,
      title="信用がなくなった",
      lines=self.review(),
      retry="始めから",
      next="この注文から",
    )
  }
}

///|
/// Between orders: what was earned, what is wanted next, and the new thing.
fn Factory::draw_brief(self : Factory, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let next = world.order + 1
  let w = 660.0
  let texts = lesson(next).map(text => @kit.wrap(text, w - 130.0))
  let rows = texts.fold(init=0.0, (sum, lines) => sum + row_height(lines))
  let h = 268.0 + rows
  let (x, y) = @kit.window(
    canvas,
    w,
    h,
    "注文\{world.order + 1} 達成",
    head=18.0,
  )
  let time = @kit.clock(world.reports[world.order].time / 60)
  let extra = world.bonus()
  canvas.text(
    480.0,
    y + 58.0,
    "\{time} で納めました。報酬 \{world.current().reward}" +
    (if extra > 0 { "、早く納めた分 \{extra}" } else { "" }) +
    "。",
    align=Center,
  )
  canvas.rect(x + 30.0, y + 86.0, w - 60.0, 1.0, @kit.panel_border)
  draw_order_ahead(canvas, @sim.orders[next], x + 34.0, y + 100.0)
  draw_lesson(canvas, next, texts, x + 52.0, y + 196.0)
  canvas.button(
    "accept",
    370.0,
    y + h - 60.0,
    220.0,
    42.0,
    "注文を受ける  [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
}

///|
fn draw_order_ahead(
  canvas : @kit.Canvas,
  order : @sim.Order,
  x : Double,
  y : Double,
) -> Unit {
  canvas.text(x, y, "次の注文", color=@kit.dim)
  canvas.text(x, y + 26.0, "\{order.item.name()} \{order.count}個", size=2.0)
  canvas.text(
    x,
    y + 66.0,
    "期限 \{@kit.clock(order.seconds)}   報酬 \{order.reward}",
    color=@kit.dim,
  )
  draw_recipe(canvas, order.item, x + 336.0, y + 36.0)
}

///|
/// What an order teaches, the machine it brings beside the first text.
fn draw_lesson(
  canvas : @kit.Canvas,
  order : Int32,
  texts : Array[Array[String]],
  x : Double,
  y : Double,
) -> Unit {
  let mut top = y
  for i, lines in texts {
    let icon = if i == 0 { lesson_kind(order) } else { None }
    match icon {
      Some(kind) => {
        let product = @sim.orders[order].item
        draw_face(canvas, kind, product, x, top + 17.0, 0.3, true)
      }
      None => canvas.circle(x, top + 17.0, 4.0, @kit.gold)
    }
    let tall = lines.length().to_double() * 18.0
    canvas.text(
      x + 32.0,
      top + ((34.0 - tall) / 2.0).max(0.0) + 1.0,
      lines.join("\n"),
    )
    top += row_height(lines)
  }
}

///|
/// Room for one text of a lesson, or for the icon beside it.
fn row_height(lines : Array[String]) -> Double {
  (lines.length().to_double() * 18.0).max(34.0) + 12.0
}

///|
/// The machine an order brings, if any.
fn lesson_kind(order : Int32) -> @sim.Kind? {
  @sim.kinds
  .iter()
  .find_first(kind => kind != Miner && kind.unlocked_at() == order)
}

///|
/// Materials, machine and product in a row.
fn draw_recipe(
  canvas : @kit.Canvas,
  item : @sim.Item,
  x : Double,
  y : Double,
) -> Unit {
  let recipe = item.recipe()
  let mut left = x
  for i, input in recipe.inputs {
    if i > 0 {
      canvas.text(left - 6.0, y - 8.0, "+", color=@kit.dim)
      left += 28.0
    }
    draw_item(canvas, input, left, y, size=14.0)
    canvas.text(left, y + 24.0, input.name(), align=Center, color=@kit.dim)
    left += 40.0
  }
  canvas.text(left - 10.0, y - 8.0, "→", color=@kit.dim)
  left += 36.0
  draw_face(canvas, recipe.kind, item, left, y, 0.3, true)
  left += 34.0
  canvas.text(left - 10.0, y - 8.0, "→", color=@kit.dim)
  left += 32.0
  draw_item(canvas, item, left, y, size=14.0)
  canvas.text(left, y + 24.0, item.name(), align=Center)
}
