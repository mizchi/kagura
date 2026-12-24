///|
/// The places without a battle: a choice, its result, and the shop.

///|
/// The sea behind a page, and a panel `h` tall.
fn draw_scene(canvas : @kit.Canvas, kind : @sim.PageKind, h : Double) -> Unit {
  draw_sea(canvas)
  let (icon, color) = match kind {
    Spoils => ((8, 6), @kit.gold)
    Visit(place) => (place_icon(place), place_color(place))
  }
  let bob = (@math.sin(canvas.tick.to_double() / 30.0) * 3.0).round()
  canvas.tile((10, 19), 40.0, 250.0 + bob, @kit.ink, size=4.0)
  if kind is Visit(Inlet) {
    canvas.circle(860.0, 300.0, 110.0, 0x4f7a4a)
    canvas.circle(100.0, 320.0, 110.0, 0x4f7a4a)
    canvas.tile((4, 1), 830.0, 170.0, 0x86b87a, size=4.0)
  }
  draw_foam(canvas)
  canvas.rect(0.0, 336.0, 960.0, 204.0, 0x12303f)
  canvas.panel(120.0, 48.0, 720.0, h)
  canvas.tile(icon, 144.0, 62.0, color, size=3.0)
}

///|
fn ShipGame::draw_deals(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  guard self.voyage.page is Some(page) else { return }
  draw_scene(canvas, page.kind, 132.0 + page.deals.length().to_double() * 98.0)
  let (title, story) = match page.kind {
    Spoils => ("戦いに勝った", self.spoils_story())
    Visit(place) => (place_name(place), place_story(place))
  }
  canvas.text(210.0, 66.0, title, size=2.0, color=@kit.gold)
  canvas.paragraph(210.0, 108.0, 600.0, story) |> ignore
  for i, deal in page.deals {
    let y = 168.0 + i.to_double() * 98.0
    let problem = self.voyage.deal_problem(deal)
    let fine = problem == ""
    canvas.button(
      deal_id(i),
      144.0,
      y,
      672.0,
      84.0,
      "",
      hotkey=letter("123", i),
      color=offer_fill(fine),
    )
    canvas.text(162.0, y + 14.0, "\{i + 1}", color=@kit.dim)
    canvas.text(
      186.0,
      y + 14.0,
      deal.label,
      color=if fine { @kit.ink } else { @kit.dim },
    )
    canvas.text(800.0, y + 14.0, problem, align=Right, color=@kit.bad)
    canvas.paragraph(
      186.0,
      y + 40.0,
      610.0,
      self.deal_text(deal),
      color=0xffdf9a,
    )
    |> ignore
  }
}

///|
fn ShipGame::spoils_story(self : ShipGame) -> String {
  "金貨を\{self.voyage.earned}枚手に入れました。" +
  (if self.voyage.column == 0 {
    "敵の大砲を外して、こちらの船に積めます。2門あれば、同時に撃てます。"
  } else {
    "船が沈む前に、もう1つだけ持ち出せます。"
  })
}

///|
fn ShipGame::draw_news(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  guard self.voyage.page is Some(page) else { return }
  draw_scene(canvas, page.kind, 330.0)
  canvas.text(210.0, 74.0, "結果", size=2.0, color=@kit.gold)
  let news = self.voyage.news
  let (icon, color, verdict) = if self.bad_news() {
    ((12, 14), @kit.bad, "うまくいきませんでした。")
  } else if news.iter().any(gain => gain is Weapon(_)) {
    ((10, 12), @kit.good, "うまくいきました。")
  } else {
    ((41, 4), @kit.good, "うまくいきました。")
  }
  canvas.tile(icon, 448.0, 128.0, color, size=4.0)
  canvas.text(480.0, 222.0, verdict, align=Center)
  canvas.text(480.0, 252.0, self.gains_text(news), align=Center, color~)
  canvas.button(
    "depart",
    370.0,
    302.0,
    220.0,
    54.0,
    "海図へ  [Enter]",
    hotkey=Enter,
    color=go_fill,
  )
}

///|
fn ShipGame::draw_market(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  draw_sea(canvas)
  draw_foam(canvas)
  canvas.rect(0.0, 336.0, 960.0, 204.0, 0x12303f)
  canvas.panel(12.0, 42.0, 616.0, 442.0)
  canvas.tile((41, 4), 26.0, 48.0, @kit.gold)
  canvas.text(66.0, 56.0, "買う", color=@kit.gold)
  canvas.text(
    612.0,
    56.0,
    "金貨 \{self.voyage.coins}",
    align=Right,
    color=@kit.gold,
  )
  for i, ware in self.voyage.wares {
    self.draw_ware(canvas, ware, i)
  }
  draw_hold(canvas, self.voyage)
}

///|
fn ShipGame::draw_ware(
  self : ShipGame,
  canvas : @kit.Canvas,
  ware : @sim.Ware,
  index : Int32,
) -> Unit {
  let y = 88.0 + index.to_double() * 56.0
  let problem = self.voyage.buy_problem(ware)
  let fine = problem == ""
  canvas.button(
    ware_id(index),
    22.0,
    y,
    596.0,
    49.0,
    "",
    hotkey=letter("1234567", index),
    color=offer_fill(fine),
  )
  let color = if fine { ware_color(ware) } else { faded }
  canvas.tile(ware_icon(ware), 32.0, y + 8.0, color)
  canvas.text(
    76.0,
    y + 6.0,
    ware_name(ware),
    color=if fine { @kit.ink } else { @kit.dim },
  )
  canvas.text(76.0, y + 26.0, self.ware_effect(ware), color=soft)
  canvas.text(
    606.0,
    y + 6.0,
    "金貨 \{ware.price()}",
    align=Right,
    color=if fine { @kit.gold } else { @kit.dim },
  )
  canvas.text(606.0, y + 26.0, problem, align=Right, color=0xffb3b3)
}

///|
/// Our ship beside the shop: what is on board, and the guns it can sell.
fn draw_hold(canvas : @kit.Canvas, voyage : @sim.Voyage) -> Unit {
  let x = 640.0
  canvas.panel(x, 42.0, 308.0, 442.0)
  canvas.text(x + 14.0, 56.0, "積んでいる大砲", color=@kit.dim)
  for i, gun in voyage.ship.guns {
    let y = 84.0 + i.to_double() * 50.0
    canvas.tile(gun_icon(gun.kind), x + 12.0, y, gun_color(gun.kind))
    canvas.text(x + 52.0, y, gun_name(gun.kind))
    canvas.text(
      x + 52.0,
      y + 18.0,
      "動力 \{gun.kind.stats().need}",
      color=@kit.dim,
    )
    let fine = voyage.sell_problem(i) == ""
    canvas.button(
      sell_id(i),
      x + 186.0,
      y,
      108.0,
      36.0,
      "売る +\{gun.kind.resale()}",
      color=if fine { 0x4a4460 } else { off_fill },
    )
  }
  canvas.text(x + 14.0, 294.0, "船の部屋", color=@kit.dim)
  for i, part in @sim.powered {
    let y = 318.0 + i.to_double() * 22.0
    let room = voyage.ship.room(part)
    canvas.text(x + 14.0, y, part_name(part), color=part_color(part))
    for k in 0..<room.level {
      let color = if k < room.power { part_color(part) } else { 0x333d57 }
      canvas.rect(x + 80.0 + k.to_double() * 18.0, y + 2.0, 14.0, 12.0, color)
    }
  }
  canvas.button(
    "depart",
    x + 14.0,
    424.0,
    280.0,
    48.0,
    "店を出る  [Enter]",
    hotkey=Enter,
    color=go_fill,
  )
}
