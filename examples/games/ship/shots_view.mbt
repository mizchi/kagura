///|
/// Shells on their way, and the ones about to come.

///|
/// Which rooms the enemy is about to hit, when, and what the shield will do.
fn draw_threats(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  let stacked : Array[@sim.Part] = []
  for gun in battle.foe.guns {
    if !gun.aiming() {
      continue
    }
    let part = gun.target
    let (x, y) = room_corner(part)
    let nth = stacked.iter().filter(other => other == part).count()
    stacked.push(part)
    let through = battle.threat(gun)
    let color = if through == 0 { 0x2f6f9e } else { 0xb3323a }
    let label = seconds(battle.foe.ticks_left(gun)) +
      " " +
      (match gun.stats.shell {
        Torpedo => "魚雷"
        Boat => "敵2人"
        Blaze if through > 0 => "火 \{through}発"
        _ => if through == 0 { "盾で0" } else { "被弾\{through}" }
      })
    let above = y < hold_y
    let top = if above {
      y - 22.0 - nth.to_double() * 20.0
    } else {
      y + room_h + 3.0 + nth.to_double() * 20.0
    }
    canvas.rect(x + 2.0, top, room_w - 4.0, 19.0, color)
    canvas.text(x + room_w / 2.0, top + 2.0, label, align=Center)
    let mark = if canvas.tick / 10 % 2 == 0 { (25, 14) } else { (29, 14) }
    let mark_color = if through == 0 { @kit.sky } else { @kit.bad }
    canvas.tile(mark, x + 28.0, y + 14.0, mark_color, size=3.0)
  }
}

///|
fn ShipGame::draw_streaks(self : ShipGame, canvas : @kit.Canvas) -> Unit {
  self.streaks.each((streak, age) => {
    let { from: (x0, y0), to: (x1, y1), color, } = streak
    canvas.line(x0, y0, x1, y1, color, width=5.0, alpha=1.0 - age)
  })
}

///|
fn draw_shots(canvas : @kit.Canvas, battle : @sim.Battle) -> Unit {
  for shot in battle.shots {
    let total = shot.shell.flight()
    if shot.left > total {
      continue
    }
    let part = 1.0 - shot.left.to_double() / total.to_double()
    let from = muzzle(shot.ours)
    let to = shield_line(shot.ours)
    let color = shell_color(shot.shell)
    let x = from.0 + (to.0 - from.0) * part
    match shot.shell {
      Torpedo => draw_torpedo(canvas, x, color)
      Boat => draw_boat(canvas, x, color)
      Wave =>
        for i in 0..<4 {
          let back = i.to_double()
          canvas.ring(
            x - back * 10.0,
            190.0,
            30.0 - back * 6.0,
            color,
            width=4.0,
            alpha=0.8 - back * 0.18,
          )
        }
      _ => draw_ball(canvas, from, to, part, color, burning=shot.shell == Blaze)
    }
  }
}

///|
fn draw_torpedo(canvas : @kit.Canvas, x : Double, color : Int32) -> Unit {
  canvas.rect(x - 9.0, 308.0, 20.0, 7.0, color)
  for i in 0..<5 {
    canvas.circle(x + 18.0 + i.to_double() * 9.0, 311.0, 3.0, spray, alpha=0.6)
  }
}

///|
fn draw_boat(canvas : @kit.Canvas, x : Double, color : Int32) -> Unit {
  let bob = @math.sin(canvas.tick.to_double() / 7.0) * 2.0
  canvas.polygon(
    [
      (x - 22.0, 288.0 + bob),
      (x + 22.0, 288.0 + bob),
      (x + 14.0, 302.0 + bob),
      (x - 14.0, 302.0 + bob),
    ],
    0x5e4a7a,
  )
  canvas.tile(raider_icon, x - 18.0, 272.0 + bob, color, size=1.0)
  canvas.tile(raider_icon, x + 2.0, 272.0 + bob, color, size=1.0)
}

///|
/// A shell in the air with its tail. `part` is how much of the way is behind it.
fn draw_ball(
  canvas : @kit.Canvas,
  from : (Double, Double),
  to : (Double, Double),
  part : Double,
  color : Int32,
  burning~ : Bool,
) -> Unit {
  fn arc(part : Double) -> (Double, Double) {
    (
      from.0 + (to.0 - from.0) * part,
      from.1 + (to.1 - from.1) * part - @math.sin(part * @math.PI) * 46.0,
    )
  }

  for i in 1..<5 {
    let back = i.to_double()
    let (x, y) = arc((part - back * 0.05).max(0.0))
    canvas.circle(x, y, 6.0 - back, color, alpha=0.5 - back * 0.1)
  }
  let (x, y) = arc(part)
  canvas.circle(x, y, 7.0, 0x0d111c)
  canvas.circle(x, y, 6.0, color)
  if burning {
    canvas.tile((28, 11), x - 8.0, y - 14.0, @kit.gold, size=1.0)
  }
}
