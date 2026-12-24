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
  let urgent = self.notice_ticks > 0
  @kit.hint_bar(
    canvas,
    board_x,
    486.0,
    944.0,
    46.0,
    if urgent {
      self.notice
    } else {
      self.hint()
    },
    color=if urgent { @kit.orange } else { @kit.sky },
  )
  self.draw_carried(canvas)
  self.fx.draw(canvas)
  match self.screen {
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
  let playing = self.screen == Play
  for row in 0..<@sim.rows {
    for column in 0..<@sim.columns {
      let x = board_x + column.to_double() * cell
      let y = board_y + row.to_double() * cell
      let ground = if column < @sim.half { our_ground } else { their_ground }
      canvas.rect(
        x,
        y,
        cell,
        cell,
        if (column + row) % 2 == 0 {
          ground
        } else {
          @kit.darken(ground, 0.14)
        },
      )
      if (column * 5 + row * 11) % 7 < 2 {
        canvas.tile(
          if column < @sim.half {
            (5, 0)
          } else {
            (6, 0)
          },
          x + 16.0,
          y + 16.0,
          @kit.lighten(ground, 0.12),
        )
      }
      if playing {
        canvas.area(cell_id(column, row), x, y, cell, cell) |> ignore
      }
    }
  }
  // Where the two sides meet.
  canvas.rect(
    board_x + 4.0 * cell - 2.0,
    board_y,
    4.0,
    4.0 * cell,
    @kit.ink,
    alpha=0.35,
  )
}

///|
/// Both teams waiting, with what the enemy will aim at.
fn Autochess::draw_formation(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  if self.held_unit() is Some(unit) {
    for row in 0..<@sim.rows {
      for column in 0..<@sim.half {
        if campaign.move_problem(unit, Board(column, row)) == "" {
          let (x, y) = to_screen((column.to_double(), row.to_double()))
          // The half that suits how it fights stands out.
          let suits = unit.kind.is_ranged() == (column < 2)
          let alpha = if self.hover == cell_id(column, row) {
            0.45
          } else if suits {
            0.25
          } else {
            0.06
          }
          canvas.rect(x - 32.0, y - 32.0, cell, cell, @kit.good, alpha~)
          canvas.frame(
            x - 31.0,
            y - 31.0,
            62.0,
            62.0,
            @kit.good,
            alpha=if suits { 0.9 } else { 0.4 },
          )
        }
      }
    }
  }
  if campaign.fielded().length() > 0 {
    self.draw_threats(canvas)
  }
  for i, post in campaign.enemy().posts {
    let (x, y) = to_screen((post.column.to_double(), post.row.to_double()))
    draw_stand(canvas, x, y, @kit.bad)
    draw_piece(canvas, post.kind, x, y - 4.0, flip=true)
    draw_stars(canvas, post.stars, x, y + 25.0)
    if self.pin is Foe(chosen) && chosen == i {
      canvas.frame(x - 31.0, y - 31.0, 62.0, 62.0, @kit.gold)
    }
  }
  for unit in campaign.units {
    if unit.place is Board(column, row) {
      let (x, y) = to_screen((column.to_double(), row.to_double()))
      let lifted = self.dragging && unit.id == self.carried_id()
      draw_stand(canvas, x, y, @kit.sky)
      draw_piece(
        canvas,
        unit.kind,
        x,
        y - 4.0,
        alpha=if lifted { 0.35 } else { 1.0 },
      )
      draw_stars(canvas, unit.stars, x, y + 25.0)
      if unit.id == self.held {
        canvas.frame(x - 31.0, y - 31.0, 62.0, 62.0, @kit.gold, line=3.0)
      }
    }
  }
}

///|
/// The disc a unit stands on: blue for ours, red for theirs.
fn draw_stand(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  color : Int32,
) -> Unit {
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
    let asked = pointed is Some(index) && index == i
    if !asked && !(foe.kind is (Flame | Cannon | Shadow)) {
      continue
    }
    let color = threat_color(foe.kind)
    for at in foe.kind.blast(target.column, target.row) {
      if at.0 < @sim.half {
        let (x, y) = to_screen((at.0.to_double(), at.1.to_double()))
        canvas.rect(
          x - 32.0,
          y - 32.0,
          cell,
          cell,
          color,
          alpha=if asked { 0.42 } else { 0.2 },
        )
      }
    }
    let (x, y) = to_screen((target.column.to_double(), target.row.to_double()))
    canvas.tile((22, 14), x - 32.0, y - 32.0, color, size=4.0, alpha=0.8)
    if asked {
      let (fx, fy) = to_screen((foe.column.to_double(), foe.row.to_double()))
      canvas.line(fx, fy, x, y, color, width=3.0, alpha=0.9)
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
  let posts = self.campaign.enemy().posts
  if read_cell(self.hover) is Some((column, row)) {
    for i, post in posts {
      if post.column == column && post.row == row {
        return Some(i)
      }
    }
  }
  if self.pin is Foe(index) && index < posts.length() {
    Some(index)
  } else {
    None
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
  let id = self.carried_id()
  guard self.campaign.phase == Prepare &&
    self.news is None &&
    self.campaign.units.iter().find_first(unit => unit.id == id) is Some(unit) else {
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

///|
fn Autochess::draw_battle(
  self : Autochess,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  for fighter in battle.fighters {
    if fighter.alive() && fighter.charging > 0 {
      draw_charge(canvas, battle, fighter)
    }
  }
  if self.aiming is Some(order) {
    self.draw_aim(canvas, battle, order)
  }
  for fighter in battle.fighters {
    if fighter.alive() {
      draw_fighter(canvas, battle, fighter)
    }
  }
  for flight in battle.flights {
    draw_flight(canvas, battle, flight)
  }
}

///|
/// Fill the cells a prepared blow will cover as it comes closer.
fn draw_charge(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  fighter : @sim.Fighter,
) -> Unit {
  let whole = fighter.kind.stats().charge.to_double()
  let ready = 1.0 - fighter.charging.to_double() / whole
  let color = if fighter.side == Theirs {
    threat_color(fighter.kind)
  } else {
    @kit.sky
  }
  let cells : Array[(Int32, Int32)] = if fighter.kind == Warlord {
    let near : Array[(Int32, Int32)] = []
    for row in 0..<@sim.rows {
      for column in 0..<@sim.columns {
        if @sim.steps_between(column, row, fighter.column, fighter.row) <= 2 {
          near.push((column, row))
        }
      }
    }
    near
  } else if fighter.kind == Frost {
    match battle.fighters.get(fighter.target) {
      Some(target) if target.alive() => {
        let (x, y) = to_screen(target.position())
        canvas.ring(x, y, 44.0 - ready * 16.0, 0x9fe3ff, width=4.0)
      }
      _ => ()
    }
    []
  } else {
    fighter.kind.blast(fighter.aim_column, fighter.aim_row)
  }
  for at in cells {
    let (x, y) = to_screen((at.0.to_double(), at.1.to_double()))
    let size = cell * (0.3 + 0.7 * ready)
    canvas.rect(x - size / 2.0, y - size / 2.0, size, size, color, alpha=0.3)
  }
}

///|
fn draw_fighter(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  fighter : @sim.Fighter,
) -> Unit {
  let (x, y) = to_screen(fighter.position())
  let ours = fighter.side == Ours
  draw_stand(canvas, x, y, if ours { @kit.sky } else { @kit.bad })
  let since = battle.tick - fighter.swung_at
  // Lean into a blow, hop over the board on a leap.
  let lunge = if since < 10 && !fighter.kind.is_ranged() {
    let push = (10 - since).to_double()
    if ours {
      push
    } else {
      0.0 - push
    }
  } else {
    0.0
  }
  let hop = if fighter.leaping {
    let t = fighter.walking.to_double() / fighter.walk_ticks.to_double()
    t * (1.0 - t) * 200.0
  } else if fighter.walking > 0 && battle.tick / 5 % 2 == 0 {
    3.0
  } else {
    0.0
  }
  let color = if battle.tick - fighter.hurt_at < 5 {
    0xffffff
  } else if fighter.stunned > 0 {
    0x9fe3ff
  } else {
    kind_color(fighter.kind)
  }
  let size = if fighter.kind == Warlord { 4.0 } else { 3.0 }
  draw_piece(
    canvas,
    fighter.kind,
    x + lunge,
    y - 4.0 - hop,
    size~,
    flip=!ours,
    color~,
  )
  if fighter.guarded > 0 {
    canvas.ring(x, y, 30.0, @kit.good, width=3.0, alpha=0.8)
  }
  if fighter.stunned > 0 {
    canvas.tile((36, 11), x - 8.0, y - 40.0 - hop, 0x9fe3ff, size=1.0)
  }
  canvas.bar(
    x - 26.0,
    y - 32.0 - hop,
    52.0,
    6.0,
    fighter.hp.to_double() / fighter.max_hp.to_double(),
    if ours {
      @kit.good
    } else {
      @kit.bad
    },
  )
  draw_stars(canvas, fighter.stars, x, y + 25.0)
}

///|
fn draw_flight(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  flight : @sim.Flight,
) -> Unit {
  let age = (battle.tick - flight.born).to_double() /
    (flight.lands - flight.born).max(1).to_double()
  let (x0, y0) = to_screen(flight.from)
  let (x1, y1) = to_screen(battle.fighters[flight.target].position())
  let (x, y) = (x0 + (x1 - x0) * age, y0 + (y1 - y0) * age)
  match flight.kind {
    Archer | Banner => {
      let back = (age - 0.18).max(0.0)
      canvas.line(
        x0 + (x1 - x0) * back,
        y0 + (y1 - y0) * back,
        x,
        y,
        @kit.ink,
        width=3.0,
      )
    }
    Crossbow => canvas.line(x0, y0, x, y, @kit.gold, width=5.0, alpha=0.85)
    Healer => canvas.tile((39, 10), x - 8.0, y - 8.0, @kit.good, size=1.0)
    Flame => {
      let (cx, cy) = to_screen(
        (flight.column.to_double(), flight.row.to_double()),
      )
      let arc = age * (1.0 - age) * 120.0
      canvas.circle(
        x0 + (cx - x0) * age,
        y0 + (cy - y0) * age - arc,
        9.0,
        @kit.orange,
      )
    }
    Cannon => {
      let (_, cy) = to_screen((0.0, flight.row.to_double()))
      canvas.rect(board_x, cy - 6.0, cell * 8.0, 12.0, 0xfff0c0, alpha=0.85)
    }
    Blade | Shield | Shadow | Hammer =>
      canvas.tile(
        (24, 11),
        x1 - 24.0,
        y1 - 28.0,
        @kit.ink,
        size=3.0,
        alpha=0.8,
        flip=flight.side == Theirs,
      )
    Spear => canvas.line(x0, y0, x1, y1, @kit.ink, width=4.0, alpha=0.8)
    Frost => canvas.line(x0, y0, x1, y1, 0x9fe3ff, width=4.0, alpha=0.8)
    Warlord => ()
  }
}

///|
/// The nine cells an order would cover, and what it would do to each fighter.
fn Autochess::draw_aim(
  self : Autochess,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  order : @sim.Order,
) -> Unit {
  guard read_cell(self.hover) is Some((column, row)) else { return }
  let color = match order {
    Bolt => @kit.gold
    Ward => @kit.good
  }
  for r in (row - 1)..<=(row + 1) {
    for c in (column - 1)..<=(column + 1) {
      if r >= 0 && r < @sim.rows && c >= 0 && c < @sim.columns {
        let (x, y) = to_screen((c.to_double(), r.to_double()))
        canvas.rect(x - 32.0, y - 32.0, cell, cell, color, alpha=0.28)
      }
    }
  }
  for fighter in battle.order_targets(order, column, row) {
    let (x, y) = to_screen(fighter.position())
    canvas.ring(x, y, 31.0, color, width=3.0)
    if order == Bolt && fighter.hp <= battle.bolt_damage {
      // This one would fall.
      canvas.tile((38, 11), x + 10.0, y - 30.0, @kit.gold, size=1.0)
    }
  }
}
