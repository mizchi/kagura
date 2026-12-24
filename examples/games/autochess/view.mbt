///|
let our_ground : Int32 = 0x2f5646

///|
let their_ground : Int32 = 0x5a4038

///|
impl @kit.Game for Autochess with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night)
  self.fx.shaken(canvas, () => {
    self.draw_ground(canvas)
    match self.campaign.battle {
      Some(battle) => self.draw_battle(canvas, battle)
      None => self.draw_formation(canvas)
    }
  })
  self.draw_status(canvas)
  match self.campaign.battle {
    Some(battle) => self.draw_command(canvas, battle)
    None => self.draw_shopfront(canvas)
  }
  self.notice.bar(canvas, board.x, 486.0, 944.0, 46.0, hint=() => self.hint())
  self.draw_carried(canvas)
  self.fx.draw(canvas)
  match self.screen.current() {
    Title =>
      @kit.title_card(
        canvas,
        title="盤上の隊",
        goal="兵を集めて並べ、12の隊と順に戦うオートチェスです。戦いは自動で進みます。負けると隊の耐久が減り、0になる前に最後の大将を倒せば勝ちです。",
        steps=[
          {
            icon: (42, 4),
            color: @kit.gold,
            text: "下の店で兵を買い、盤の左側に置く。「戦う」を押すと、右側の敵と戦います。",
          },
          {
            icon: (28, 0),
            color: kind_color(Shield),
            text: "近くで戦う兵は前(右寄り)、弓や術の兵は後ろ(左寄り)に置きます。",
          },
          {
            icon: (40, 16),
            color: @kit.orange,
            text: "同じ兵が3体そろうと、1体の強い兵になります。",
          },
        ],
        controls="クリックかドラッグ  /  1-5 買う   Space 戦う   F 早送り   M 消音",
      )
    Over =>
      @kit.result_card(
        canvas,
        won=self.campaign.phase == Cleared,
        title=if self.campaign.phase == Cleared {
          "12の隊に勝ち抜いた"
        } else {
          "隊は力尽きた"
        },
        lines=self.review(),
      )
    Play =>
      if self.campaign.phase == Report && self.ended > report_delay {
        self.draw_report(canvas)
      } else if self.news is Some(feature) {
        draw_news(canvas, feature)
      }
  }
}

///|
fn Autochess::draw_ground(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let playing = self.screen.current() == Play
  let size = board.cell
  for cell in 0..<@sim.grid.size() {
    let (column, row) = @sim.grid.place(cell)
    let (x, y) = board.corner(column, row)
    let ours = column < @sim.half
    let ground = if ours { our_ground } else { their_ground }
    let odd = (column + row) % 2 != 0
    canvas.rect(
      x,
      y,
      size,
      size,
      if odd {
        @kit.darken(ground, 0.14)
      } else {
        ground
      },
    )
    if (column * 5 + row * 11) % 7 < 2 {
      let tuft = if ours { (5, 0) } else { (6, 0) }
      canvas.tile(tuft, x + 16.0, y + 16.0, @kit.lighten(ground, 0.12))
    }
    if playing {
      canvas.area(cell_id(column, row), x, y, size, size) |> ignore
    }
  }
  // Where the two sides meet.
  let (x, y) = board.corner(@sim.half, 0)
  canvas.rect(x - 2.0, y, 4.0, board.height(), @kit.ink, alpha=0.35)
}

///|
/// Tint a whole cell of the board.
fn tint(
  canvas : @kit.Canvas,
  cell : Int32,
  color : Int32,
  alpha : Double,
) -> Unit {
  let (column, row) = @sim.grid.place(cell)
  let (x, y) = board.corner(column, row)
  canvas.rect(x, y, board.cell, board.cell, color, alpha~)
}

///|
/// A line around the cell with this center.
fn outline(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  color : Int32,
  line~ : Double = 2.0,
  alpha~ : Double = 1.0,
) -> Unit {
  let side = board.cell - 2.0
  canvas.frame(x - side / 2.0, y - side / 2.0, side, side, color, line~, alpha~)
}

///|
/// Both teams waiting, with what the enemy will aim at.
fn Autochess::draw_formation(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  if self.held_unit() is Some(unit) {
    self.draw_seats(canvas, unit)
  }
  if campaign.fielded().length() > 0 {
    self.draw_threats(canvas)
  }
  for i, post in campaign.enemy().posts {
    let (x, y) = board.center(post.column, post.row)
    draw_waiting(canvas, post.kind, post.stars, x, y, Theirs)
    if self.pin is Foe(chosen) && chosen == i {
      outline(canvas, x, y, @kit.gold)
    }
  }
  for unit in campaign.fielded() {
    let (x, y) = place_center(unit.place)
    let lifted = self.dragging && unit.id == self.carried_id()
    let alpha = if lifted { 0.35 } else { 1.0 }
    draw_waiting(canvas, unit.kind, unit.stars, x, y, Ours, alpha~)
    if unit.id == self.held {
      outline(canvas, x, y, @kit.gold, line=3.0)
    }
  }
}

///|
/// Where the unit in hand can go. The half that suits how it fights stands out.
fn Autochess::draw_seats(
  self : Autochess,
  canvas : @kit.Canvas,
  unit : @sim.Recruit,
) -> Unit {
  for cell in 0..<@sim.grid.size() {
    let (column, row) = @sim.grid.place(cell)
    if self.campaign.move_problem(unit, Board(column, row)) != "" {
      continue
    }
    let suits = unit.kind.is_ranged() == (column < 2)
    let (fill, line) = if suits { (0.25, 0.9) } else { (0.06, 0.4) }
    let pointed = self.hover == cell_id(column, row)
    tint(canvas, cell, @kit.good, if pointed { 0.45 } else { fill })
    let (x, y) = board.center(column, row)
    outline(canvas, x, y, @kit.good, alpha=line)
  }
}

///|
/// A unit standing on its cell before the battle.
fn draw_waiting(
  canvas : @kit.Canvas,
  kind : @sim.Kind,
  stars : Int32,
  x : Double,
  y : Double,
  side : @sim.Side,
  alpha~ : Double = 1.0,
) -> Unit {
  draw_stand(canvas, x, y, side)
  draw_piece(canvas, kind, x, y - 4.0, flip=side == Theirs, alpha~)
  draw_stars(canvas, stars, x, y + 25.0)
}

///|
/// The disc a unit stands on: blue for ours, red for theirs.
fn draw_stand(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  side : @sim.Side,
) -> Unit {
  let color = match side {
    Ours => @kit.sky
    Theirs => @kit.bad
  }
  ellipse(canvas, x, y + 21.0, 27.0, 9.0, 0x000000, alpha=0.3)
  ellipse(canvas, x, y + 19.0, 25.0, 8.0, color, alpha=0.55)
}

///|
/// Mark the cells that fire, cannons and jumpers will go for, as things stand.
fn Autochess::draw_threats(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let battle = self.campaign.muster()
  let pointed = self.pointed_foe()
  for i, foe in battle.living(Theirs) {
    guard battle.first_target(foe) is Some(target) else { continue }
    let asked = pointed == Some(i)
    if !asked && !(foe.kind is (Flame | Cannon | Shadow)) {
      continue
    }
    let color = threat_color(foe.kind)
    for cell in foe.kind.blast(target.cell) {
      if @sim.grid.place(cell).0 < @sim.half {
        tint(canvas, cell, color, if asked { 0.42 } else { 0.2 })
      }
    }
    let (x, y) = cell_center(target.cell)
    canvas.tile((22, 14), x - 32.0, y - 32.0, color, size=4.0, alpha=0.8)
    if asked {
      let (from_x, from_y) = cell_center(foe.cell)
      canvas.line(from_x, from_y, x, y, color, width=3.0, alpha=0.9)
    }
  }
}

///|
fn threat_color(kind : @sim.Kind) -> Int32 {
  match kind {
    Flame => @kit.orange
    Cannon => 0xe8d5a8
    Shadow => @kit.violet
    _ => @kit.bad
  }
}

///|
/// Index of the enemy under the pointer or clicked, while preparing.
fn Autochess::pointed_foe(self : Autochess) -> Int32? {
  if read_cell(self.hover) is Some((column, row)) &&
    self.foe_at(column, row) is Some(index) {
    return Some(index)
  }
  match self.pin {
    Foe(index) => Some(index)
    Nothing => None
  }
}

///|
/// The unit following the pointer: the pressed one while dragging, or the one
/// in hand.
fn Autochess::carried_id(self : Autochess) -> Int32 {
  if self.dragging &&
    read_place(self.grab) is Some(place) &&
    self.campaign.at(place) is Some(unit) {
    unit.id
  } else {
    self.held
  }
}

///|
fn Autochess::draw_carried(self : Autochess, canvas : @kit.Canvas) -> Unit {
  guard self.campaign.phase == Prepare &&
    self.news is None &&
    self.campaign.unit(self.carried_id()) is Some(unit) else {
    return
  }
  let over = read_place(self.hover) is Some(place) &&
    place != unit.place &&
    self.campaign.move_problem(unit, place) == ""
  if self.dragging || over {
    let (x, y) = canvas.pointer()
    draw_piece(
      canvas,
      unit.kind,
      x,
      y - 8.0,
      alpha=if over { 0.75 } else { 0.4 },
    )
  }
}
