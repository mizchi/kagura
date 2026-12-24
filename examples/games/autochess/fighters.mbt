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
  let cells = match fighter.kind {
    Warlord => @sim.cells_near(fighter.cell, 2)
    Frost => {
      // It hits one fighter wherever that goes, not a cell.
      if battle.fighters.get(fighter.target) is Some(target) && target.alive() {
        let (x, y) = board.point(target.position())
        canvas.ring(x, y, 44.0 - ready * 16.0, ice, width=4.0)
      }
      return
    }
    kind => kind.blast(fighter.aim)
  }
  let size = board.cell * (0.3 + 0.7 * ready)
  for cell in cells {
    let (x, y) = cell_center(cell)
    canvas.rect(x - size / 2.0, y - size / 2.0, size, size, color, alpha=0.3)
  }
}

///|
fn draw_fighter(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  fighter : @sim.Fighter,
) -> Unit {
  let (x, y) = board.point(fighter.position())
  let ours = fighter.side == Ours
  draw_stand(canvas, x, y, fighter.side)
  let (lunge, hop) = pose(battle, fighter)
  let color = if battle.tick - fighter.hurt_at < 5 {
    0xffffff
  } else if fighter.stunned > 0 {
    ice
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
    canvas.tile((36, 11), x - 8.0, y - 40.0 - hop, ice, size=1.0)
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
/// How far a fighter leans into a blow, and how high it is off the board.
fn pose(battle : @sim.Battle, fighter : @sim.Fighter) -> (Double, Double) {
  let since = battle.tick - fighter.swung_at
  let push = if fighter.kind.is_ranged() {
    0.0
  } else {
    (10 - since).max(0).to_double()
  }
  let hop = if fighter.leaping {
    let t = fighter.walking.to_double() / fighter.walk_ticks.to_double()
    t * (1.0 - t) * 200.0
  } else if fighter.walking > 0 && battle.tick / 5 % 2 == 0 {
    3.0
  } else {
    0.0
  }
  (if fighter.side == Ours { push } else { -push }, hop)
}

///|
fn draw_flight(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  flight : @sim.Flight,
) -> Unit {
  let age = (battle.tick - flight.born).to_double() /
    (flight.lands - flight.born).max(1).to_double()
  let (x0, y0) = board.point(flight.from)
  let (x1, y1) = board.point(battle.fighters[flight.target].position())
  let (cx, cy) = cell_center(flight.cell)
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
      let arc = age * (1.0 - age) * 120.0
      canvas.circle(
        x0 + (cx - x0) * age,
        y0 + (cy - y0) * age - arc,
        9.0,
        @kit.orange,
      )
    }
    Cannon =>
      canvas.rect(board.x, cy - 6.0, board.width(), 12.0, 0xfff0c0, alpha=0.85)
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
    Frost => canvas.line(x0, y0, x1, y1, ice, width=4.0, alpha=0.8)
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
  let aim = @sim.grid.cell(column, row)
  for cell in @sim.cells_near(aim, 1) {
    tint(canvas, cell, color, 0.28)
  }
  for fighter in battle.order_targets(order, aim) {
    let (x, y) = board.point(fighter.position())
    canvas.ring(x, y, 31.0, color, width=3.0)
    if order == Bolt && fighter.hp <= battle.bolt_damage {
      // This one would fall.
      canvas.tile((38, 11), x + 10.0, y - 30.0, @kit.gold, size=1.0)
    }
  }
}
