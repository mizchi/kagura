///|
/// Middle of the first cell, the width of a hex and the height of a row.
let board_x : Double = 257.0

///|
let board_y : Double = 200.0

///|
let hex_w : Double = 94.0

///|
let row_h : Double = 62.0

///|
/// From the middle of a hex to its upper tip.
let hex_r : Double = 41.0

///|
/// Turn a place measured in hexes and rows, as the rules do, into pixels.
fn project(x : Double, y : Double) -> (Double, Double) {
  (board_x + x * hex_w, board_y + y * row_h)
}

///|
fn cell_point(cell : Int32) -> (Double, Double) {
  let (x, y) = @sim.middle(cell)
  project(x, y)
}

///|
/// Where the feet of a hero on this seat are.
fn seat_point(seat : Int32) -> (Double, Double) {
  (312.0 + seat.to_double() * 91.0, 560.0)
}

///|
/// Where the feet of a hero are before a battle.
fn hero_point(hero : @sim.Hero) -> (Double, Double) {
  if hero.cell >= 0 {
    let (x, y) = cell_point(hero.cell)
    (x, y + 16.0)
  } else {
    seat_point(hero.seat)
  }
}

///|
fn hex_points(
  x : Double,
  y : Double,
  scale : Double,
) -> Array[(Double, Double)] {
  let (w, r) = (hex_w / 2.0 * scale, hex_r * scale)
  [
    (x, y - r),
    (x + w, y - r / 2.0),
    (x + w, y + r / 2.0),
    (x, y + r),
    (x - w, y + r / 2.0),
    (x - w, y - r / 2.0),
  ]
}

///|
fn hex(
  canvas : @kit.Canvas,
  cell : Int32,
  fill : Int32,
  alpha : Double,
  scale~ : Double = 0.95,
) -> Unit {
  let (x, y) = cell_point(cell)
  canvas.polygon(hex_points(x, y, scale), fill, alpha~)
}

///|
fn hex_edge(
  canvas : @kit.Canvas,
  cell : Int32,
  color : Int32,
  alpha~ : Double = 1.0,
  width~ : Double = 2.0,
  scale~ : Double = 0.95,
) -> Unit {
  let (x, y) = cell_point(cell)
  let points = hex_points(x, y, scale)
  for i, from in points {
    let to = points[(i + 1) % 6]
    canvas.line(from.0, from.1, to.0, to.1, color, width~, alpha~)
  }
}

///|
/// The field: both halves, faint enough for the ground to show.
fn draw_field(canvas : @kit.Canvas, ours_lit~ : Bool = false) -> Unit {
  for cell in 0..<@sim.cells {
    let ours = @sim.place_of(cell).0 < @sim.half
    let lit = ours && ours_lit
    hex(
      canvas,
      cell,
      if ours {
        0xfff2c4
      } else {
        0x5a2430
      },
      if lit {
        0.34
      } else if ours {
        0.2
      } else {
        0.16
      },
    )
    hex_edge(
      canvas,
      cell,
      if ours {
        0xfff6da
      } else {
        0x48202a
      },
      alpha=if lit { 0.85 } else { 0.38 },
      width=1.5,
    )
  }
}

///|
/// The cells answer to the pointer from here on.
fn cell_areas(canvas : @kit.Canvas) -> Unit {
  for cell in 0..<@sim.cells {
    let (x, y) = cell_point(cell)
    // From tip to tip. `pointed_cell` settles where two of them overlap.
    canvas.area("cell_\{cell}", x - hex_w / 2.0, y - hex_r, hex_w, hex_r * 2.0)
    |> ignore
  }
}

///|
/// The cell whose drawn hex the pointer is in. Spots are rectangles, and those
/// of the cells reach into the hexes above and below.
fn pointed_cell(id : String, x : Double, y : Double) -> String {
  guard @kit.spot_numbers(id, "cell_") is [cell] else { return id }
  // Measured as if the hexes were not flattened, the nearest middle is that of
  // the hex around a point.
  let flat = hex_w / 3.0.sqrt() / hex_r
  let far = (cell : Int32) => {
    let (cx, cy) = cell_point(cell)
    (cx - x) * (cx - x) + (cy - y) * (cy - y) * flat * flat
  }
  let mut best = cell
  // A key can press a spot while the pointer is elsewhere.
  if far(cell) < hex_w * hex_w {
    for other in @sim.neighbors(cell) {
      if far(other) < far(best) {
        best = other
      }
    }
  }
  "cell_\{best}"
}

///|
/// What floats over a figure: hit points, focus, stars and items.
priv struct Badge {
  hp : Double
  /// Share of the bar that is shield, after the hit points.
  shield : Double
  focus : Double
  stars : Int32
  items : Array[Int32]
  ours : Bool
}

///|
fn badge_width(kind : Int32) -> Double {
  if kind >= @sim.goblin_king {
    110.0
  } else {
    58.0
  }
}

///|
fn draw_badge(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  badge : Badge,
  wide~ : Double = 58.0,
) -> Unit {
  let left = (x - wide / 2.0).round()
  let y = y.round()
  canvas.rect(left - 2.0, y - 2.0, wide + 4.0, 12.0, 0x1d110a)
  canvas.rect(left, y, wide, 5.0, 0x4d3a2c)
  let hp = badge.hp.max(0.0).min(1.0)
  canvas.rect(
    left,
    y,
    wide * hp,
    5.0,
    if badge.ours {
      0x7ddc5c
    } else {
      0xf0705a
    },
  )
  if badge.shield > 0.0 {
    let from = (wide * hp).min(wide * 0.75)
    canvas.rect(
      left + from,
      y,
      (wide * badge.shield).min(wide - from),
      5.0,
      0xffffff,
      alpha=0.9,
    )
  }
  canvas.rect(left, y + 6.0, wide, 2.0, 0x33404f)
  canvas.rect(left, y + 6.0, wide * badge.focus.min(1.0), 2.0, 0x7cc8ff)
  if badge.stars > 1 {
    stars(canvas, x, y - 8.0, badge.stars, radius=6.0)
  }
  for i, item in badge.items {
    icon(
      canvas,
      item,
      x - badge.items.length().to_double() * 8.5 + i.to_double() * 17.0,
      y + 10.0,
      17.0,
    )
  }
}

///|
/// The bar along the top: where the party is and what it has.
fn draw_top(canvas : @kit.Canvas, run : @sim.Run) -> Unit {
  plank(canvas, 0.0, -4.0, screen_w, 46.0)
  icon(canvas, stairs_icon, 14.0, 8.0, 24.0, tint=straw)
  let step = if run.at < 0 { 0 } else { run.nodes[run.at].row + 1 }
  canvas.text(
    46.0,
    12.0,
    "第\{run.floor + 1}階 \{@sim.floor_names[run.floor]}  \{step}/\{@sim.depth}",
    color=cream,
  )
  canvas.text(
    320.0,
    12.0,
    "難易度 \{@sim.difficulty_names[run.difficulty]}",
    color=straw,
  )
  let purse = (x : Double, index : Int32, text : String, tint : Int32) => {
    icon(canvas, index, x, 5.0, 30.0, tint~)
    canvas.text(x + 36.0, 12.0, text, color=cream)
  }
  let white = 0xffffff
  purse(640.0, fate_icon, "命運 \{run.fate}", white)
  purse(790.0, gold_icon, "金 \{run.gold}", white)
  purse(
    910.0,
    die_icon,
    "ひらめき \{run.inspiration}/\{run.most_inspiration()}",
    honey,
  )
  canvas.area("about_fate", 636.0, 0.0, 140.0, 42.0) |> ignore
  canvas.area("about_gold", 786.0, 0.0, 112.0, 42.0) |> ignore
  canvas.area("about_inspiration", 906.0, 0.0, 176.0, 42.0) |> ignore
  knob(canvas, "leave_run", 1160.0, 6.0, 108.0, 30.0, "表紙へ")
}

///|
/// Explanations for the bar, drawn last.
fn explain_top(canvas : @kit.Canvas, run : @sim.Run, hover : String) -> Unit {
  match hover {
    "about_fate" =>
      slip(
        canvas, 620.0, 50.0, "命運", "戦いに負けると減り、0になると旅が終わります。残った敵が多いほど大きく減ります。",
      )
    "about_gold" =>
      slip(
        canvas,
        770.0,
        50.0,
        "金",
        "戦いのたびに5金と、持ち金10につき1金の利子が入ります。次の利子は\{run.interest()}金です。",
      )
    "about_inspiration" =>
      slip(
        canvas, 880.0, 50.0, "ひらめき", "戦いの間に使うと、味方全員の次の攻撃が有利になります。出来事の判定にも使えます。どちらもd20を2回振り、良い方を取ります。",
      )
    _ => ()
  }
}

///|
/// Traits present in a party with the number of different heroes of each,
/// active ones first.
fn trait_rows(counts : Array[Int32]) -> Array[(@sim.Trait, Int32)] {
  let rows : Array[(@sim.Trait, Int32)] = []
  for i, count in counts {
    if count > 0 {
      rows.push((@sim.traits[i], count))
    }
  }
  rows.sort_by((a, b) => {
    let level = b.0.level(b.1) - a.0.level(a.1)
    if level != 0 {
      level
    } else if b.1 != a.1 {
      b.1 - a.1
    } else {
      a.0.index() - b.0.index()
    }
  })
  rows
}

///|
let trait_row_h : Double = 34.0

///|
/// Rows the panel has room for.
let trait_rows_shown : Int32 = 9

///|
/// The traits of a side, down the left edge.
fn draw_traits(canvas : @kit.Canvas, counts : Array[Int32]) -> Unit {
  let rows = trait_rows(counts)
  page(canvas, 8.0, 50.0, 192.0, 340.0)
  canvas.text(22.0, 60.0, "特性", color=berry)
  if rows.is_empty() {
    canvas.paragraph(
      22.0,
      86.0,
      164.0,
      "同じ種族や職業の英雄を盤に並べると、強くなります。",
      color=twig,
    )
    |> ignore
    return
  }
  for i, row in rows {
    if i >= trait_rows_shown {
      break
    }
    let (kind, count) = row
    let level = kind.level(count)
    let steps = kind.steps()
    let y = 80.0 + i.to_double() * trait_row_h
    canvas.rect(
      16.0,
      y,
      176.0,
      trait_row_h - 4.0,
      if level > 0 {
        0xf0cf7c
      } else {
        paper_shade
      },
    )
    canvas.polygon(
      [
        (34.0, y),
        (48.0, y + 7.0),
        (48.0, y + 23.0),
        (34.0, y + 30.0),
        (20.0, y + 23.0),
        (20.0, y + 7.0),
      ],
      match level {
        0 => 0xa8967c
        1 => 0xb5722c
        _ => berry
      },
    )
    icon(canvas, trait_icon(kind), 23.0, y + 4.0, 22.0)
    canvas.text(
      54.0,
      y + 7.0,
      kind.name(),
      color=if level > 0 { bark } else { twig },
    )
    let goal = steps
      .iter()
      .find_first(step => step > count)
      .unwrap_or(steps[steps.length() - 1])
    canvas.text(
      186.0,
      y + 7.0,
      "\{count}/\{goal}",
      align=Right,
      color=if level > 0 { berry } else { twig },
    )
    canvas.area("trait_\{kind.index()}", 16.0, y, 176.0, trait_row_h - 4.0)
    |> ignore
  }
}

///|
/// The relics, under the traits.
fn draw_relics(canvas : @kit.Canvas, run : @sim.Run) -> Unit {
  page(canvas, 8.0, 398.0, 192.0, 174.0)
  canvas.text(22.0, 408.0, "遺物", color=berry)
  if run.relics.is_empty() {
    canvas.text(22.0, 432.0, "まだありません", color=twig)
  }
  for i, relic in run.relics {
    if i >= 15 {
      break
    }
    let x = 16.0 + (i % 5).to_double() * 35.0
    let y = 430.0 + (i / 5).to_double() * 44.0
    icon(canvas, relic_icon(relic), x, y, 34.0)
    canvas.area("relic_\{relic}", x, y, 35.0, 40.0) |> ignore
  }
}

///|
/// What a trait does at each of its levels, and who has it.
fn trait_text(kind : @sim.Trait) -> String {
  let steps = kind.steps()
  let members = @sim.roster
    .iter()
    .take(@sim.hero_count)
    .filter(one => one.traits.contains(kind))
    .map(one => one.name)
    .collect()
  "\{steps[0]}人: \{kind.effect(1)}\n\{steps[1]}人: \{kind.effect(2)}\n\{members.join("、")}"
}

///|
/// Explanations of traits, relics and items under the pointer.
fn explain_things(canvas : @kit.Canvas, run : @sim.Run, hover : String) -> Unit {
  let (x, y) = canvas.pointer()
  let (x, y) = (x + 18.0, y + 14.0)
  if @kit.spot_numbers(hover, "trait_") is [index] {
    let kind = @sim.traits[index]
    slip(canvas, 210.0, y - 20.0, kind.name(), trait_text(kind), width=360.0)
  } else if @kit.spot_numbers(hover, "relic_") is [relic] {
    let relic = @sim.relics[relic]
    slip(canvas, x, y, relic.name, relic.text)
  } else if @kit.spot_numbers(hover, "bag_") is [index] &&
    index < run.bag.length() {
    let item = @sim.items[run.bag[index]]
    slip(canvas, x - 300.0, y, item.name, item_text(run.bag[index]))
  }
  explain_top(canvas, run, hover)
}

///|
/// What holding an item does. A magic item keeps the effects of its two runes.
fn item_effect(item : Int32) -> String {
  let text = @sim.items[item].text
  guard @sim.parts(item) is Some((a, b)) else { return text }
  let first = @sim.items[a].text
  let runes = if a == b {
    "\{first}が2つ"
  } else {
    "\{first}、\{@sim.items[b].text}"
  }
  "\{text}\nルーンの分: \{runes}"
}

///|
fn item_text(item : Int32) -> String {
  if item < @sim.rune_count {
    "\{item_effect(item)}\nもう1つのルーンと合わせると、魔法の品になります。"
  } else {
    item_effect(item)
  }
}
