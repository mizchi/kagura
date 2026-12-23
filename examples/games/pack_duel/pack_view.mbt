///|
let cell : Double = 56.0

///|
let my_bag_x : Double = 20.0

///|
let foe_bag_x : Double = 660.0

///|
let bag_y : Double = 74.0

///|
fn cell_origin(x : Int32, y : Int32, bag_x : Double) -> (Double, Double) {
  (bag_x + x.to_double() * cell, bag_y + y.to_double() * cell)
}

///|
/// Middle of a tool on screen. A bent one is marked on its corner cell.
fn piece_center(piece : @sim.Piece, bag_x : Double) -> (Double, Double) {
  let cells = piece.cells()
  let cells = if piece.kind == Axe { [cells[0]] } else { cells }
  let count = cells.length().to_double()
  let (sx, sy) = cells.fold(init=(0.0, 0.0), (sum, at) => {
    (sum.0 + at.0.to_double(), sum.1 + at.1.to_double())
  })
  let (x, y) = (sx / count + 0.5, sy / count + 0.5)
  (bag_x + x * cell, bag_y + y * cell)
}

///|
/// The number a tool wears: what one use does, or what it adds.
fn badge(piece : @sim.Piece, power : @sim.Power) -> String {
  let value = piece.value()
  match piece.kind {
    Whetstone | Plate | Flag | Charm => "+\{value}"
    Hourglass => "\{value}%"
    Vial | Cauldron => "毒\{value}"
    Spikes => value.to_string()
    Mail => "-\{value}"
    Chain => "停止"
    _ => (power.damage + power.shield + power.heal).to_string()
  }
}

///|
/// How a pack is shown. `focus` is the piece whose links are spelled out.
priv struct PackLook {
  bag_x : Double
  focus : Int32
  /// The pack before the change being considered, to mark what would improve.
  before : @sim.Bag?
  /// Piece left faint because it is in hand.
  faded : Int32
  fighter : @sim.Fighter?
}

///|
fn draw_pack(canvas : @kit.Canvas, bag : @sim.Bag, look : PackLook) -> Unit {
  let links = bag.links()
  for piece in bag.pieces {
    draw_piece_back(canvas, piece, look)
  }
  for link in links {
    draw_link_line(canvas, bag, link, look)
  }
  let old_links = match look.before {
    Some(before) => before.links()
    None => []
  }
  for piece in bag.pieces {
    let power = piece.power(links)
    let better = match look.before {
      Some(before) =>
        match before.find(piece.id) {
          Some(old) => old.power(old_links) != power
          None => false
        }
      None => false
    }
    draw_piece_front(canvas, piece, power, better, look)
  }
  for link in links {
    if link.from == look.focus || link.to == look.focus {
      draw_link_label(canvas, bag, link, look)
    }
  }
}

///|
fn draw_piece_back(
  canvas : @kit.Canvas,
  piece : @sim.Piece,
  look : PackLook,
) -> Unit {
  let color = kind_color(piece.kind)
  let alpha = if piece.id == look.faded { 0.3 } else { 1.0 }
  let cells = piece.cells()
  let fill = @kit.mix(color, 0x1a2133, 0.68)
  for at in cells {
    let (x, y) = cell_origin(at.0, at.1, look.bag_x)
    // Neighboring cells of one tool run together; its outside edge is lit.
    let (left, right, top, bottom) = insets(cells, at, 3.0)
    canvas.rect(
      x + left,
      y + top,
      cell - left - right,
      cell - top - bottom,
      fill,
      alpha~,
    )
    let edge = if piece.kind.mighty() {
      @kit.bad
    } else {
      @kit.mix(color, 0x1a2133, 0.25)
    }
    if left > 0.0 {
      canvas.rect(x + 3.0, y + top, 2.0, cell - top - bottom, edge, alpha~)
    }
    if right > 0.0 {
      canvas.rect(
        x + cell - 5.0,
        y + top,
        2.0,
        cell - top - bottom,
        edge,
        alpha~,
      )
    }
    if top > 0.0 {
      canvas.rect(x + left, y + 3.0, cell - left - right, 2.0, edge, alpha~)
    }
    if bottom > 0.0 {
      canvas.rect(
        x + left,
        y + cell - 5.0,
        cell - left - right,
        2.0,
        edge,
        alpha~,
      )
    }
  }
  if look.fighter is Some(fighter) {
    draw_charge(canvas, piece, fighter, look)
  }
}

///|
/// Fill a tool from the bottom as its next use comes closer.
fn draw_charge(
  canvas : @kit.Canvas,
  piece : @sim.Piece,
  fighter : @sim.Fighter,
  look : PackLook,
) -> Unit {
  guard fighter.slots.iter().find_first(slot => slot.piece.id == piece.id)
    is Some(slot) &&
    slot.power.period > 0 else {
    return
  }
  let cells = piece.cells()
  let top = cells.fold(init=9, (least, at) => least.min(at.1))
  let low = cells.fold(init=0, (most, at) => most.max(at.1)) + 1
  let (_, y0) = cell_origin(0, top, look.bag_x)
  let height = (low - top).to_double() * cell
  let share = slot.progress.to_double() / slot.power.period.to_double()
  let level = y0 + height * (1.0 - share)
  let color = kind_color(piece.kind)
  // The moment of use.
  let glow = if slot.uses > 0 && slot.progress < 7 && fighter.stopped == 0 {
    0.5 * (1.0 - slot.progress.to_double() / 7.0)
  } else {
    0.0
  }
  for at in cells {
    let (x, y) = cell_origin(at.0, at.1, look.bag_x)
    let (left, right, top, bottom) = insets(cells, at, 5.0)
    let (x0, w) = (x + left, cell - left - right)
    let from = level.max(y + top)
    let end = y + cell - bottom
    canvas.rect(x0, from, w, (end - from).max(0.0), color, alpha=0.3)
    canvas.rect(x0, y + top, w, end - y - top, 0xffffff, alpha=glow)
  }
}

///|
/// Gap to leave on each side of a cell: none toward the rest of the tool.
fn insets(
  cells : Array[(Int32, Int32)],
  at : (Int32, Int32),
  gap : Double,
) -> (Double, Double, Double, Double) {
  let side = (dx : Int32, dy : Int32) => {
    if cells.contains((at.0 + dx, at.1 + dy)) {
      0.0
    } else {
      gap
    }
  }
  (side(-1, 0), side(1, 0), side(0, -1), side(0, 1))
}

///|
fn draw_piece_front(
  canvas : @kit.Canvas,
  piece : @sim.Piece,
  power : @sim.Power,
  better : Bool,
  look : PackLook,
) -> Unit {
  let alpha = if piece.id == look.faded { 0.3 } else { 1.0 }
  let (x, y) = piece_center(piece, look.bag_x)
  let size = match piece.cells().length() {
    1 | 3 => 2.0
    2 => 3.0
    _ => 4.0
  }
  let half = 8.0 * size
  let color = kind_color(piece.kind)
  canvas.tile(
    kind_icon(piece.kind),
    x - half,
    y - half - 3.0,
    color,
    size~,
    alpha~,
  )
  if piece.level > 1 {
    let (left, top) = cell_origin(
      piece.cells()[0].0,
      piece.cells()[0].1,
      look.bag_x,
    )
    let width = piece.level.to_double() * 11.0 + 3.0
    canvas.rect(
      left + 5.0,
      top + 5.0,
      width,
      13.0,
      @kit.night,
      alpha=0.75 * alpha,
    )
    for i in 0..<piece.level {
      draw_star(canvas, left + 12.0 + i.to_double() * 11.0, top + 11.5, alpha)
    }
  }
  let text = badge(piece, power)
  let width = @kit.text_width(text)
  let (bx, by) = badge_corner(piece, look.bag_x)
  canvas.rect(
    bx - width - 3.0,
    by - 17.0,
    width + 4.0,
    17.0,
    @kit.night,
    alpha=0.75 * alpha,
  )
  canvas.text(
    bx - 1.0,
    by - 17.0,
    text,
    align=Right,
    color=if better { @kit.good } else { @kit.ink },
    alpha~,
  )
}

///|
fn draw_star(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  alpha : Double,
) -> Unit {
  let points : Array[(Double, Double)] = []
  for i in 0..<10 {
    let angle = (i.to_double() - 2.5) * 3.14159265 / 5.0
    let reach = if i % 2 == 0 { 6.0 } else { 2.6 }
    points.push((x + @math.cos(angle) * reach, y + @math.sin(angle) * reach))
  }
  // Fans from the middle, since the outline is not convex.
  for i in 0..<10 {
    canvas.polygon([(x, y), points[i], points[(i + 1) % 10]], @kit.gold, alpha~)
  }
}

///|
/// Bottom right of the last cell of a tool, reading order.
fn badge_corner(piece : @sim.Piece, bag_x : Double) -> (Double, Double) {
  let mut last = piece.cells()[0]
  for at in piece.cells() {
    if at.1 > last.1 || (at.1 == last.1 && at.0 > last.0) {
      last = at
    }
  }
  let (x, y) = cell_origin(last.0, last.1, bag_x)
  (x + cell - 6.0, y + cell - 6.0)
}

///|
/// Middle of the edge two linked tools share, and the way toward the helped one.
fn shared_edge(
  from : @sim.Piece,
  to : @sim.Piece,
  bag_x : Double,
) -> (Double, Double, Double, Double) {
  let theirs = to.cells()
  for a in from.cells() {
    for side in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
      if theirs.contains((a.0 + side.0, a.1 + side.1)) {
        let (dx, dy) = (side.0.to_double(), side.1.to_double())
        let (x, y) = cell_origin(a.0, a.1, bag_x)
        return (
          x + cell / 2.0 + dx * cell / 2.0,
          y + cell / 2.0 + dy * cell / 2.0,
          dx,
          dy,
        )
      }
    }
  }
  (0.0, 0.0, 0.0, 0.0)
}

///|
/// A plug across the shared edge, pointing at the tool that gets the help.
fn draw_link_line(
  canvas : @kit.Canvas,
  bag : @sim.Bag,
  link : @sim.Link,
  look : PackLook,
) -> Unit {
  guard bag.find(link.from) is Some(from) && bag.find(link.to) is Some(to) else {
    return
  }
  let color = effect_color(link.effect)
  let (x, y, dx, dy) = shared_edge(from, to, look.bag_x)
  let near = if link.from == look.focus || link.to == look.focus {
    let pulse = (canvas.tick / 8 % 2).to_double()
    8.0 + pulse * 2.0
  } else {
    6.0
  }
  canvas.line(
    x - dx * 13.0,
    y - dy * 13.0,
    x + dx * 4.0,
    y + dy * 4.0,
    color,
    width=near,
  )
  canvas.polygon(
    [
      (x + dx * 16.0, y + dy * 16.0),
      (x + dx * 3.0 - dy * (near + 3.0), y + dy * 3.0 + dx * (near + 3.0)),
      (x + dx * 3.0 + dy * (near + 3.0), y + dy * 3.0 - dx * (near + 3.0)),
    ],
    color,
  )
}

///|
fn draw_link_label(
  canvas : @kit.Canvas,
  bag : @sim.Bag,
  link : @sim.Link,
  look : PackLook,
) -> Unit {
  guard bag.find(link.from) is Some(from) && bag.find(link.to) is Some(to) else {
    return
  }
  let (x, y, _, _) = shared_edge(from, to, look.bag_x)
  let text = effect_text(link)
  let width = @kit.text_width(text) + 8.0
  canvas.panel(
    x - width / 2.0,
    y - 11.0,
    width,
    22.0,
    fill=@kit.night,
    border=effect_color(link.effect),
  )
  canvas.text(x, y - 8.0, text, align=Center, color=effect_color(link.effect))
}

///|
/// The cloth under a pack: open cells, and the ones still sewn shut.
fn draw_cloth(canvas : @kit.Canvas, bag : @sim.Bag, bag_x : Double) -> Unit {
  let leather = 0x5a4632
  canvas.rect(
    bag_x - 8.0,
    bag_y - 6.0,
    @sim.max_columns.to_double() * cell + 16.0,
    @sim.max_rows.to_double() * cell + 12.0,
    0x2b231c,
  )
  for y in 0..<@sim.max_rows {
    for x in 0..<@sim.max_columns {
      let (left, top) = cell_origin(x, y, bag_x)
      if x < bag.columns && y < bag.rows {
        canvas.rect(left + 1.0, top + 1.0, cell - 2.0, cell - 2.0, leather)
        canvas.rect(left + 3.0, top + 3.0, cell - 6.0, cell - 6.0, 0x413326)
      }
    }
  }
  canvas.frame(
    bag_x - 5.0,
    bag_y - 5.0,
    bag.columns.to_double() * cell + 10.0,
    bag.rows.to_double() * cell + 10.0,
    0xa8845a,
    line=4.0,
  )
}

///|
/// Attack, shield and healing per second, with what a change would make them.
fn draw_rates(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  rates : @sim.Rates,
  next : @sim.Rates,
) -> Unit {
  let rows = [
    ((34, 7), 0xffb48a, rates.attack, next.attack),
    ((41, 3), 0x8ec9ff, rates.shield, next.shield),
    ((39, 10), 0x8fe39a, rates.heal, next.heal),
  ]
  for i, row in rows {
    let left = x + i.to_double() * 82.0
    let (icon, color, now, then) = row
    canvas.tile(icon, left, y, color, size=1.0)
    canvas.text(
      left + 20.0,
      y,
      tenths(then),
      color=if then > now {
        @kit.good
      } else if then < now {
        @kit.bad
      } else {
        @kit.ink
      },
    )
  }
  canvas.text(x + 280.0, y, "/秒", align=Right, color=@kit.dim)
}
