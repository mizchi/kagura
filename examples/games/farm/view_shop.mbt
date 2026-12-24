///|
let shop_w : Double = 840.0

///|
fn Farm::draw_shop(self : Farm, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, y) = @kit.open_box(canvas, shop_w, 480.0, border=0x6fa9c9, dim=0.55)
  canvas.tile((5, 20), x + 16.0, y + 12.0, 0xcdeeff)
  canvas.text(x + 56.0, y + 20.0, "店", color=@kit.gold)
  canvas.tile((41, 4), x + 330.0, y + 12.0, @kit.gold)
  canvas.text(x + 368.0, y + 20.0, "\{world.money} コイン", color=@kit.gold)
  canvas.text(x + 500.0, y + 20.0, "体力 \{world.stamina}")
  canvas.button(
    "close",
    x + shop_w - 146.0,
    y + 10.0,
    130.0,
    36.0,
    "戻る [Esc]",
  )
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
  if seeds {
    draw_seed_table(canvas, world, x, y + 100.0)
  } else {
    draw_ware_table(canvas, world, x, y + 100.0)
  }
}

///|
/// Heads and centers of the columns of the seed table, from its left edge.
let seed_columns : Array[(String, Double)] = [
  ("種の値段", 250.0),
  ("採れる日", 346.0),
  ("売値", 456.0),
  ("水やり", 550.0),
  ("もうけ", 638.0),
]

///|
fn draw_seed_table(
  canvas : @kit.Canvas,
  world : @sim.World,
  x : Double,
  y : Double,
) -> Unit {
  for column in seed_columns {
    canvas.text(x + column.1, y + 2.0, column.0, align=Center, color=@kit.dim)
  }
  for i, crop in @sim.crops {
    draw_seed(canvas, world, crop, x, y + 24.0 + i.to_double() * 58.0)
  }
  draw_seed_advice(canvas, world, x + 20.0, y + 322.0)
}

///|
/// One seed: what it comes to if sown today, or why it is not for sale.
fn draw_seed(
  canvas : @kit.Canvas,
  world : @sim.World,
  crop : @sim.Crop,
  x : Double,
  top : Double,
) -> Unit {
  let info = crop.info()
  let refusal = if info.opens > world.day {
    Some(("\{info.opens}日目から売り出します", @kit.dim))
  } else if !crop.finishes(world.day) {
    let text = "\{info.nights}回寝る必要があり、最終日に間に合いません"
    Some((text, @kit.bad))
  } else {
    None
  }
  let (fill, ink) = if refusal is None {
    (0x25324a, @kit.ink)
  } else {
    (0x1c2230, @kit.dim)
  }
  canvas.panel(x + 12.0, top, shop_w - 24.0, 52.0, fill~)
  draw_produce(canvas, crop, x + 40.0, top + 24.0)
  canvas.text(x + 66.0, top + 9.0, crop_name(crop), color=ink)
  let held = "持っている種 \{world.seed_count(crop)}"
  canvas.text(x + 66.0, top + 29.0, held, color=@kit.dim)
  match refusal {
    Some((text, color)) => {
      let middle = x + seed_columns[2].1
      canvas.text(middle, top + 18.0, text, align=Center, color~)
    }
    None => draw_seed_offer(canvas, world, crop, x, top)
  }
}

///|
/// The numbers of a seed that is for sale, and the buttons that buy it.
fn draw_seed_offer(
  canvas : @kit.Canvas,
  world : @sim.World,
  crop : @sim.Crop,
  x : Double,
  top : Double,
) -> Unit {
  fn put(column : Int32, text : String, color : Int32) {
    let middle = x + seed_columns[column].1
    canvas.text(middle, top + 18.0, text, align=Center, color~)
  }

  let info = crop.info()
  let color = if world.money >= info.seed { @kit.gold } else { @kit.bad }
  put(0, "\{info.seed}", color)
  put(1, "\{world.day + info.nights}日目", @kit.ink)
  let price = if info.again > 0 {
    "\{info.price} ×\{crop.pickings(world.day)}回"
  } else {
    "\{info.price}"
  }
  put(2, price, @kit.ink)
  put(3, "体力\{info.nights * world.water_cost()}", @kit.sky)
  let profit = crop.profit(world.day)
  let (gain, color) = if profit > 0 {
    ("+\{profit}", @kit.good)
  } else {
    ("\{profit}", @kit.bad)
  }
  put(4, gain, color)
  for i, count in [1, 5] {
    canvas.button(
      buy_id(crop, count),
      x + 680.0 + i.to_double() * 72.0,
      top + 8.0,
      66.0,
      34.0,
      "\{count}つ",
      enabled=world.seed_problem(crop, count) == "",
      color=go_on,
    )
  }
}

///|
/// How many more plants the hero can look after.
fn draw_seed_advice(
  canvas : @kit.Canvas,
  world : @sim.World,
  x : Double,
  y : Double,
) -> Unit {
  let by_hand = world.hand_watered()
  canvas.text(
    x,
    y,
    if by_hand > 0 {
      "今の畑は、晴れの日の水やりに毎日 体力\{by_hand * world.water_cost()} を使います(\{by_hand}株)。散水機の届く株は体力を使いません。"
    } else {
      "表の水やりは、1株が実るまでにかかる体力です。雨の日と、散水機の届く株では使いません。"
    },
    color=@kit.dim,
  )
  let held = sum(@sim.crops.map(crop => world.seed_count(crop)))
  let room = world.plantable() - held
  canvas.text(
    x,
    y + 22.0,
    if room > 0 {
      "残りの体力で今日まいて水をやれるのは、持っている種のほかに あと\{room}株です。"
    } else {
      "今日の体力で世話できるのは、持っている種の分までです。"
    },
    color=if room > 0 { @kit.sky } else { @kit.orange },
  )
}

///|
fn draw_ware_table(
  canvas : @kit.Canvas,
  world : @sim.World,
  x : Double,
  y : Double,
) -> Unit {
  for i, ware in @sim.wares {
    draw_ware_offer(canvas, world, ware, x, y + 4.0 + i.to_double() * 62.0)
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
    x + shop_w - 172.0,
    y + 324.0,
    150.0,
    36.0,
    "銅を1個売る +\{@sim.Good::Copper.price()}",
    enabled=copper > 0,
    color=0x7a5636,
  )
}

///|
/// One ware. What it is for shows once the shop has it.
fn draw_ware_offer(
  canvas : @kit.Canvas,
  world : @sim.World,
  ware : @sim.Ware,
  x : Double,
  top : Double,
) -> Unit {
  let info = ware.info()
  let open = info.opens <= world.day
  let (fill, ink) = if open {
    (0x25324a, @kit.ink)
  } else {
    (0x1c2230, @kit.dim)
  }
  canvas.panel(x + 12.0, top, shop_w - 24.0, 56.0, fill~)
  draw_ware(canvas, ware, x + 24.0, top + 11.0)
  let owned = match ware {
    Sprinkler => " (手持ち\{world.sprinklers})"
    Hen => " (\{world.hens}羽)"
    _ => ""
  }
  canvas.text(x + 70.0, top + 9.0, ware_name(ware) + owned, color=ink)
  if open {
    canvas.text(x + 70.0, top + 31.0, ware_note(world, ware), color=0xb9c6de)
    let price = if info.copper > 0 {
      "\{info.cost}コインと銅\{info.copper}個"
    } else {
      "\{info.cost}コイン"
    }
    canvas.text(x + 520.0, top + 9.0, price, align=Right, color=@kit.gold)
  }
  let problem = world.ware_problem(ware)
  canvas.button(
    ware_id(ware),
    x + shop_w - 172.0,
    top + 8.0,
    150.0,
    38.0,
    if problem == "" {
      "買う"
    } else {
      problem
    },
    enabled=problem == "",
    color=go_on,
  )
}
