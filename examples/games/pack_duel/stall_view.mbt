///|
fn PackDuel::draw_shelf(
  self : PackDuel,
  canvas : @kit.Canvas,
  held : @sim.Piece?,
) -> Unit {
  canvas.text(
    332.0,
    302.0,
    "置き場(戦いには出ません)",
    color=@kit.dim,
  )
  for index, slot in self.run.shelf {
    let x = 328.0 + index.to_double() * 50.0
    let y = 322.0
    let over = canvas.area("shelf_\{index}", x, y, 48.0, 50.0)
    canvas.rect(x, y, 48.0, 50.0, 0x10151f)
    canvas.frame(
      x,
      y,
      48.0,
      50.0,
      if over && held is Some(_) {
        @kit.good
      } else {
        @kit.panel_border
      },
    )
    if slot is Some(piece) {
      let alpha = if held is Some(own) && own.id == piece.id {
        0.3
      } else {
        1.0
      }
      canvas.tile(
        kind_icon(piece.kind),
        x + 8.0,
        y + 4.0,
        kind_color(piece.kind),
        alpha~,
      )
      if piece.level > 1 {
        canvas.text(x + 12.0, y + 33.0, "★\{piece.level}", color=@kit.gold)
      } else {
        draw_shape(canvas, piece.kind, x + 24.0, y + 42.0)
      }
    }
  }
  let refund = match (self.held, held) {
    (Some({ source: Own(_), .. }), Some(piece)) => piece.refund()
    _ => 0
  }
  canvas.button(
    "sell",
    580.0,
    322.0,
    54.0,
    50.0,
    if refund > 0 {
      "売る\n+\{refund}"
    } else {
      "売る"
    },
    enabled=refund > 0,
    hotkey=Char('X'),
    color=0x7a6426,
  )
  |> ignore
}

///|
/// Tiny outline of the cells a tool takes, lying down, centered on (x, y).
fn draw_shape(
  canvas : @kit.Canvas,
  kind : @sim.Kind,
  x : Double,
  y : Double,
) -> Unit {
  let cells = kind.cells(if kind == Axe { 0 } else { 1 })
  let w = cells.fold(init=0, (most, at) => most.max(at.0)) + 1
  let h = cells.fold(init=0, (most, at) => most.max(at.1)) + 1
  for at in cells {
    canvas.rect(
      x - w.to_double() * 4.0 + at.0.to_double() * 8.0,
      y - h.to_double() * 4.0 + at.1.to_double() * 8.0,
      7.0,
      7.0,
      0x8d99b5,
    )
  }
}

///|
fn PackDuel::draw_offer(
  self : PackDuel,
  canvas : @kit.Canvas,
  index : Int32,
  offer : @sim.Offer,
) -> Unit {
  let (x, y) = (8.0 + index.to_double() * 129.0, 384.0)
  let price = offer.kind.spec().price
  let payable = price <= self.run.gold
  canvas.button(
    "offer_\{index}",
    x,
    y,
    125.0,
    96.0,
    "",
    enabled=!offer.sold,
    selected=self.held is Some({ source: Card(held), .. }) && held == index,
    hotkey=Char("12345"[index].unsafe_to_char()),
    color=@kit.mix(kind_color(offer.kind), 0x1c2740, 0.8),
  )
  |> ignore
  if offer.sold {
    canvas.text(
      x + 62.0,
      y + 40.0,
      "売り切れ",
      align=Center,
      color=@kit.dim,
    )
    return
  }
  let alpha = if payable { 1.0 } else { 0.45 }
  canvas.tile(
    kind_icon(offer.kind),
    x + 7.0,
    y + 7.0,
    kind_color(offer.kind),
    alpha~,
  )
  canvas.text(x + 46.0, y + 8.0, kind_name(offer.kind), alpha~)
  canvas.tile((41, 4), x + 46.0, y + 27.0, @kit.gold, size=1.0, alpha~)
  canvas.text(
    x + 66.0,
    y + 27.0,
    price.to_string(),
    color=if payable { @kit.gold } else { @kit.bad },
  )
  canvas.text(x + 8.0, y + 50.0, offer_line(offer.kind), color=0xc5d0ea, alpha~)
  draw_shape(canvas, offer.kind, x + 24.0, y + 80.0)
  let tag = if self.run.news().contains(offer.kind) {
    "新しい"
  } else if offer.partner {
    "相性あり"
  } else {
    ""
  }
  canvas.text(x + 118.0, y + 73.0, tag, align=Right, color=@kit.good)
}

///|
fn PackDuel::draw_shop_buttons(self : PackDuel, canvas : @kit.Canvas) -> Unit {
  let run = self.run
  let cost = run.reroll_cost()
  canvas.button(
    "reroll",
    656.0,
    384.0,
    144.0,
    42.0,
    if cost == 0 {
      "引き直す [Q]\n1回無料"
    } else {
      "引き直す [Q]\n\{cost} ゴールド"
    },
    hotkey=Char('Q'),
  )
  |> ignore
  canvas.button(
    "widen",
    808.0,
    384.0,
    144.0,
    42.0,
    match run.widen_cost() {
      None => "袋は最大です"
      Some(_) if run.round < @sim.widen_since =>
        "袋を広げる\n2戦目から"
      Some(cost) => "袋を広げる [E]\n\{cost} ゴールド"
    },
    enabled=run.widen_cost() is Some(_) && run.round >= @sim.widen_since,
    hotkey=Char('E'),
  )
  |> ignore
  canvas.button(
    "fight",
    656.0,
    434.0,
    296.0,
    44.0,
    "戦う [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}
