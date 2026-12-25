///|
fn Tactics::draw_actors(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let chosen = match self.focus {
    Picked(unit, _) | Placed(unit, _, _, _) | Foe(unit) => unit.id
    _ => -1
  }
  let moving = match self.reel.queue.get(0) {
    Some(Moved(id, _)) | Some(Struck(id, _, _, _)) | Some(Claimed(id, _, _)) =>
      id
    _ => -1
  }
  for actor in self.reel.actors {
    self.draw_actor(
      canvas,
      actor,
      chosen=actor.id == chosen,
      moving=actor.id == moving,
    )
  }
}

///|
fn Tactics::draw_actor(
  self : Tactics,
  canvas : @kit.Canvas,
  actor : Actor,
  chosen~ : Bool,
  moving~ : Bool,
) -> Unit {
  let world = self.world
  let board = self.board()
  let spent = !moving &&
    actor.side == world.turn &&
    world.unit(actor.id) is Some(unit) &&
    unit.done
  let color = team_color(actor.side)
  let team = if spent { @kit.mix(color, 0x606878, 0.62) } else { color }
  // Units that wait for the player's order stir.
  let bob = if !spent &&
    actor.side == Blue &&
    world.turn == Blue &&
    (canvas.tick / 18 + actor.id) % 2 == 0 {
    -1.0
  } else {
    0.0
  }
  let (x, y) = board.point((actor.x, actor.y))
  let lean = self.lunge(actor.id)
  let (x, y) = (x + lean.0, y + lean.1)
  let half = board.cell / 2.0 - 5.0
  let side = half * 2.0
  let (left, top) = (x - half, y - half)
  canvas.rect(left + 2.0, top + 4.0, side, side, 0x000000, alpha=0.3)
  let fill = if actor.hurt > 0 { @kit.ink } else { @kit.darken(team, 0.6) }
  canvas.rect(left, top + bob, side, side, fill)
  let lit = chosen || (moving && actor.side == Red)
  canvas.frame(
    left,
    top + bob,
    side,
    side,
    if lit {
      @kit.gold
    } else {
      team
    },
    line=if chosen || moving { 3.0 } else { 2.0 },
  )
  let (scale, _) = picture_fit(board.cell)
  draw_symbol(
    canvas,
    actor.kind,
    x - 8.0 * scale,
    y - 8.0 * scale + bob - 1.0,
    scale,
    @kit.lighten(team, if spent { 0.25 } else { 0.62 }),
    flip=actor.side == Red,
  )
  draw_strength(canvas, actor.hp, x + half, y + half)
  let cell = self.reel.cell(actor)
  draw_claim(canvas, self.reel.claims[cell], left, top - 5.0, side)
  draw_ground_mark(canvas, world.terrain[cell], left, top)
}

///|
/// The strength left, over the bottom right corner of a unit.
fn draw_strength(
  canvas : @kit.Canvas,
  hp : Int32,
  right : Double,
  bottom : Double,
) -> Unit {
  let label = hp.max(0).to_string()
  let w = @kit.text_width(label) + 4.0
  canvas.rect(right - w + 3.0, bottom - 12.0, w, 16.0, 0x0b0f18)
  canvas.text(
    right + 1.0,
    bottom - 12.0,
    label,
    align=Right,
    color=if hp <= 4 { @kit.gold } else { @kit.ink },
  )
}

///|
/// How far the building under a unit is captured; nothing for an untouched one.
fn draw_claim(
  canvas : @kit.Canvas,
  left : Int32,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  if left < @sim.full_claim {
    let share = 1.0 - left.to_double() / @sim.full_claim.to_double()
    canvas.bar(x, y, w, 6.0, share, @kit.gold, back=@kit.night)
  }
}

///|
/// The ground a unit hides by standing on it, small in its corner. Buildings
/// need none: their colored edge shows around the unit.
fn draw_ground_mark(
  canvas : @kit.Canvas,
  terrain : @sim.Terrain,
  x : Double,
  y : Double,
) -> Unit {
  match terrain {
    Forest => {
      canvas.rect(x - 3.0, y - 3.0, 16.0, 16.0, 0x24472a)
      canvas.tile((3, 1), x - 3.0, y - 3.0, leaves, size=1.0)
    }
    Mountain => {
      canvas.rect(x - 3.0, y - 3.0, 16.0, 16.0, 0x4a3d30)
      canvas.polygon(
        [(x - 2.0, y + 11.0), (x + 5.0, y - 1.0), (x + 12.0, y + 11.0)],
        0xd8c4a6,
      )
    }
    _ => ()
  }
}

///|
/// Offset of a unit that is striking: a short push toward its target.
fn Tactics::lunge(self : Tactics, id : Int32) -> (Double, Double) {
  guard self.reel.queue.get(0) is Some(Struck(from, to, _, _)) &&
    from == id &&
    self.reel.find(from) is Some(a) &&
    self.reel.find(to) is Some(b) else {
    return (0.0, 0.0)
  }
  let age = self.reel.age
  let push = if age < blow {
    age.to_double()
  } else {
    (blow * 2 - age).max(0).to_double()
  }
  let (dx, dy) = (b.x - a.x, b.y - a.y)
  let far = (dx.abs() + dy.abs()).max(1.0)
  (dx / far * push, dy / far * push)
}

///|
/// A unit's picture in a box of 16 by 16 units of `size` pixels.
fn draw_symbol(
  canvas : @kit.Canvas,
  kind : @sim.UnitKind,
  x : Double,
  y : Double,
  size : Double,
  color : Int32,
  flip~ : Bool = false,
) -> Unit {
  fn point(px : Double, py : Double) -> (Double, Double) {
    (x + (if flip { 16.0 - px } else { px }) * size, y + py * size)
  }

  match kind {
    Infantry => canvas.tile((30, 9), x, y, color, size~, flip~)
    Rocketeer => {
      canvas.tile((30, 9), x, y, color, size~, flip~)
      // A launcher over the shoulder tells it from the plain infantry.
      canvas.polygon(
        [point(0.0, 8.0), point(1.0, 10.5), point(13.0, 5.5), point(12.0, 3.0)],
        @kit.darken(@kit.gold, 0.25),
      )
      canvas.polygon(
        [point(12.0, 2.5), point(16.0, 2.5), point(13.2, 6.2)],
        @kit.gold,
      )
    }
    Tank => canvas.tile((11, 20), x, y, color, size~, flip~)
    Cannon => {
      canvas.polygon(
        [point(3.0, 9.0), point(5.0, 12.0), point(16.0, 4.5), point(14.4, 1.8)],
        color,
      )
      canvas.polygon(
        [point(5.0, 11.0), point(6.5, 13.0), point(1.0, 15.5), point(0.0, 14.0)],
        color,
      )
      let (wx, wy) = point(6.5, 11.0)
      canvas.circle(wx, wy, 4.4 * size, @kit.night)
      canvas.ring(wx, wy, 4.0 * size, color, width=1.3 * size)
      canvas.circle(wx, wy, 1.2 * size, color)
    }
  }
}
