///|
/// The chart and the places without a battle.

///|
fn place_spot(place : @sim.Place, count : Int32) -> (Double, Double) {
  let x = 52.0 + place.column.to_double() * 88.0
  let y = match count {
    1 => 170.0
    2 => 122.0 + place.row.to_double() * 96.0
    _ => 84.0 + place.row.to_double() * 86.0
  }
  (x, y)
}

///|
fn ShipGame::draw_chart(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  let voyage = self.voyage
  let tick = canvas.tick.to_double()
  canvas.rect(8.0, 42.0, 944.0, 290.0, 0x1d4a5f)
  for i in 0..<40 {
    let x = 30.0 + (i * 137 % 900).to_double()
    let y = 56.0 + (i * 71 % 262).to_double()
    let sway = (@math.sin(tick / 40.0 + i.to_double()) * 3.0).round()
    canvas.rect(x + sway, y, 16.0, 2.0, 0x336b82)
  }
  for spot in [(118.0, 262.0), (300.0, 72.0), (448.0, 284.0), (654.0, 70.0)] {
    canvas.circle(spot.0, spot.1, 22.0, 0x9c8a5a)
    canvas.circle(spot.0, spot.1 - 2.0, 16.0, 0x4f7a4a)
    canvas.tile((4, 1), spot.0 - 8.0, spot.1 - 14.0, 0x86b87a, size=1.0)
  }
  // The harbor.
  canvas.polygon(
    [
      (898.0, 42.0),
      (952.0, 42.0),
      (952.0, 332.0),
      (910.0, 332.0),
      (884.0, 190.0),
    ],
    0x9c8a5a,
  )
  canvas.tile((5, 19), 908.0, 150.0, @kit.ink)
  canvas.tile((0, 21), 912.0, 200.0, 0xe0c9a6)
  canvas.text(924.0, 128.0, "港", align=Center, color=@kit.night)
  let ways = voyage.ways()
  for column in voyage.map {
    for place in column {
      let (x, y) = place_spot(place, column.length())
      if place.column + 1 < @sim.columns {
        let ahead = voyage.map[place.column + 1]
        for row in place.next {
          let (nx, ny) = place_spot(ahead[row], ahead.length())
          let open = place.column == voyage.column &&
            place.row == voyage.row &&
            ways.contains(row)
          canvas.line(
            x,
            y,
            nx,
            ny,
            if open {
              @kit.gold
            } else {
              0x6b98a8
            },
            width=if open { 4.0 } else { 2.0 },
            alpha=if place.column < voyage.column { 0.3 } else { 0.9 },
          )
        }
      }
    }
  }
  for column in voyage.map {
    for place in column {
      self.draw_place(canvas, place, column.length(), ways)
    }
  }
  draw_legend(canvas)
  self.draw_choice(canvas, ways)
}

///|
/// What the marks mean, so that the road beyond the next place can be read.
fn draw_legend(canvas : @kit.Canvas) -> Unit {
  canvas.rect(8.0, 308.0, 944.0, 24.0, 0x12303f)
  let marks : Array[(@sim.PlaceKind, String)] = [
    (Sea(Skiff), "戦い"),
    (Bounty(Skiff), "手ごわい"),
    (Market, "店"),
    (Inlet, "入り江"),
    (Rescue, "助けを求める船"),
    (Wreck, "沈みかけた船"),
    (Toll, "関所"),
  ]
  let mut x = 22.0
  for mark in marks {
    canvas.tile(place_icon(mark.0), x, 312.0, place_color(mark.0), size=1.0)
    canvas.text(x + 22.0, 312.0, mark.1, color=0xc5d0ea)
    x += 54.0 + @kit.text_width(mark.1)
  }
}

///|
fn ShipGame::draw_place(
  self : ShipGame,
  canvas : @kit.Canvas,
  place : @sim.Place,
  count : Int32,
  ways : Array[Int32],
) -> Unit {
  let voyage = self.voyage
  let (x, y) = place_spot(place, count)
  let here = place.column == voyage.column && place.row == voyage.row
  let open = place.column == voyage.column + 1 && ways.contains(place.row)
  let past = place.column <= voyage.column && !here
  let color = place_color(place.kind)
  let boss = place.kind == Sea(Flagship)
  if boss && !open {
    canvas.circle(x, y, 32.0, @kit.bad)
  }
  if open {
    let hovered = canvas.area(way_id(place.row), x - 30.0, y - 30.0, 60.0, 60.0)
    let pulse = @math.sin(canvas.tick.to_double() / 12.0) * 2.0
    let chosen = self.way == place.row
    canvas.circle(x, y, 27.0 + (if chosen { pulse } else { 0.0 }), @kit.gold)
    canvas.circle(x, y, if hovered || chosen { 23.0 } else { 25.0 }, 0x22304a)
  } else {
    canvas.circle(
      x,
      y,
      if boss {
        29.0
      } else {
        23.0
      },
      if past {
        0x31505f
      } else {
        0x8fb0bd
      },
    )
    canvas.circle(
      x,
      y,
      if boss {
        27.0
      } else {
        21.0
      },
      if past {
        0x1f3b48
      } else {
        0x22304a
      },
    )
  }
  if here {
    canvas.tile((10, 19), x - 24.0, y - 26.0, @kit.ink, size=3.0)
    canvas.text(x, y + 28.0, "今ここ", align=Center)
  } else {
    let size = if boss { 3.0 } else { 2.0 }
    canvas.tile(
      place_icon(place.kind),
      x - 8.0 * size,
      y - 8.0 * size,
      if past {
        0x4d6d7c
      } else {
        color
      },
      size~,
    )
  }
}

///|
/// What the chosen place holds, in words, before sailing.
fn ShipGame::draw_choice(
  self : ShipGame,
  canvas : @kit.Canvas,
  ways : Array[Int32],
) -> Unit {
  let voyage = self.voyage
  canvas.panel(8.0, 340.0, 944.0, 144.0)
  if voyage.column + 1 >= @sim.columns || !ways.contains(self.way) {
    return
  }
  let kind = voyage.map[voyage.column + 1][self.way].kind
  let color = place_color(kind)
  canvas.tile(place_icon(kind), 26.0, 354.0, color, size=3.0)
  canvas.text(90.0, 354.0, place_name(kind), color~, size=2.0)
  canvas.paragraph(90.0, 394.0, 590.0, place_summary(kind)) |> ignore
  let reward = match kind {
    Sea(Flagship) => ""
    Sea(foe) => "勝つと 金貨 \{@sim.prize(foe, false)} と品1つ"
    Bounty(foe) => "勝つと 金貨 \{@sim.prize(foe, true)} と良い品1つ"
    _ => ""
  }
  canvas.text(90.0, 456.0, reward, color=@kit.gold)
  canvas.button(
    "sail",
    716.0,
    378.0,
    220.0,
    66.0,
    "ここへ進む\n[Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}

///|
/// The sea behind a page, and a panel `h` tall.
fn draw_scene(canvas : @kit.Canvas, kind : @sim.PageKind, h : Double) -> Unit {
  draw_sea(canvas)
  let (icon, color) = match kind {
    Spoils => ((8, 6), @kit.gold)
    Visit(place) => (place_icon(place), place_color(place))
  }
  let ours = canvas.tick.to_double() / 30.0
  canvas.tile(
    (10, 19),
    40.0,
    250.0 + (@math.sin(ours) * 3.0).round(),
    @kit.ink,
    size=4.0,
  )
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
    Spoils => {
      let next = if self.voyage.column == 0 {
        "敵の大砲を外して、こちらの船に積めます。2門あれば、同時に撃てます。"
      } else {
        "船が沈む前に、もう1つだけ持ち出せます。"
      }
      (
        "戦いに勝った",
        "金貨を\{self.voyage.earned}枚手に入れました。" + next,
      )
    }
    Visit(place) => (place_name(place), place_story(place))
  }
  canvas.text(210.0, 66.0, title, size=2.0, color=@kit.gold)
  canvas.paragraph(210.0, 108.0, 600.0, story) |> ignore
  for i, deal in page.deals {
    let y = 168.0 + i.to_double() * 98.0
    let problem = self.voyage.deal_problem(deal)
    canvas.button(
      deal_id(i),
      144.0,
      y,
      672.0,
      84.0,
      "",
      hotkey=Char("123"[i].unsafe_to_char()),
      color=if problem == "" { 0x2c4068 } else { 0x232c43 },
    )
    |> ignore
    canvas.text(162.0, y + 14.0, "\{i + 1}", color=@kit.dim)
    canvas.text(
      186.0,
      y + 14.0,
      deal.label,
      color=if problem == "" { @kit.ink } else { @kit.dim },
    )
    if problem != "" {
      canvas.text(800.0, y + 14.0, problem, align=Right, color=@kit.bad)
    }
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
fn ShipGame::draw_news(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  guard self.voyage.page is Some(page) else { return }
  draw_scene(canvas, page.kind, 330.0)
  canvas.text(210.0, 74.0, "結果", size=2.0, color=@kit.gold)
  let news = self.voyage.news
  let bad = news.iter().any(gain => gain is Hull(n) && n < 0)
  let color = if bad { @kit.bad } else { @kit.good }
  canvas.tile(
    if bad {
      (12, 14)
    } else if news.iter().any(gain => gain is Weapon(_)) {
      (10, 12)
    } else {
      (41, 4)
    },
    448.0,
    128.0,
    color,
    size=4.0,
  )
  canvas.text(
    480.0,
    222.0,
    if bad {
      "うまくいきませんでした。"
    } else {
      "うまくいきました。"
    },
    align=Center,
  )
  canvas.text(480.0, 252.0, self.gains_text(news), align=Center, color~)
  canvas.button(
    "depart",
    370.0,
    302.0,
    220.0,
    54.0,
    "海図へ  [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}

///|
fn ShipGame::draw_market(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  let voyage = self.voyage
  draw_sea(canvas)
  draw_foam(canvas)
  canvas.rect(0.0, 336.0, 960.0, 204.0, 0x12303f)
  canvas.panel(12.0, 42.0, 616.0, 442.0)
  canvas.tile((41, 4), 26.0, 48.0, @kit.gold)
  canvas.text(66.0, 56.0, "買う", color=@kit.gold)
  canvas.text(
    612.0,
    56.0,
    "金貨 \{voyage.coins}",
    align=Right,
    color=@kit.gold,
  )
  for i, ware in voyage.wares {
    let y = 88.0 + i.to_double() * 56.0
    let problem = voyage.buy_problem(ware)
    let fine = problem == ""
    canvas.button(
      ware_id(i),
      22.0,
      y,
      596.0,
      49.0,
      "",
      hotkey=Char("1234567"[i].unsafe_to_char()),
      color=if fine { 0x2c4068 } else { 0x232c43 },
    )
    |> ignore
    canvas.tile(
      ware_icon(ware),
      32.0,
      y + 8.0,
      if fine {
        ware_color(ware)
      } else {
        0x5b6478
      },
    )
    canvas.text(
      76.0,
      y + 6.0,
      ware_name(ware),
      color=if fine { @kit.ink } else { @kit.dim },
    )
    canvas.text(76.0, y + 26.0, self.ware_effect(ware), color=0xc5d0ea)
    canvas.text(
      606.0,
      y + 6.0,
      "金貨 \{ware.price()}",
      align=Right,
      color=if fine { @kit.gold } else { @kit.dim },
    )
    if !fine {
      canvas.text(606.0, y + 26.0, problem, align=Right, color=0xffb3b3)
    }
  }
  self.draw_hold(canvas)
}

///|
/// Our ship beside the shop: what is on board, and the guns it can sell.
fn ShipGame::draw_hold(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  let voyage = self.voyage
  let ship = voyage.ship
  let x = 640.0
  canvas.panel(x, 42.0, 308.0, 442.0)
  canvas.text(x + 14.0, 56.0, "積んでいる大砲", color=@kit.dim)
  for i, gun in ship.guns {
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
      color=if fine { 0x4a4460 } else { 0x232c43 },
    )
    |> ignore
  }
  canvas.text(x + 14.0, 294.0, "船の部屋", color=@kit.dim)
  for i, part in @sim.powered {
    let y = 318.0 + i.to_double() * 22.0
    let room = ship.room(part)
    canvas.text(x + 14.0, y, part_name(part), color=part_color(part))
    for k in 0..<room.level {
      canvas.rect(
        x + 80.0 + k.to_double() * 18.0,
        y + 2.0,
        14.0,
        12.0,
        if k < room.power {
          part_color(part)
        } else {
          0x333d57
        },
      )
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
    color=0x3c7a4e,
  )
  |> ignore
}
