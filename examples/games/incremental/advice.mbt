///|
/// The good with the lowest score, the first of equals. None is out of the
/// question.
fn lowest(score : (@sim.Good) -> Double?) -> (@sim.Good, Double)? {
  let mut best : (@sim.Good, Double)? = None
  for good in @sim.goods {
    if score(good) is Some(value) &&
      !(best is Some((_, other)) && other <= value) {
      best = Some((good, value))
    }
  }
  best
}

///|
/// Among what can be bought now, the one that pays itself back first, and the
/// seconds until it does.
fn Workshop::best_buy(self : Workshop) -> (@sim.Good, Double)? {
  let world = self.world
  lowest(good => {
    let gain = world.gain(good)
    if world.buy_problem(good) == "" && gain > 0.0 {
      Some(world.cost(good) / gain)
    } else {
      None
    }
  })
}

///|
/// The thing that will be affordable soonest, and the seconds until it is.
fn Workshop::next_buy(self : Workshop) -> (@sim.Good, Double)? {
  let world = self.world
  lowest(good => {
    if world.unlocked(good) && world.count(good) < good.limit() {
      world.wait_for(world.cost(good))
    } else {
      None
    }
  })
}

///|
/// The one thing worth telling the player now.
fn Workshop::hint(self : Workshop) -> String {
  let world = self.world
  if world.throws == 0 {
    return "空をクリックして網を投げます。白い円に入った星くずを、全部まとめて取れます。"
  }
  if world.count(Helper) == 0 && world.floor == 0 {
    return if world.dust >= world.cost(Helper) {
      "右の「見習い」をクリックして雇いましょう。手を止めていても星くずを運んでくれます。"
    } else {
      "星くずがあと\{amount((world.cost(Helper) - world.dust).ceil())}個で見習いを雇えます。かたまっている所に投げると、1個の値打ちも上がります。"
    }
  }
  if !self.met_meteor && world.stars.iter().any(star => star.kind == Meteor) {
    return "金の流れ星が来ています。少し先の通り道に網を投げて、待ち受けて取ります。"
  }
  if world.floor_problem() == "" {
    let name = floor_name(world.floor + 1)
    return "灯台の「\{name}」を建てられます。右上のボタンか [T] です。\{floor_promise(world.floor + 1)}。"
  }
  if world.needs_dawn() {
    return "次のレンズは、夜明けの光で磨きます。右下の「夜明け」[R] を開いて、残る物と増える稼ぎを確かめましょう。"
  }
  if world.has_ship() && world.voyage is None {
    return "船が空いています。「遠征」[E] で行き先を選びます。失敗しても海図が残り、次から成功しやすくなります。"
  }
  if world.style == Some(Gears) && world.rush == 0 {
    return "仕組みの2倍速が切れています。\{@sim.chain_catch}個以上まとめて取ると、\{@sim.rush_ticks / 60}秒間また速くなります。"
  }
  let last = world.floor == @sim.floors.length() - 1
  let left = world.wait_for(@sim.floors[world.floor])
  if left is Some(left) && left < 45.0 {
    let name = floor_name(world.floor + 1)
    return if last {
      "灯火まであと\{seconds(left)}。それまでに元が取れない買い物は、しないほうが早く終わります。"
    } else {
      "「\{name}」まであと\{seconds(left)}。ためて建てるか、先に仕組みを増やすかを選びます。"
    }
  }
  if self.best_buy() is Some((good, back)) {
    if good.is_machine() &&
      world.count(good) % @sim.milestone == @sim.milestone - 1 {
      return "「\{good_name(good)}」をあと1\{counter(good)}増やすと、働きが2倍になります。"
    }
    return "「\{good_name(good)}」を買えます。いまの稼ぎなら、\{seconds(back)}で元が取れます。"
  }
  let more = if world.chain < @sim.chain_limit {
    "\{@sim.chain_catch}個以上まとめて取り続けると、連続で値打ちが上がります。"
  } else {
    "連続は最大です。空振りすると切れるので、よく狙いましょう。"
  }
  match self.next_buy() {
    Some((good, wait)) =>
      "次は「\{good_name(good)}」まであと\{seconds(wait)}。" + more
    None => "空の星くずを網で取りましょう。" + more
  }
}

///|
/// The result, and what would have saved the most time.
fn Workshop::review(self : Workshop) -> Array[String] {
  let world = self.world
  let lines = [
    "\{ticks_text(world.ticks)}で、7段の灯台に火がともりました。",
    if self.last_record == 0 {
      "はじめての完成です。この時間を記録に残しました。"
    } else if world.ticks < self.last_record {
      "前の記録より \{ticks_text(self.last_record - world.ticks)} 早い、最短の記録です。"
    } else {
      "最短の記録は \{ticks_text(self.record)} です。"
    },
  ]
  let thrown = world.throws.max(1).to_double()
  let average = world.caught.to_double() / thrown
  // Rough seconds each habit cost, so the largest comes first.
  let tips = [
    (
      world.ship_idle.to_double() / 60.0,
      "船が港で休んでいた時間は、合わせて\{seconds(world.ship_idle.to_double() / 60.0)}でした。戻ったらすぐ次の遠征に出すと縮まります。",
    ),
    (
      world.unspent.to_double() / 60.0,
      "仕組みを2台買えるのに買わずにいた時間が、合わせて\{seconds(world.unspent.to_double() / 60.0)}ありました。押したままにすると続けて買えます。",
    ),
    (
      (3.5 - average) * 60.0,
      "1回に取れた星は平均\{tenths(average)}個でした。3個以上かたまる所を待って投げると、連続も伸びます。",
    ),
    (
      world.misses.to_double() / thrown * 300.0,
      "\{world.throws}回のうち\{world.misses}回が空振りでした。空振りすると連続が切れます。",
    ),
  ]
  tips.sort_by((a, b) => b.0.compare(a.0))
  let told = tips.iter().filter(tip => tip.0 >= 30.0).take(2).to_array()
  if told.length() == 0 {
    lines.push(
      match world.style {
        Some(Hands) =>
          "むだの少ない夜でした。次は「歯車の流儀」で、仕組みを2倍速にし続ける進め方を試せます。"
        _ =>
          "むだの少ない夜でした。次は「投網の流儀」で、自分の網を主役にする進め方を試せます。"
      },
    )
  }
  for tip in told {
    lines.push(tip.1)
  }
  lines
}
