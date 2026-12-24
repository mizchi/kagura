///|
/// The next income as it stands now, and what keeping more would change.
fn Autochess::draw_money(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  let (x, y, w, h) = (side_x, 240.0, side_w, 124.0)
  canvas.panel(x, y, w, h)
  // Point at something with a price and the panel answers for the gold left.
  let cost = self.pointed_cost()
  let gold = campaign.gold - cost
  let income = campaign.income(true, gold)
  let loss = campaign.income(false, gold)
  let interest = if campaign.open(Interest) {
    " +利子\{income.interest}"
  } else {
    ""
  }
  let repay = if income.repay > 0 { " -返済\{income.repay}" } else { "" }
  canvas.text(x + 10.0, y + 10.0, "次の収入", color=@kit.dim)
  canvas.text(
    x + 82.0,
    y + 10.0,
    "\{income.base}\{interest} +勝ち\{income.outcome}\{repay}",
  )
  canvas.text(x + 300.0, y + 10.0, "= \{income.total()}金", color=@kit.gold)
  canvas.text(
    x + w - 10.0,
    y + 10.0,
    "負け\{loss.total()}",
    align=Right,
    color=@kit.dim,
  )
  if !campaign.open(Interest) {
    canvas.text(
      x + 10.0,
      y + 40.0,
      "負けた時は、立て直しのために1金多くもらえます。",
      color=0xc5d0ea,
    )
    canvas.text(
      x + 10.0,
      y + 66.0,
      "利子は第\{@sim.Feature::Interest.opens_at()}戦から",
      color=@kit.dim,
    )
    return
  }
  draw_interest(canvas, x + 10.0, y + 34.0, gold, campaign.advanced)
  let (first, second) = self.money_advice(cost, gold)
  canvas.text(x + 10.0, y + 78.0, first, color=0xc5d0ea)
  canvas.text(x + 10.0, y + 98.0, second, color=@kit.dim)
}

///|
/// Gold kept, against the steps that pay interest. It pays nothing in a round
/// whose income was drawn on.
fn draw_interest(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  gold : Int32,
  advanced : Bool,
) -> Unit {
  let w = 240.0
  let top = @sim.interest_step * @sim.interest_cap
  let share = gold.to_double() / top.to_double()
  let color = if advanced { 0x5a6378 } else { @kit.gold }
  canvas.bar(x, y + 2.0, w, 14.0, share, color)
  for i in 1..<=@sim.interest_cap {
    let at = x + w * i.to_double() / @sim.interest_cap.to_double()
    canvas.rect(at - 2.0, y, 2.0, 18.0, @kit.ink)
    let need = i * @sim.interest_step
    canvas.text(
      at,
      y + 20.0,
      "\{need}金 +\{i}",
      align=Right,
      color=if gold >= need && !advanced { @kit.gold } else { @kit.dim },
    )
  }
}

///|
/// Price of whatever the pointer is over.
fn Autochess::pointed_cost(self : Autochess) -> Int32 {
  let campaign = self.campaign
  let cost = if @kit.spot_numbers(self.hover, "shop_") is [index] &&
    campaign.shop[index] is Some(kind) {
    kind.stats().cost
  } else {
    match self.hover {
      "reroll" if campaign.open(Reroll) => @sim.reroll_cost
      "slot" if campaign.open(Slots) => campaign.slot_cost().unwrap_or(0)
      _ => 0
    }
  }
  if cost <= campaign.gold {
    cost
  } else {
    0
  }
}

///|
fn Autochess::money_advice(
  self : Autochess,
  cost : Int32,
  gold : Int32,
) -> (String, String) {
  let campaign = self.campaign
  if campaign.round == @sim.last_round {
    return (
      "最後の戦いです。金を残す必要はありません。", "負けても耐久が残れば、収入を得てまた挑めます。",
    )
  }
  // Incomes still to come before the last battle.
  let left = @sim.last_round - campaign.round - campaign.advanced.to_int()
  let second = if left <= 2 {
    "収入はあと\{left}回。ためるより、使う方が有利です。"
  } else {
    "5金を最後まで残すと、あと\{left}回の収入で合計+\{left}金。"
  }
  let first = if campaign.advanced {
    "前借りした回は、利子がつきません。"
  } else if cost > 0 {
    let now = campaign.income(true, campaign.gold).interest
    let then = campaign.income(true, gold).interest
    if then < now {
      "使うと残り\{gold}金。利子が\{now}から\{then}に減ります。"
    } else {
      "使うと残り\{gold}金。利子は\{now}のままです。"
    }
  } else {
    match self.gold_to_interest() {
      Some(short) =>
        "あと\{short}金残すと、次の収入が1増えます。"
      None => "利子は上限です。15金を超えた分は使えます。"
    }
  }
  (first, second)
}
