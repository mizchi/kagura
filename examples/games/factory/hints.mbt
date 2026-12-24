///|
/// Seconds late beyond which a number no longer helps.
let hopeless : Int32 = 600

///|
/// The one thing worth telling the player now, and how urgent it is.
fn Factory::hint(self : Factory) -> (String, Int32) {
  let world = self.world
  match (self.screen.current(), world.status) {
    (Play, Playing) => ()
    (Play, Lost) => return ("信用がなくなりました。", @kit.bad)
    (Play, _) => return ("注文の数がそろいました。", @kit.good)
    _ => return ("", @kit.dim)
  }
  if self.tool == Take {
    return (
      "撤去する物をクリックするか、なぞります。払った額が全部戻ります。もう一度 X でやめます。",
      @kit.sky,
    )
  }
  if self.path.length() > 1 {
    return self.stroke_hint()
  }
  if self.mixed_hint() is Some(text) {
    return (text, @kit.orange)
  }
  if world.order == 0 {
    return self.first_hint()
  }
  if self.loose_hint() is Some(text) {
    return (text, @kit.sky)
  }
  let cause = world.diagnose(world.current().item)
  if self.power_hint(cause) is Some(text) {
    return (text, @kit.orange)
  }
  if self.late_hint(cause) is Some(text) {
    return (text, @kit.orange)
  }
  (self.build_hint(cause), @kit.sky)
}

///|
/// What letting go of the button would do.
fn Factory::stroke_hint(self : Factory) -> (String, Int32) {
  let plan = self.world.plan(self.path)
  if plan.problem != "" {
    (plan.problem, @kit.bad)
  } else {
    ("離すとベルトを引きます。資金 -\{plan.cost}。", @kit.good)
  }
}

///|
/// Items on the wrong belt: one that plugs a machine, or passes through it.
fn Factory::mixed_hint(self : Factory) -> String? {
  let world = self.world
  if world.clog is Some(clog) {
    return Some(
      "\{clog.machine.product.name()}の組立機は\{clog.full.name()}でいっぱいで、同じベルトの後ろにいる\{clog.missing.name()}が入れません。材料ごとにベルトを分けましょう。",
    )
  }
  guard world.stray is Some(stray) && world.clock - stray.clock < 400 else {
    return None
  }
  if stray.machine.kind == Generator {
    Some(
      "\{stray.item.name()}は発電機では使えません。発電機へは石炭だけを流しましょう。",
    )
  } else if stray.machine.kind == Furnace && !stray.machine.used {
    Some(
      "この炉は、もう板になった物が通り抜けるだけです。先にある炉の手前から枝を引いて、鉱石を分けましょう。",
    )
  } else {
    None
  }
}

///|
/// A machine whose finished items have nowhere to go.
fn Factory::loose_machine(self : Factory) -> @sim.Machine? {
  self.world.machines
  .iter()
  .find_first(machine => {
    machine.kind != Generator &&
    !self.world.links(machine.x, machine.y, machine.direction)
  })
}

///|
/// Something that sends its items nowhere.
fn Factory::loose_hint(self : Factory) -> String? {
  if self.loose_machine() is Some(machine) {
    let name = machine.kind.name()
    Some(
      "白い枠の\{name}は、出口の先に何もありません。\{name}からなぞって、次の設備か納品所へつなぎましょう。",
    )
  } else if self.world.is_unfinished() {
    Some(
      "引いたベルトの赤い端が、どこにもつながっていません。端からなぞって、続きを引きましょう。",
    )
  } else {
    None
  }
}

///|
/// A shortage of power. While something is still to be built, only a dead grid
/// comes first.
fn Factory::power_hint(self : Factory, cause : @sim.Cause) -> String? {
  let power = self.world.power()
  if power >= @sim.enough_power {
    None
  } else if self.world.supply() == 0 {
    Some(
      "電力がありません。石炭を掘り、発電機へつなぎましょう。",
    )
  } else if cause is (Missing(_) | Unlinked(_)) {
    None
  } else {
    let share = (power * 100.0).to_int()
    Some(
      "電力が足りず、電動の設備が \{share}% の力で動いています。" +
      self.advice(Power),
    )
  }
}

///|
/// How late the order will be, and what slows it down.
fn Factory::late_hint(self : Factory, cause : @sim.Cause) -> String? {
  let forecast = self.world.forecast()
  if !forecast.known || forecast.late <= 0 {
    return None
  }
  let late = if forecast.late > hopeless {
    "このままでは間に合いません。"
  } else {
    "このままだと \{forecast.late}秒 遅れます。"
  }
  Some(
    late +
    "いちばん遅いのは\{cause_place(cause)}。" +
    self.advice(cause),
  )
}

///|
/// The first order: one line from the miner to the depot.
fn Factory::first_hint(self : Factory) -> (String, Int32) {
  let world = self.world
  if world.delivered > 0 {
    (self.second_miner_hint(), @kit.sky)
  } else if world.belts.length() == 0 {
    (
      "ボタンを押したまま、採掘機から納品所までなぞって離します。なぞった所にベルトが引けます。",
      @kit.sky,
    )
  } else if !world.is_connected(IronOre) {
    (
      "まだ納品所につながっていません。赤い端からなぞって、続きを引きましょう。",
      @kit.sky,
    )
  } else {
    (
      "つながりました。鉄鉱石が納品所へ流れています。最初の1個が届くのを待ちましょう。",
      @kit.good,
    )
  }
}

///|
/// The rest of the first order: a second miner makes it faster.
fn Factory::second_miner_hint(self : Factory) -> String {
  let world = self.world
  if self.tool is Build(Miner) {
    "鉄鉱石の上をクリックして置きます。置いたら、採掘機からベルトまでなぞってつなぎます。"
  } else if self.loose_machine() is Some(_) {
    "白い枠の採掘機からなぞって、今あるベルトの途中へつなぎましょう。"
  } else if world.is_unfinished() {
    "赤い端からなぞって、今あるベルトか納品所まで続きを引きましょう。"
  } else if world.machines.length() == 1 {
    "あと \{world.current().count - world.delivered}個。待つだけでも届きます。右の「採掘機」を鉄鉱石の上に増やすと、もっと速くなります。"
  } else {
    "1分に \{world.forecast().pace.round().to_int()}個 届いています。「早送り」[F] で先へ進めます。"
  }
}

///|
/// What to build next, or how to read the factory once it runs.
fn Factory::build_hint(self : Factory, cause : @sim.Cause) -> String {
  let world = self.world
  let goal = world.current().item
  match cause {
    Missing(item) => {
      let recipe = item.recipe()
      // Without the ore there is no belt to put the furnace on.
      if recipe.kind == Furnace &&
        !world.machines
        .iter()
        .any(machine => {
          machine.kind == Miner && machine.product == recipe.inputs[0]
        }) {
        return "\{item.name()}がありません。" +
          missing_advice(recipe.inputs[0])
      }
      "\{item.name()}がありません。" + missing_advice(item)
    }
    Unlinked(item) if world.is_connected(item) =>
      "\{item.name()}の道はつながっています。使う設備に届くまで、少し待ちましょう。"
    Unlinked(item) if item == goal =>
      "できた\{item.name()}が納品所に届いていません。納品所までなぞってつなぎましょう。"
    Unlinked(item) =>
      "\{item.name()}が次の設備に届いていません。使う設備までなぞってつなぎましょう。"
    Fuel => self.advice(Fuel)
    _ =>
      if !world.forecast().known {
        "動き始めました。流れが落ち着くまで見てみましょう。一時停止 [Space] の間も建てられます。"
      } else if world.order == 1 {
        "間に合う見込みです。採掘機が詰まり、炉が動き続けているなら、遅いのは炉です。ベルトの途中から枝を引き、炉を増やせます。"
      } else {
        "間に合う見込みです。早く納めると報酬が増えます。待っている設備から材料をさかのぼると、休みなく動く遅い所が見つかります。"
      }
  }
}

///|
/// The orders one by one, each with the place that held it back; or what the
/// lost order lacked.
fn Factory::review(self : Factory) -> Array[String] {
  if self.world.status == Won {
    self.won_review()
  } else {
    self.lost_review()
  }
}

///|
fn Factory::won_review(self : Factory) -> Array[String] {
  let world = self.world
  let lines = world.reports.mapi((i, report) => {
    let time = @kit.clock(report.time / 60)
    let place = report.worst().map_or("なし", cause_place)
    "\{@sim.orders[i].item.name()} \{time}  遅かった所: \{place}"
  })
  let total = world.reports.fold(init=0, (sum, report) => sum + report.time / 60)
  let retries = if world.retries > 0 {
    "、やり直し \{world.retries}回"
  } else {
    ""
  }
  let slowest = world.reports.mapi((i, report) => (report.time, i))
  slowest.sort_by((a, b) => b.0 - a.0)
  [
    "合計 \{@kit.clock(total)}、残った信用 \{world.trust}\{retries}。",
    ..lines,
    "次は\{@sim.orders[slowest[0].1].item.name()}の注文を縮めてみましょう。そこがいちばん長くかかりました。",
  ]
}

///|
fn Factory::lost_review(self : Factory) -> Array[String] {
  let world = self.world
  let order = world.current()
  let cause = match world.reports[world.order].worst() {
    Some(cause) => cause
    None => world.diagnose(order.item)
  }
  [
    "注文\{world.order + 1}の\{order.item.name()}が、あと \{order.count - world.delivered}個 足りませんでした。",
    "いちばん長く遅れの元になったのは\{cause_place(cause)}です。",
    self.advice(cause),
    "工場を残したまま、この注文を始めからやり直せます。",
  ]
}
