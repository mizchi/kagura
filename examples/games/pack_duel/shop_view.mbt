///|
fn PackDuel::draw_shop(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  let run = self.run
  let rival = run.rival()
  let held = match self.held {
    Some(held) => run.held(held.source)
    None => None
  }
  canvas.panel(8.0, 40.0, 304.0, 338.0)
  canvas.panel(320.0, 40.0, 320.0, 338.0)
  canvas.panel(648.0, 40.0, 304.0, 338.0)
  canvas.text(20.0, 47.0, "あなたの袋")
  canvas.text(
    300.0,
    47.0,
    "体力 \{run.max_hp()}",
    align=Right,
    color=@kit.good,
  )
  self.draw_my_pack(canvas, held)
  self.draw_rival(canvas, rival)
  self.draw_outlook(canvas)
  self.draw_explanation(canvas, held)
  self.draw_shelf(canvas, held)
  for index, offer in run.offers {
    self.draw_offer(canvas, index, offer)
  }
  self.draw_shop_buttons(canvas)
  self.fx.draw(canvas)
  // The tool follows the pointer until it is over the pack.
  if held is Some(piece) && self.preview is None {
    let (x, y) = canvas.pointer()
    if x >= 0.0 {
      canvas.tile(
        kind_icon(piece.kind),
        x - 8.0,
        y - 8.0,
        kind_color(piece.kind),
        alpha=0.9,
      )
    }
  }
}

///|
fn PackDuel::draw_my_pack(
  self : PackDuel,
  canvas : @kit.Canvas,
  held : @sim.Piece?,
) -> Unit {
  let run = self.run
  draw_cloth(canvas, run.bag, my_bag_x)
  let mut hovered = -1
  for y in 0..<run.bag.rows {
    for x in 0..<run.bag.columns {
      let (left, top) = cell_origin(x, y, my_bag_x)
      if canvas.area("cell_\{x}_\{y}", left, top, cell, cell) &&
        run.bag.at(x, y) is Some(piece) {
        hovered = piece.id
      }
    }
  }
  let rates = run.bag.rates()
  match (held, self.preview) {
    (Some(piece), Some({ attempt, .. })) => {
      let refused = attempt.outcome is Refused(_)
      draw_pack(canvas, attempt.bag, {
        bag_x: my_bag_x,
        focus: attempt.id,
        before: if refused {
          None
        } else {
          Some(run.bag)
        },
        faded: if refused {
          piece.id
        } else {
          -1
        },
        fighter: None,
      })
      self.draw_target(canvas, piece, attempt)
      draw_rates(canvas, 20.0, 306.0, rates, attempt.bag.rates())
    }
    (Some(piece), None) => {
      draw_pack(canvas, run.bag, {
        bag_x: my_bag_x,
        focus: -1,
        before: None,
        faded: piece.id,
        fighter: None,
      })
      self.draw_partners(canvas, piece)
      draw_rates(canvas, 20.0, 306.0, rates, rates)
    }
    (None, _) => {
      draw_pack(canvas, run.bag, {
        bag_x: my_bag_x,
        focus: hovered,
        before: None,
        faded: -1,
        fighter: None,
      })
      draw_rates(canvas, 20.0, 306.0, rates, rates)
    }
  }
  let free = run.bag.free_cells()
  canvas.text(
    20.0,
    330.0,
    if free == 0 {
      "空きマスなし"
    } else {
      "空き \{free}マス"
    },
    color=@kit.dim,
  )
  let charms = run.bag.pieces.fold(init=0, (sum, piece) => {
    if piece.kind == Charm {
      sum + piece.value()
    } else {
      sum
    }
  })
  canvas.text(
    300.0,
    330.0,
    "構え \{@sim.base_braces + charms}回",
    align=Right,
    color=@kit.dim,
  )
  let back = run.bag.pieces.fold(init=0, (sum, piece) => {
    if piece.kind == Mail {
      sum + piece.value()
    } else {
      sum
    }
  })
  if back > 0 {
    canvas.text(
      20.0,
      352.0,
      "受けるダメージ 1回ごとに -\{back}",
      color=@kit.dim,
    )
  }
}

///|
/// Outline the tools the one in hand would work with.
fn PackDuel::draw_partners(
  self : PackDuel,
  canvas : @kit.Canvas,
  held : @sim.Piece,
) -> Unit {
  for piece in self.run.bag.pieces {
    if piece.id == held.id {
      continue
    }
    let color = match
      (held.kind.helps(piece.kind), piece.kind.helps(held.kind)) {
      (Some(effect), _) | (_, Some(effect)) => effect_color(effect)
      _ => if self.run.can_join(held, piece) { @kit.gold } else { continue }
    }
    let shade = if canvas.tick / 14 % 2 == 0 {
      color
    } else {
      @kit.lighten(color, 0.5)
    }
    for at in piece.cells() {
      let (x, y) = cell_origin(at.0, at.1, my_bag_x)
      canvas.frame(x + 2.0, y + 2.0, cell - 4.0, cell - 4.0, shade, line=3.0)
    }
  }
}

///|
/// Mark the cells the held tool would take, and say what would happen.
fn PackDuel::draw_target(
  self : PackDuel,
  canvas : @kit.Canvas,
  piece : @sim.Piece,
  attempt : @sim.Attempt,
) -> Unit {
  let (color, word) = match attempt.outcome {
    Refused(_) => (@kit.bad, "置けません")
    Put => (@kit.good, "")
    Merged(level) => (@kit.gold, "重ねて★\{level}")
    Swapped(_) => (@kit.orange, "入れ替え")
  }
  let cells = match attempt.bag.find(attempt.id) {
    Some(placed) => placed.cells()
    None =>
      match (self.held, id_cell(self.hover, "cell_")) {
        (Some(held), Some((x, y))) => {
          let (left, top) = self.corner(held, x, y)
          { ..piece, x: left, y: top, turn: held.turn, }.cells()
        }
        _ => []
      }
  }
  for at in cells {
    let (x, y) = cell_origin(at.0, at.1, my_bag_x)
    if attempt.outcome is Refused(_) {
      canvas.rect(x + 2.0, y + 2.0, cell - 4.0, cell - 4.0, color, alpha=0.35)
    }
    canvas.frame(x + 1.0, y + 1.0, cell - 2.0, cell - 2.0, color, line=3.0)
  }
  if word != "" {
    let w = @kit.text_width(word) + 12.0
    let x = 168.0 - w / 2.0
    canvas.panel(x, bag_y - 28.0, w, 22.0, fill=@kit.night, border=color)
    canvas.text(x + w / 2.0, bag_y - 25.0, word, align=Center, color~)
  }
}

///|
fn PackDuel::draw_rival(
  self : PackDuel,
  canvas : @kit.Canvas,
  rival : @sim.Rival,
) -> Unit {
  ignore(self)
  let { name, icon, color, advice, } = face(rival.id)
  canvas.tile(icon, 656.0, 41.0, color)
  canvas.text(692.0, 47.0, "次の相手 \{name}")
  canvas.text(940.0, 47.0, "体力 \{rival.hp}", align=Right, color=@kit.good)
  draw_cloth(canvas, rival.bag, foe_bag_x)
  let mut hovered = -1
  for y in 0..<@sim.max_rows {
    for x in 0..<@sim.max_columns {
      let (left, top) = cell_origin(x, y, foe_bag_x)
      if canvas.area("foe_\{x}_\{y}", left, top, cell, cell) &&
        rival.bag.at(x, y) is Some(piece) {
        hovered = piece.id
      }
    }
  }
  draw_pack(canvas, rival.bag, {
    bag_x: foe_bag_x,
    focus: hovered,
    before: None,
    faded: -1,
    fighter: None,
  })
  let rates = rival.bag.rates()
  draw_rates(canvas, 660.0, 306.0, rates, rates)
  canvas.paragraph(660.0, 330.0, 284.0, advice, color=0xffe3c4) |> ignore
}

///|
/// Who falls first, without and with braces: the question every change should
/// answer.
fn PackDuel::draw_outlook(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  let now = self.outlook
  let next = match self.preview {
    Some(preview) => preview.outlook
    None => now
  }
  canvas.text(332.0, 67.0, "相手が倒れる", color=0xc5d0ea)
  canvas.text(332.0, 87.0, "自分が倒れる", color=0xc5d0ea)
  for
    column in [
      (532.0, "構えなし", now.still, next.still),
      (630.0, "構え成功", now.braced, next.braced),
    ] {
    let (right, title, before, after) = column
    canvas.text(right, 47.0, title, align=Right, color=@kit.dim)
    // A change is green when it helps: a sooner win, a later loss.
    fn time(y : Double, before : Int32, after : Int32, sooner : Bool) {
      canvas.text(
        right,
        y,
        "\{seconds(after)}秒",
        align=Right,
        color=if before == after {
          @kit.ink
        } else if (after < before) == sooner {
          @kit.good
        } else {
          @kit.bad
        },
      )
    }

    time(67.0, before.to_win, after.to_win, true)
    time(87.0, before.to_lose, after.to_lose, false)
    let (word, color) = if after.wins() {
      ("勝てる", @kit.good)
    } else {
      ("負ける", @kit.orange)
    }
    canvas.text(right, 107.0, word, align=Right, color~)
  }
  canvas.text(332.0, 107.0, "見込み", color=0xc5d0ea)
  canvas.rect(328.0, 128.0, 304.0, 2.0, @kit.panel_border)
}

///|
/// The piece the explanation is about: in hand, under the pointer, or none.
fn PackDuel::pointed(self : PackDuel) -> (@sim.Piece, @sim.Bag)? {
  let run = self.run
  if id_cell(self.hover, "cell_") is Some((x, y)) {
    if run.bag.at(x, y) is Some(piece) {
      return Some((piece, run.bag))
    }
  } else if id_cell(self.hover, "foe_") is Some((x, y)) {
    let bag = run.rival().bag
    if bag.at(x, y) is Some(piece) {
      return Some((piece, bag))
    }
  } else if id_number(self.hover, "shelf_") is Some(index) {
    if run.shelf[index] is Some(piece) {
      return Some((piece, run.bag))
    }
  } else if id_number(self.hover, "offer_") is Some(index) {
    if run.held(Card(index)) is Some(piece) {
      return Some((piece, run.bag))
    }
  }
  None
}

///|
fn PackDuel::draw_explanation(
  self : PackDuel,
  canvas : @kit.Canvas,
  held : @sim.Piece?,
) -> Unit {
  match (held, self.preview) {
    (Some(piece), Some({ attempt, .. })) =>
      match attempt.bag.find(attempt.id) {
        Some(placed) => draw_piece_text(canvas, placed, attempt.bag)
        None => draw_piece_text(canvas, piece, self.run.bag)
      }
    (Some(piece), None) => draw_piece_text(canvas, piece, self.run.bag)
    (None, _) =>
      match self.pointed() {
        Some((piece, bag)) => draw_piece_text(canvas, piece, bag)
        None => self.draw_news(canvas)
      }
  }
  if held is Some(piece) {
    let w = 148.0
    if piece.kind.turns() > 1 {
      canvas.button(
        "turn",
        328.0,
        262.0,
        w,
        32.0,
        "回す [R]",
        hotkey=Char('R'),
      )
      |> ignore
    }
    canvas.button("cancel", 484.0, 262.0, w, 32.0, "戻す [Esc]") |> ignore
  }
}

///|
fn draw_piece_text(
  canvas : @kit.Canvas,
  piece : @sim.Piece,
  bag : @sim.Bag,
) -> Unit {
  let color = kind_color(piece.kind)
  canvas.tile(kind_icon(piece.kind), 332.0, 134.0, color)
  let stars = if piece.level > 1 { " ★\{piece.level}" } else { "" }
  canvas.text(372.0, 142.0, kind_name(piece.kind) + stars, color~)
  let links = bag.links()
  let mut y = 170.0
  let used = piece.kind.spec().period > 0
  if used {
    canvas.text(332.0, y, power_line(piece, piece.power(links)))
    y += 22.0
  }
  y += canvas.paragraph(
    332.0,
    y,
    298.0,
    trait_line(piece.kind, piece.level),
    color=0xc5d0ea,
  )
  y += 4.0
  // What this pack does to it, or it to this pack.
  let help : Array[String] = []
  for link in links {
    if link.to == piece.id && bag.find(link.from) is Some(from) {
      help.push("\{kind_name(from.kind)}から\{effect_text(link)}")
    }
  }
  if piece.kind == Flag && bag.find(piece.id) is Some(_) {
    help.push("隣の武器 \{bag.weapons_beside(piece)} / \{@sim.flag_needs}")
  } else if piece.kind.spec().class == Helper && bag.find(piece.id) is Some(_) {
    let given = links.filter(link => link.from == piece.id)
    help.push(
      if given.length() == 0 {
        "いまは、効く道具が隣にありません。"
      } else if given.iter().any(link => link.amount < piece.value()) {
        "\{given.length()}個に効果あり。同じ助けの2つ目は半分。"
      } else {
        "いま \{given.length()}個の道具に効いています。"
      },
    )
  }
  if help.length() > 0 && y < 246.0 {
    let lines = @kit.wrap(help.join("、"), 298.0)
    canvas.text(332.0, y, lines[0], color=@kit.good)
  }
}

///|
/// With nothing pointed at: what is new, then how the arrows read.
fn PackDuel::draw_news(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  let mut y = 136.0
  let rule = rule_news(self.run.round)
  let news = self.run.news()
  if rule == "" && news.length() == 0 {
    canvas.text(
      332.0,
      y,
      "道具にさわると説明が出ます",
      color=@kit.dim,
    )
    y += 26.0
    for
      line in [
        "矢印は、隣の道具を強めている印です。", "右の袋の赤い道具は大技を使います。戦いの中で「構える」と止められます。",
        "この店で買った物は、同じ値段で売れます。",
      ] {
      y += canvas.paragraph(332.0, y, 298.0, line, color=0xc5d0ea) + 6.0
    }
    return
  }
  canvas.text(332.0, y, "新しくできること", color=@kit.gold)
  y += 26.0
  if rule != "" {
    y += canvas.paragraph(332.0, y, 298.0, rule) + 8.0
  }
  for kind in news {
    canvas.tile(kind_icon(kind), 332.0, y, kind_color(kind))
    y += canvas.paragraph(372.0, y, 260.0, news_line(kind)).max(32.0) + 8.0
  }
}
