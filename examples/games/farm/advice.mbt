///|
/// The one thing worth telling the player now.
fn Farm::hint(self : Farm) -> String {
  let world = self.world
  if world.floor > 0 {
    return self.mine_hint()
  }
  let away = @sim.day_end - world.minute - world.minutes_home()
  if away < 40 {
    return "もうすぐ夜8時です。外で夜になると、明日の体力が\{@sim.tired_stamina}に減ります。右下のボタン [Z] で帰りましょう。"
  }
  if self.hand == SprinklerInHand && world.sprinklers > 0 {
    return "散水機を置くマスをクリック。数字は、新しく水が届く耕したマスの数です。まわり8マスが空かないように置くと無駄がありません。"
  }
  let ripe = world.count_plots(plot => plot.ripe())
  if ripe > 0 && world.stamina > 0 {
    return "実った作物が\{ripe}株あります。クリックして採りましょう。押したままなぞると、続けて選べます。"
  }
  let thirsty = world.count_plots(plot => plot.thirsty())
  let water = world.water_cost()
  // Sow first while there is strength to water it all.
  if world.stamina > (thirsty + 1) * water &&
    self.open_plots() > 0 &&
    self.seed_hint() is Some(text) {
    return text
  }
  if thirsty > 0 && world.stamina >= water {
    return if world.stamina < thirsty * water {
      "水がまだの株が\{thirsty}株ありますが、体力は\{world.stamina / water}株分です。先に採れる株から水をやりましょう。"
    } else {
      "しずくの印は、水がまだの株です。クリックして水をやりましょう。水がないと今夜は育ちません。全部で体力\{thirsty * water}です。"
    }
  }
  if world.stamina < 3 {
    return "体力を使い切りました。家で寝ると、明日の朝に\{@sim.max_stamina}まで戻ります。右下のボタン [Z] で帰れます。"
  }
  if self.seed_hint() is Some(text) {
    return text
  }
  self.spare_hint()
}

///|
/// Tilled cells with nothing in them.
fn Farm::open_plots(self : Farm) -> Int32 {
  self.world.count_plots(plot => {
    plot.tilled && plot.crop is None && !plot.sprinkler
  })
}

///|
/// Advice about seeds in the bag, or None when there are none to sow.
fn Farm::seed_hint(self : Farm) -> String? {
  let world = self.world
  let mut held : @sim.Crop? = None
  for crop in @sim.crops {
    if world.seed_count(crop) > 0 &&
      crop.finishes(world.day) &&
      (held is None || self.hand == Seed(crop)) {
      held = Some(crop)
    }
  }
  guard held is Some(crop) && world.stamina >= 1 + world.water_cost() else {
    return None
  }
  let count = world.seed_count(crop)
  Some(
    if self.hand != Seed(crop) {
      "\{crop_name(crop)}の種が\{count}粒残っています。右の表で選んでから、畑をクリックしましょう。"
    } else if self.open_plots() > 0 {
      "\{crop_name(crop)}の種が\{count}粒あります。しま模様の耕した土をクリックしてまきましょう。\{crop.info().nights}回寝ると採れます。"
    } else {
      "種をまく場所がありません。畑の茶色い地面をクリックすると、体力3で耕せます。"
    },
  )
}

///|
/// The field is looked after: what to do with what is left of the day.
fn Farm::spare_hint(self : Farm) -> String {
  let world = self.world
  let stamina = world.stamina
  if world.day == 1 {
    return "今日の世話は終わりです。余った体力で野草を刈って売るか、明日の分の畑を耕せます。終わったら家で寝ましょう [Z]。"
  }
  if world.eggs > 0 {
    return "卵が\{world.eggs}個あります。鶏小屋をクリックして集めましょう。野草があれば、餌も一緒にやります。"
  }
  if world.coop && world.hens > world.fed {
    return if world.good_count(Grass) > 0 {
      "鶏に餌をやっていません。小屋をクリックすると、野草を1羽に1つずつ食べさせます。"
    } else {
      "鶏の餌がありません。草地に生えている野草を刈りましょう。"
    }
  }
  let copper = world.good_count(Copper)
  let sprinkler = @sim.Ware::Sprinkler.info()
  if world.day >= sprinkler.opens &&
    world.day < @sim.last_day - 1 &&
    world.hand_watered() >= 4 &&
    world.ware_problem(Sprinkler) == "" {
    return "銅が\{copper}個あります。店の「道具と家畜」で、銅\{sprinkler.copper}個と\{sprinkler.cost}コインの散水機を買えます。"
  }
  let basket = world.basket_value()
  if basket > 0 &&
    @sim.Crop::Radish.finishes(world.day) &&
    world.plantable() > 0 {
    return "かごに\{basket}コイン分あります。店で売って、種を買いましょう。残りの体力で、あと\{world.plantable()}株の世話ができます。"
  }
  if world.day >= @sim.mine_opens && stamina >= 15 {
    if !@sim.Crop::Radish.finishes(world.day) {
      return "新しくまく種はもう実りません。体力が\{stamina}残っているので、鉱山の鉱石か野草で売上を足しましょう。"
    }
    if !@sim.Crop::Radish.finishes(world.day + 1) {
      return "体力が\{stamina}残っています。ラディッシュなら、今日まいても明日採れます。種を買うか、鉱山で鉱石を採りましょう。"
    }
    return "体力が\{stamina}残っています。鉱山で鉱石を採るか、明日まく分の畑を耕しておけます。"
  }
  if world.money >= 6 && world.plantable() > 0 && world.day < @sim.last_day {
    return "体力が\{stamina}残っています。店で種を買うと、あと\{world.plantable()}株の世話ができます。"
  }
  "今日の仕事は終わりです。家に帰って寝ましょう [Z]。かごの中身は、寝ている間に売れます。"
}

///|
fn Farm::mine_hint(self : Farm) -> String {
  let world = self.world
  let cost = world.break_cost(world.floor)
  let away = @sim.day_end - world.minute - world.minutes_home()
  if away < 60 {
    return "もうすぐ夜8時です。家まで\{world.minutes_home()}分かかります。右下のボタン [Z] で帰りましょう。"
  }
  if world.stamina < cost {
    return "岩を砕く体力がもうありません。右下のボタン [Z] で家に帰りましょう。"
  }
  if world.floor == 1 && world.day <= @sim.mine_opens + 1 {
    return "鉱石をクリックすると、途中の岩を砕いて進みます。鉱石の数字は、そこまでにかかる体力です。小さい数の銅から採りましょう。"
  }
  if world.floor < @sim.cave_floors && world.floor == world.deepest {
    return "階段に着くと、次から地下\{world.floor + 1}階へ直接行けます。深い階ほど高い鉱石がありますが、岩は硬くなります。"
  }
  "鉱石をクリックすると、途中の岩を砕いて進みます。残りの体力で、岩をあと\{world.stamina / cost}個砕けます。"
}

///|
fn sum(values : Array[Int32]) -> Int32 {
  values.fold(init=0, (total, value) => total + value)
}

///|
/// Day number of the largest income.
fn best_day(world : @sim.World) -> Int32 {
  let mut best = 0
  for i, book in world.books {
    if book.income() > world.books[best].income() {
      best = i
    }
  }
  best + 1
}

///|
/// Name of what earned most on a day.
fn main_good(book : @sim.DayBook) -> String {
  let mut trade = 0
  for i, value in book.earned {
    if value > book.earned[trade] {
      trade = i
    }
  }
  match @sim.trades[trade] {
    Fields => {
      let mut best = 0
      for i, count in book.picked {
        if count * @sim.crops[i].info().price >
          book.picked[best] * @sim.crops[best].info().price {
          best = i
        }
      }
      if book.picked[best] == 0 {
        "作物"
      } else {
        "\{crop_name(@sim.crops[best])}\{book.picked[best]}株"
      }
    }
    Mine => "鉱石"
    Hens => "卵"
    Wild => "野草"
  }
}

///|
/// Explain the result from the books: what earned, and what held it back.
fn Farm::review(self : Farm) -> Array[String] {
  let world = self.world
  let best = best_day(world)
  let earned = Array::makei(@sim.trades.length(), i => {
    sum(world.books.map(book => book.earned[i]))
  })
  let lines = if world.status == Won {
    [
      if world.day < @sim.last_day {
        "\{world.day}日目に \{world.money} コインになり、期限より\{@sim.last_day - world.day}日早く谷の畑を買い取りました。"
      } else {
        "最後の日に \{world.money} コインになり、谷の畑を買い取りました。"
      },
    ]
  } else {
    [
      "\{@sim.last_day}日で \{world.money} コイン。目標の \{@sim.goal} まで、あと \{@sim.goal - world.money} でした。",
    ]
  }
  if sum(earned) == 0 {
    lines.push("売上は一度もありませんでした。")
    lines.push(self.lesson())
    return lines
  }
  lines.push(
    "いちばん稼いだのは\{best}日目の \{world.books[best - 1].income()} コイン(\{main_good(world.books[best - 1])})。",
  )
  lines.push(
    "収入は 畑\{earned[0]}、鉱山\{earned[1]}、卵\{earned[2]}、野草\{earned[3]} でした。",
  )
  lines.push(self.lesson())
  lines
}

///|
/// The habit that cost the most, as something to try next time.
fn Farm::lesson(self : Farm) -> String {
  let world = self.world
  let books = world.books
  let effort = Array::makei(@sim.chores.length(), i => {
    sum(books.map(book => book.effort[i]))
  })
  let dry = sum(books.map(book => book.dry))
  let idle = sum(books.map(book => book.idle))
  let share = effort[1] * 100 / sum(effort).max(1)
  let long = sum(books.map(book => book.picked[3] + book.picked[4]))
  if dry >= 6 {
    "水が足りずに育たなかった株が、のべ\{dry}株ありました。世話できる数だけ植えるか、散水機を先に置きましょう。"
  } else if idle >= world.day * 25 {
    "使わずに寝た体力が、合計\{idle}ありました。余る日は、種を多く買うか鉱山へ行きましょう。"
  } else if share >= 35 {
    "体力の\{share}%が水やりでした。3日目に銅を集めて4日目に散水機を置くと、その分だけ畑を広げられます。"
  } else if long == 0 {
    "5日目に入るカボチャかイチゴを、早い日にまとめてまくと、終盤の収入が大きく増えます。"
  } else if earned_by_hens(books) == 0 {
    "6日目に鶏を飼うと、野草だけで毎日の収入が増えます。早いほど元が取れます。"
  } else {
    "4日目から散水機を増やし、7日目までにカボチャの株を増やすと、もっと早く届きます。"
  }
}

///|
fn earned_by_hens(books : Array[@sim.DayBook]) -> Int32 {
  sum(books.map(book => book.earned[2]))
}
