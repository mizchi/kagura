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
/// Between orders: what was earned, what is wanted next, and the new thing.
fn Factory::draw_brief(self : Factory, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let next = world.order + 1
  let order = @sim.orders[next]
  let report = world.reports[world.order]
  canvas.modal()
  let (x, w) = (150.0, 660.0)
  let texts = lesson(next).map(text => @kit.wrap(text, w - 130.0))
  let rows = texts.fold(init=0.0, (sum, lines) => {
    sum + (lines.length().to_double() * 18.0).max(34.0) + 12.0
  })
  let h = 268.0 + rows
  let y = ((540.0 - h) / 2.0).round()
  canvas.panel(x, y, w, h, border=@kit.gold)
  canvas.text(
    480.0,
    y + 18.0,
    "注文\{world.order + 1} 達成",
    size=2.0,
    align=Center,
    color=@kit.gold,
  )
  let extra = world.bonus()
  canvas.text(
    480.0,
    y + 58.0,
    "\{duration(report.time / 60)} で納めました。報酬 \{world.current().reward}" +
    (if extra > 0 { "、早く納めた分 \{extra}" } else { "" }) +
    "。",
    align=Center,
  )
  canvas.rect(x + 30.0, y + 86.0, w - 60.0, 1.0, @kit.panel_border)
  canvas.text(x + 34.0, y + 100.0, "次の注文", color=@kit.dim)
  canvas.text(
    x + 34.0,
    y + 126.0,
    "\{order.item.name()} \{order.count}個",
    size=2.0,
  )
  canvas.text(
    x + 34.0,
    y + 166.0,
    "期限 \{duration(order.seconds)}   報酬 \{order.reward}",
    color=@kit.dim,
  )
  draw_recipe(canvas, order.item, x + 370.0, y + 136.0)
  let mut top = y + 196.0
  for i, lines in texts {
    let icon = if i == 0 { lesson_kind(next) } else { None }
    match icon {
      Some(kind) =>
        draw_face(canvas, kind, order.item, x + 52.0, top + 17.0, 0.3, true)
      None => canvas.circle(x + 52.0, top + 17.0, 4.0, @kit.gold)
    }
    let tall = lines.length().to_double() * 18.0
    canvas.text(
      x + 84.0,
      top + ((34.0 - tall) / 2.0).max(0.0) + 1.0,
      lines.join("\n"),
    )
    top += tall.max(34.0) + 12.0
  }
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
  |> ignore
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
