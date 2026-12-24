///|
fn Farm::draw_shop(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.modal(alpha=0.55)
  let (x, y, w, h) = (60.0, 30.0, 840.0, 480.0)
  canvas.panel(x, y, w, h, border=0x6fa9c9)
  canvas.tile((5, 20), x + 16.0, y + 12.0, 0xcdeeff)
  canvas.text(x + 56.0, y + 20.0, "店", color=@kit.gold)
  canvas.tile((41, 4), x + 330.0, y + 12.0, @kit.gold)
  canvas.text(x + 368.0, y + 20.0, "\{world.money} コイン", color=@kit.gold)
  canvas.text(x + 500.0, y + 20.0, "体力 \{world.stamina}")
  canvas.button("close", x + w - 146.0, y + 10.0, 130.0, 36.0, "戻る [Esc]")
  |> ignore
  let value = world.basket_value()
  canvas.button(
    "sell",
    x + 90.0,
    y + 10.0,
    220.0,
    36.0,
    if value > 0 {
      "かごを全部売る +\{value} [S]"
    } else {
      "かごは空です"
    },
    enabled=value > 0,
    hotkey=Char('S'),
    color=0x7a6426,
  )
  |> ignore
  let seeds = self.window is Seeds
  canvas.button(
    "tab_seeds",
    x + 16.0,
    y + 58.0,
    160.0,
    34.0,
    "種 [1]",
    selected=seeds,
    hotkey=Char('1'),
  )
  |> ignore
  let opens = @sim.Ware::Sprinkler.info().opens
  canvas.button(
    "tab_tools",
    x + 184.0,
    y + 58.0,
    220.0,
    34.0,
    if world.day >= opens {
      "道具と家畜 [2]"
    } else {
      "道具は\{opens}日目から"
    },
    enabled=world.day >= opens,
    selected=!seeds,
    hotkey=Char('2'),
  )
  |> ignore
  if seeds {
    self.draw_seed_table(canvas, x, y + 100.0, w)
  } else {
    self.draw_ware_table(canvas, x, y + 100.0, w)
  }
}

///|
fn Farm::draw_seed_table(
  self : Farm,
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let world = self.world
  // Column centers; the head and every row share them.
  let columns = [250.0, 346.0, 456.0, 550.0, 638.0]
  for
    i, name in [
      "種の値段", "採れる日", "売値", "水やり", "もうけ",
    ] {
    canvas.text(x + columns[i], y + 2.0, name, align=Center, color=@kit.dim)
  }
  for i, crop in @sim.crops {
    let info = crop.info()
    let top = y + 24.0 + i.to_double() * 58.0
    let open = info.opens <= world.day
    let fits = crop.finishes(world.day)
    canvas.panel(
      x + 12.0,
      top,
      w - 24.0,
      52.0,
      fill=if open && fits { 0x25324a } else { 0x1c2230 },
    )
    draw_produce(canvas, crop, x + 40.0, top + 24.0)
    canvas.text(
      x + 66.0,
      top + 9.0,
      crop_name(crop),
      color=if open && fits { @kit.ink } else { @kit.dim },
    )
    canvas.text(
      x + 66.0,
      top + 29.0,
      "持っている種 \{world.seed_count(crop)}",
      color=@kit.dim,
    )
    if !open {
      canvas.text(
        x + columns[2],
        top + 18.0,
        "\{info.opens}日目から売り出します",
        align=Center,
        color=@kit.dim,
      )
      continue
    }
    if !fits {
      canvas.text(
        x + columns[2],
        top + 18.0,
        "\{info.nights}回寝る必要があり、最終日に間に合いません",
        align=Center,
        color=@kit.bad,
      )
      continue
    }
    let middle = top + 18.0
    canvas.text(
      x + columns[0],
      middle,
      "\{info.seed}",
      align=Center,
      color=if world.money >= info.seed { @kit.gold } else { @kit.bad },
    )
    canvas.text(
      x + columns[1],
      middle,
      "\{world.day + info.nights}日目",
      align=Center,
    )
    let times = crop.pickings(world.day)
    canvas.text(
      x + columns[2],
      middle,
      if info.again > 0 {
        "\{info.price} ×\{times}回"
      } else {
        "\{info.price}"
      },
      align=Center,
    )
    canvas.text(
      x + columns[3],
      middle,
      "体力\{info.nights * world.water_cost()}",
      align=Center,
      color=@kit.sky,
    )
    let profit = crop.profit(world.day)
    canvas.text(
      x + columns[4],
      middle,
      if profit > 0 {
        "+\{profit}"
      } else {
        "\{profit}"
      },
      align=Center,
      color=if profit > 0 { @kit.good } else { @kit.bad },
    )
    for j, count in [1, 5] {
      canvas.button(
        buy_id(crop, count),
        x + 680.0 + j.to_double() * 72.0,
        top + 8.0,
        66.0,
        34.0,
        "\{count}つ",
        enabled=world.seed_problem(crop, count) == "",
        color=0x3c7a4e,
      )
      |> ignore
    }
  }
  let by_hand = world.hand_watered()
  let mut bought = 0
  for crop in @sim.crops {
    bought += world.seed_count(crop)
  }
  let room = (world.plantable() - bought).max(0)
  canvas.text(
    x + 20.0,
    y + 322.0,
    if by_hand > 0 {
      "今の畑は、晴れの日の水やりに毎日 体力\{by_hand * world.water_cost()} を使います(\{by_hand}株)。散水機の届く株は体力を使いません。"
    } else {
      "表の水やりは、1株が実るまでにかかる体力です。雨の日と、散水機の届く株では使いません。"
    },
    color=@kit.dim,
  )
  canvas.text(
    x + 20.0,
    y + 344.0,
    if room > 0 {
      "残りの体力で今日まいて水をやれるのは、持っている種のほかに あと\{room}株です。"
    } else {
      "今日の体力で世話できるのは、持っている種の分までです。"
    },
    color=if room > 0 { @kit.sky } else { @kit.orange },
  )
}

///|
fn Farm::draw_ware_table(
  self : Farm,
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let world = self.world
  for i, ware in @sim.wares {
    let info = ware.info()
    let top = y + 4.0 + i.to_double() * 62.0
    let problem = world.ware_problem(ware)
    let open = info.opens <= world.day
    canvas.panel(
      x + 12.0,
      top,
      w - 24.0,
      56.0,
      fill=if open { 0x25324a } else { 0x1c2230 },
    )
    draw_ware(canvas, ware, x + 24.0, top + 11.0)
    let owned = match ware {
      Sprinkler => " (手持ち\{world.sprinklers})"
      Hen => " (\{world.hens}羽)"
      _ => ""
    }
    canvas.text(
      x + 70.0,
      top + 9.0,
      ware_name(ware) + owned,
      color=if open { @kit.ink } else { @kit.dim },
    )
    if open {
      canvas.text(x + 70.0, top + 31.0, ware_note(world, ware), color=0xb9c6de)
      canvas.text(
        x + 520.0,
        top + 9.0,
        if info.copper > 0 {
          "\{info.cost}コインと銅\{info.copper}個"
        } else {
          "\{info.cost}コイン"
        },
        align=Right,
        color=@kit.gold,
      )
    }
    canvas.button(
      ware_id(ware),
      x + w - 172.0,
      top + 8.0,
      150.0,
      38.0,
      if problem == "" {
        "買う"
      } else {
        problem
      },
      enabled=problem == "",
      color=0x3c7a4e,
    )
    |> ignore
  }
  let copper = world.good_count(Copper)
  canvas.text(
    x + 20.0,
    y + 334.0,
    "持っている銅 \{copper}個。銅はかごと一緒には売れません。",
    color=good_color(Copper),
  )
  canvas.button(
    "sell_copper",
    x + w - 172.0,
    y + 324.0,
    150.0,
    36.0,
    "銅を1個売る +\{@sim.Good::Copper.price()}",
    enabled=copper > 0,
    color=0x7a5636,
  )
  |> ignore
}
