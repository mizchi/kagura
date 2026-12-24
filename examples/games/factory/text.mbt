///|
fn build_id(kind : @sim.Kind) -> String {
  match kind {
    Miner => "build_miner"
    Furnace => "build_furnace"
    Assembler => "build_assembler"
    Generator => "build_generator"
  }
}

///|
fn make_id(item : @sim.Item) -> String {
  "make_\{item.index()}"
}

///|
fn kind_color(kind : @sim.Kind) -> Int32 {
  match kind {
    Miner => 0x8a6a3c
    Furnace => 0x94473a
    Assembler => 0x41658f
    Generator => 0x62509a
  }
}

///|
fn mark_color(mark : @sim.Mark) -> Int32 {
  match mark {
    Working => @kit.good
    Hungry => @kit.gold
    Stuck => @kit.bad
    Dim => @kit.violet
  }
}

///|
fn mark_name(mark : @sim.Mark) -> String {
  match mark {
    Working => "動いている"
    Hungry => "材料を待っている"
    Stuck => "出口が詰まっている"
    Dim => "電力が足りない"
  }
}

///|
/// What a machine is, before it is placed.
fn kind_text(kind : @sim.Kind) -> String {
  match kind {
    Miner =>
      "鉱石や石炭の上に\n置きます。1分に30個\n掘り、なくなりません。"
    Furnace =>
      "鉱石を板に変えます。\n1分に20枚。\nベルトの上に置けます。"
    Assembler =>
      "2種類の材料を1つずつ\n合わせます。作る品は\n置いたあとに選べます。"
    Generator =>
      "石炭を燃やして、\n電力 \{@sim.generator_output} を出します。\nベルトの先に置きます。"
  }
}

///|
/// The lesson that comes with an order.
fn lesson(order : Int32) -> Array[String] {
  match order {
    1 =>
      [
        "新しい設備「炉」。鉄鉱石を鉄板に変えます。今あるベルトの上に置くだけで、間に入ります。",
        "設備の右上の印で、動いているか、待っているか、詰まっているかが分かります。",
      ]
    2 =>
      [
        "新しい設備「組立機」。鉄板と銅板を1つずつ合わせて、歯車を作ります。銅鉱石も掘り、炉で銅板にして届けましょう。",
        "ベルトの途中からなぞると枝分かれし、まっすぐ横切ると立体交差になります。",
      ]
    3 =>
      [
        "新しい設備「発電機」。石炭を運ぶと電力が出ます。モーターは、電動の組立機で歯車と銅板から作ります。",
        "ほかの設備も電動にすると2倍の速さになります。電力が足りないと、電動の設備が全部遅くなります。",
      ]
    _ =>
      [
        "最後の注文です。時計は、モーターと歯車から作ります。歯車はモーターにも使うので、2つに分けましょう。",
        "作る量が増えます。どこがいちばん遅いか、始めから見直してみましょう。",
      ]
  }
}

///|
/// The place a cause points at, for sentences and for the results.
fn cause_place(cause : @sim.Cause) -> String {
  match cause {
    Missing(item) => "\{item.name()}を作る設備"
    Slow(item) => "\{item.name()}の\{item.recipe().kind.name()}"
    Unlinked(item) => "\{item.name()}の通り道"
    Power => "電力"
    Fuel => "発電機の石炭"
  }
}

///|
/// What helps against it.
fn cause_advice(cause : @sim.Cause, electric : Bool) -> String {
  match cause {
    Missing(item) => missing_advice(item)
    Slow(item) => {
      let kind = item.recipe().kind.name()
      if electric && !item.recipe().electric {
        "\{kind}を増やすか、電動にしましょう。"
      } else {
        "\{kind}を増やしましょう。"
      }
    }
    Unlinked(item) =>
      "\{item.name()}の行き先と、ベルトに混ざった品物を見直しましょう。"
    Power =>
      "発電機を増やすか、電動の設備を減らしましょう。"
    Fuel => "石炭を発電機へもっと運びましょう。"
  }
}

///|
fn missing_advice(item : @sim.Item) -> String {
  let recipe = item.recipe()
  match recipe.kind {
    Furnace =>
      "\{recipe.inputs[0].name()}が流れるベルトの上に「炉」を置きましょう。"
    Assembler =>
      "「組立機」を置き、\{recipe.inputs[0].name()}と\{recipe.inputs[1].name()}を別々のベルトで届けましょう。"
    _ => "\{item.name()}の上に「採掘機」を置きましょう。"
  }
}

///|
fn duration(seconds : Int32) -> String {
  let rest = seconds % 60
  "\{seconds / 60}:\{if rest < 10 { "0" } else { "" }}\{rest}"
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
/// The one thing worth telling the player now, and how urgent it is.
fn Factory::hint(self : Factory) -> (String, Int32) {
  let world = self.world
  if self.screen.current() != Play {
    return ("", @kit.dim)
  }
  match world.status {
    Playing => ()
    Lost => return ("信用がなくなりました。", @kit.bad)
    _ => return ("注文の数がそろいました。", @kit.good)
  }
  if self.path.length() > 1 && self.tool != Take {
    let plan = world.plan(self.path)
    return if plan.problem != "" {
      (plan.problem, @kit.bad)
    } else {
      ("離すとベルトを引きます。資金 -\{plan.cost}。", @kit.good)
    }
  }
  if self.tool == Take {
    return (
      "撤去する物をクリックするか、なぞります。払った額が全部戻ります。もう一度 X でやめます。",
      @kit.sky,
    )
  }
  if world.clog is Some(clog) {
    return (
      "\{clog.machine.product.name()}の組立機は\{clog.full.name()}でいっぱいで、同じベルトの後ろにいる\{clog.missing.name()}が入れません。材料ごとにベルトを分けましょう。",
      @kit.orange,
    )
  }
  if world.stray is Some(stray) && world.clock - stray.clock < 400 {
    if stray.machine.kind == Generator {
      return (
        "\{stray.item.name()}は発電機では使えません。発電機へは石炭だけを流しましょう。",
        @kit.orange,
      )
    }
    if stray.machine.kind == Furnace && !stray.machine.used {
      return (
        "この炉は、もう板になった物が通り抜けるだけです。先にある炉の手前から枝を引いて、鉱石を分けましょう。",
        @kit.orange,
      )
    }
  }
  if world.order == 0 {
    return self.first_hint()
  }
  if self.loose_machine() is Some(machine) {
    let name = machine.kind.name()
    return (
      "白い枠の\{name}は、出口の先に何もありません。\{name}からなぞって、次の設備か納品所へつなぎましょう。",
      @kit.sky,
    )
  }
  if world.is_unfinished() {
    return (
      "引いたベルトの赤い端が、どこにもつながっていません。端からなぞって、続きを引きましょう。",
      @kit.sky,
    )
  }
  let cause = world.diagnose(world.current().item)
  let electric = world.order >= 3
  let building = cause is (Missing(_) | Unlinked(_))
  if world.power() < 0.98 && (!building || world.supply() == 0) {
    let share = (world.power() * 100.0).to_int()
    return if world.supply() == 0 {
      (
        "電力がありません。石炭を掘り、発電機へつなぎましょう。",
        @kit.orange,
      )
    } else {
      (
        "電力が足りず、電動の設備が \{share}% の力で動いています。\{cause_advice(Power, electric)}",
        @kit.orange,
      )
    }
  }
  let forecast = world.forecast()
  if forecast.known && forecast.late > 0 {
    let late = if forecast.late > 600 {
      "このままでは間に合いません。"
    } else {
      "このままだと \{forecast.late}秒 遅れます。"
    }
    return (
      late +
      "いちばん遅いのは\{cause_place(cause)}。" +
      cause_advice(cause, electric),
      @kit.orange,
    )
  }
  (self.build_hint(cause), @kit.sky)
}

///|
/// The first order: one line from the miner to the depot.
fn Factory::first_hint(self : Factory) -> (String, Int32) {
  let world = self.world
  let forecast = world.forecast()
  if world.delivered > 0 {
    if self.tool is Build(Miner) {
      return (
        "鉄鉱石の上をクリックして置きます。置いたら、採掘機からベルトまでなぞってつなぎます。",
        @kit.sky,
      )
    }
    if self.loose_machine() is Some(_) {
      return (
        "白い枠の採掘機からなぞって、今あるベルトの途中へつなぎましょう。",
        @kit.sky,
      )
    }
    if world.is_unfinished() {
      return (
        "赤い端からなぞって、今あるベルトか納品所まで続きを引きましょう。",
        @kit.sky,
      )
    }
    if world.machines.length() == 1 {
      return (
        "あと \{world.current().count - world.delivered}個。待つだけでも届きます。右の「採掘機」を鉄鉱石の上に増やすと、もっと速くなります。",
        @kit.sky,
      )
    }
    return (
      "1分に \{forecast.pace.round().to_int()}個 届いています。「早送り」[F] で先へ進めます。",
      @kit.sky,
    )
  }
  if world.belts.length() == 0 {
    return (
      "ボタンを押したまま、採掘機から納品所までなぞって離します。なぞった所にベルトが引けます。",
      @kit.sky,
    )
  }
  if !world.is_connected(IronOre) {
    return (
      "まだ納品所につながっていません。赤い端からなぞって、続きを引きましょう。",
      @kit.sky,
    )
  }
  (
    "つながりました。鉄鉱石が納品所へ流れています。最初の1個が届くのを待ちましょう。",
    @kit.good,
  )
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
    Fuel => cause_advice(Fuel, true)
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
/// The orders one by one, each with the place that held it back.
fn Factory::review(self : Factory) -> Array[String] {
  let world = self.world
  if world.status == Won {
    let mut total = 0
    let lines : Array[String] = []
    for i, report in world.reports {
      total += report.time / 60
      let place = match report.worst() {
        Some(cause) => cause_place(cause)
        None => "なし"
      }
      lines.push(
        "\{@sim.orders[i].item.name()} \{duration(report.time / 60)}  遅かった所: \{place}",
      )
    }
    let slowest = world.reports.mapi((i, report) => (report.time, i))
    slowest.sort_by((a, b) => b.0 - a.0)
    [
      "合計 \{duration(total)}、残った信用 \{world.trust}" +
      (if world.retries > 0 {
        "、やり直し \{world.retries}回"
      } else {
        ""
      }) +
      "。",
      ..lines,
      "次は\{@sim.orders[slowest[0].1].item.name()}の注文を縮めてみましょう。そこがいちばん長くかかりました。",
    ]
  } else {
    let order = world.current()
    let report = world.reports[world.order]
    let cause = match report.worst() {
      Some(cause) => cause
      None => world.diagnose(order.item)
    }
    [
      "注文\{world.order + 1}の\{order.item.name()}が、あと \{order.count - world.delivered}個 足りませんでした。",
      "いちばん長く遅れの元になったのは\{cause_place(cause)}です。",
      cause_advice(cause, world.order >= 3),
      "工場を残したまま、この注文を始めからやり直せます。",
    ]
  }
}
