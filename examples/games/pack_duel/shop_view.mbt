///|
fn PackDuel::draw_shop(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  let run = self.run
  let held = self.held_piece()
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
  draw_rival(canvas, run.rival())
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
  let bag = self.run.bag
  draw_cloth(canvas, bag, my_board)
  let pointed = bag_areas(canvas, bag, my_board, "cell_")
  let look = plain(my_board)
  let mut shown = bag
  match (held, self.preview) {
    (Some(piece), Some({ attempt, .. })) => {
      shown = attempt.bag
      draw_pack(canvas, shown, {
        ..look,
        focus: attempt.id,
        before: if attempt.outcome is Refused(_) {
          None
        } else {
          Some(bag)
        },
        faded: if attempt.outcome is Refused(_) {
          piece.id
        } else {
          -1
        },
      })
      self.draw_target(canvas, piece, attempt)
    }
    (Some(piece), None) => {
      draw_pack(canvas, bag, { ..look, faded: piece.id, })
      self.draw_partners(canvas, piece)
    }
    (None, _) => draw_pack(canvas, bag, { ..look, focus: pointed, })
  }
  draw_rates(canvas, my_board.x, 306.0, bag.rates(), shown.rates())
  draw_pack_notes(canvas, bag)
}

///|
/// What the tools and the numbers per second do not show.
fn draw_pack_notes(canvas : @kit.Canvas, bag : @sim.Bag) -> Unit {
  let free = bag.free_cells()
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
  canvas.text(
    300.0,
    330.0,
    "構え \{@sim.base_braces + bag.total(Charm)}回",
    align=Right,
    color=@kit.dim,
  )
  let armor = bag.total(Mail)
  if armor > 0 {
    canvas.text(
      20.0,
      352.0,
      "受けるダメージ 1回ごとに -\{armor}",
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
    let side = my_board.cell - 4.0
    for at in piece.cells() {
      let (x, y) = my_board.corner(at.0, at.1)
      canvas.frame(x + 2.0, y + 2.0, side, side, shade, line=3.0)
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
      match (self.held, @kit.spot_numbers(self.hover, "cell_")) {
        (Some(held), [x, y]) => {
          let (left, top) = self.corner(held, x, y)
          { ..piece, x: left, y: top, turn: held.turn, }.cells()
        }
        _ => []
      }
  }
  let cell = my_board.cell
  for at in cells {
    let (x, y) = my_board.corner(at.0, at.1)
    if attempt.outcome is Refused(_) {
      canvas.rect(x + 2.0, y + 2.0, cell - 4.0, cell - 4.0, color, alpha=0.35)
    }
    canvas.frame(x + 1.0, y + 1.0, cell - 2.0, cell - 2.0, color, line=3.0)
  }
  if word != "" {
    let w = @kit.text_width(word) + 12.0
    let (x, y) = (168.0 - w / 2.0, my_board.y - 28.0)
    canvas.panel(x, y, w, 22.0, fill=@kit.night, border=color)
    canvas.text(x + w / 2.0, y + 3.0, word, align=Center, color~)
  }
}

///|
fn draw_rival(canvas : @kit.Canvas, rival : @sim.Rival) -> Unit {
  let { name, icon, color, advice, } = face(rival.id)
  canvas.tile(icon, 656.0, 41.0, color)
  canvas.text(692.0, 47.0, "次の相手 \{name}")
  canvas.text(940.0, 47.0, "体力 \{rival.hp}", align=Right, color=@kit.good)
  draw_cloth(canvas, rival.bag, foe_board)
  let focus = bag_areas(canvas, rival.bag, foe_board, "foe_")
  draw_pack(canvas, rival.bag, { ..plain(foe_board), focus, })
  let rates = rival.bag.rates()
  draw_rates(canvas, foe_board.x, 306.0, rates, rates)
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
/// The piece under the pointer and the pack it is looked at in.
fn PackDuel::pointed(self : PackDuel) -> (@sim.Piece, @sim.Bag)? {
  let run = self.run
  let numbers = (prefix : String) => @kit.spot_numbers(self.hover, prefix)
  let foes = run.rival().bag
  let (piece, bag) = if numbers("cell_") is [x, y] {
    (run.bag.at(x, y), run.bag)
  } else if numbers("foe_") is [x, y] {
    (foes.at(x, y), foes)
  } else if numbers("shelf_") is [index] {
    (run.shelf[index], run.bag)
  } else if numbers("offer_") is [index] {
    (run.held(Card(index)), run.bag)
  } else {
    (None, run.bag)
  }
  piece.map(piece => (piece, bag))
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
  if held is Some({ kind, .. }) {
    let w = 148.0
    if kind.turns() > 1 {
      canvas.button(
        "turn",
        328.0,
        262.0,
        w,
        32.0,
        "回す [R]",
        hotkey=Char('R'),
      )
    }
    canvas.button("cancel", 484.0, 262.0, w, 32.0, "戻す [Esc]")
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
  if piece.kind.spec().period > 0 {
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
  let help = help_texts(piece, bag, links)
  if help.length() > 0 && y < 246.0 {
    let lines = @kit.wrap(help.join("、"), 298.0)
    canvas.text(332.0, y, lines[0], color=@kit.good)
  }
}

///|
/// What this pack does to a tool, or the tool to this pack.
fn help_texts(
  piece : @sim.Piece,
  bag : @sim.Bag,
  links : Array[@sim.Link],
) -> Array[String] {
  let help : Array[String] = []
  for link in links {
    if link.to == piece.id && bag.find(link.from) is Some(from) {
      help.push("\{kind_name(from.kind)}から\{effect_text(link)}")
    }
  }
  if piece.kind.spec().class != Helper || bag.find(piece.id) is None {
    return help
  }
  let given = links.filter(link => link.from == piece.id)
  help.push(
    if piece.kind == Flag {
      "隣の武器 \{bag.weapons_beside(piece)} / \{@sim.flag_needs}"
    } else if given.is_empty() {
      "いまは、効く道具が隣にありません。"
    } else if given.iter().any(link => link.amount < piece.value()) {
      "\{given.length()}個に効果あり。同じ助けの2つ目は半分。"
    } else {
      "いま \{given.length()}個の道具に効いています。"
    },
  )
  help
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
