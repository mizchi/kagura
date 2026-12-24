///|
/// The chart of the voyage.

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
  draw_waters(canvas)
  for column in voyage.map {
    for place in column {
      draw_routes(canvas, voyage, place)
    }
  }
  for column in voyage.map {
    for place in column {
      self.draw_place(canvas, place, column.length())
    }
  }
  draw_legend(canvas)
  self.draw_choice(canvas)
}

///|
/// The sea with its islands, and the harbor on the right.
fn draw_waters(canvas : @kit.Canvas) -> Unit {
  let tick = canvas.tick.to_double()
  canvas.rect(8.0, 42.0, 944.0, 290.0, 0x1d4a5f)
  for i in 0..<40 {
    let x = 30.0 + (i * 137 % 900).to_double()
    let y = 56.0 + (i * 71 % 262).to_double()
    let sway = (@math.sin(tick / 40.0 + i.to_double()) * 3.0).round()
    canvas.rect(x + sway, y, 16.0, 2.0, 0x336b82)
  }
  for spot in [(118.0, 262.0), (300.0, 72.0), (448.0, 284.0), (654.0, 70.0)] {
    let (x, y) = spot
    canvas.circle(x, y, 22.0, 0x9c8a5a)
    canvas.circle(x, y - 2.0, 16.0, 0x4f7a4a)
    canvas.tile((4, 1), x - 8.0, y - 14.0, 0x86b87a, size=1.0)
  }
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
}

///|
/// Lines to the places that can be reached from this one.
fn draw_routes(
  canvas : @kit.Canvas,
  voyage : @sim.Voyage,
  place : @sim.Place,
) -> Unit {
  guard voyage.map.get(place.column + 1) is Some(ahead) else { return }
  let (x, y) = place_spot(place, voyage.map[place.column].length())
  let here = place.column == voyage.column && place.row == voyage.row
  for row in place.next {
    let (nx, ny) = place_spot(ahead[row], ahead.length())
    canvas.line(
      x,
      y,
      nx,
      ny,
      if here {
        @kit.gold
      } else {
        0x6b98a8
      },
      width=if here { 4.0 } else { 2.0 },
      alpha=if place.column < voyage.column { 0.3 } else { 0.9 },
    )
  }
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
    let (kind, name) = mark
    canvas.tile(place_icon(kind), x, 312.0, place_color(kind), size=1.0)
    canvas.text(x + 22.0, 312.0, name, color=soft)
    x += 54.0 + @kit.text_width(name)
  }
}

///|
fn ShipGame::draw_place(
  self : ShipGame,
  canvas : @kit.Canvas,
  place : @sim.Place,
  count : Int32,
) -> Unit {
  let voyage = self.voyage
  let (x, y) = place_spot(place, count)
  let here = place.column == voyage.column && place.row == voyage.row
  let past = place.column <= voyage.column && !here
  let boss = place.kind == Sea(Flagship)
  if place.column == voyage.column + 1 && voyage.ways().contains(place.row) {
    self.draw_way(canvas, place.row, x, y)
  } else {
    if boss {
      canvas.circle(x, y, 32.0, @kit.bad)
    }
    let r = if boss { 29.0 } else { 23.0 }
    let (rim, water) = if past {
      (0x31505f, 0x1f3b48)
    } else {
      (0x8fb0bd, 0x22304a)
    }
    canvas.circle(x, y, r, rim)
    canvas.circle(x, y, r - 2.0, water)
  }
  if here {
    canvas.tile((10, 19), x - 24.0, y - 26.0, @kit.ink, size=3.0)
    canvas.text(x, y + 28.0, "今ここ", align=Center)
    return
  }
  let size = if boss { 3.0 } else { 2.0 }
  canvas.tile(
    place_icon(place.kind),
    x - 8.0 * size,
    y - 8.0 * size,
    if past {
      0x4d6d7c
    } else {
      place_color(place.kind)
    },
    size~,
  )
}

///|
/// The ring of a place that can be chosen now.
fn ShipGame::draw_way(
  self : ShipGame,
  canvas : @kit.Canvas,
  row : Int32,
  x : Double,
  y : Double,
) -> Unit {
  let hovered = canvas.area(way_id(row), x - 30.0, y - 30.0, 60.0, 60.0)
  let chosen = self.way == row
  let pulse = @math.sin(canvas.tick.to_double() / 12.0) * 2.0
  canvas.circle(x, y, 27.0 + (if chosen { pulse } else { 0.0 }), @kit.gold)
  canvas.circle(x, y, if hovered || chosen { 23.0 } else { 25.0 }, 0x22304a)
}

///|
/// What the chosen place holds, in words, before sailing.
fn ShipGame::draw_choice(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  let voyage = self.voyage
  canvas.panel(8.0, 340.0, 944.0, 144.0)
  if !voyage.ways().contains(self.way) {
    return
  }
  let kind = voyage.map[voyage.column + 1][self.way].kind
  let color = place_color(kind)
  canvas.tile(place_icon(kind), 26.0, 354.0, color, size=3.0)
  canvas.text(90.0, 354.0, place_name(kind), color~, size=2.0)
  canvas.paragraph(90.0, 394.0, 590.0, place_summary(kind)) |> ignore
  let reward = match kind {
    Sea(foe) if foe != Flagship =>
      "勝つと 金貨 \{@sim.prize(foe, false)} と品1つ"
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
    color=go_fill,
  )
}
