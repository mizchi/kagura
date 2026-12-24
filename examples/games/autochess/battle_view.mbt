///|
/// Orders, speed and live totals, in place of the shop during a battle.
fn Autochess::draw_command(
  self : Autochess,
  canvas : @kit.Canvas,
  battle : @sim.Battle,
) -> Unit {
  let campaign = self.campaign
  let running = campaign.phase == Fight
  let ready = running && battle.order is None
  self.draw_order(
    canvas,
    Bolt,
    8.0,
    ready && campaign.open(Orders),
    "落雷",
    "縦横3マスに \{battle.bolt_damage}ダメージ",
    "敵の動きも1.5秒止める",
  )
  self.draw_order(
    canvas,
    Ward,
    268.0,
    ready && campaign.open(Ward),
    "守護",
    "縦横3マスを \{battle.ward_percent}%回復",
    "3.5秒 ダメージ半分",
  )
  canvas.button(
    "speed",
    8.0,
    424.0,
    252.0,
    52.0,
    "速さ \{self.speed}倍  [F]",
    enabled=running,
    hotkey=Char('F'),
  )
  canvas.text(
    276.0,
    441.0,
    if battle.order is Some(_) {
      "\{battle.order_hits}体に当てました"
    } else {
      "使えるのは1戦に1回です"
    },
    color=@kit.dim,
  )
  let (x, y, w) = (side_x, 42.0, side_w)
  canvas.panel(x, y, w, 438.0)
  draw_strength(canvas, battle, Ours, x + 10.0, y + 12.0, w - 20.0)
  draw_strength(canvas, battle, Theirs, x + 10.0, y + 36.0, w - 20.0)
  canvas.text(x + 10.0, y + 70.0, "隊の働き", color=@kit.dim)
  draw_ledger(canvas, battle.team(Ours), x + 10.0, y + 92.0, w - 20.0, 56.0)
}

///|
fn Autochess::draw_order(
  self : Autochess,
  canvas : @kit.Canvas,
  order : @sim.Order,
  x : Double,
  ready : Bool,
  name : String,
  effect : String,
  extra : String,
) -> Unit {
  let feature : @sim.Feature = match order {
    Bolt => Orders
    Ward => Ward
  }
  let (id, key, color) = match order {
    Bolt => ("bolt", 'Q', @kit.gold)
    Ward => ("ward", 'W', @kit.good)
  }
  canvas.button(
    id,
    x,
    310.0,
    252.0,
    100.0,
    "",
    enabled=ready,
    selected=self.aiming == Some(order),
    hotkey=Char(key),
    color=0x40406a,
  )
  let open = self.campaign.open(feature)
  let ink = if ready { @kit.ink } else { @kit.dim }
  canvas.tile(
    if open {
      feature_icon(feature)
    } else {
      locked
    },
    x + 14.0,
    322.0,
    if ready {
      color
    } else {
      @kit.dim
    },
  )
  canvas.text(
    x + 58.0,
    330.0,
    if open {
      "\{name}  [\{key}]"
    } else {
      "\{name}は第\{feature.opens_at()}戦から"
    },
    color=if ready { color } else { @kit.dim },
  )
  canvas.text(x + 14.0, 362.0, effect, color=ink)
  canvas.text(x + 14.0, 384.0, extra, color=ink)
}

///|
/// Hit points left on one side, as one bar.
fn draw_strength(
  canvas : @kit.Canvas,
  battle : @sim.Battle,
  side : @sim.Side,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let whole = battle.full_strength(side)
  let left = battle.strength(side)
  let (name, color) = match side {
    Ours => ("味方", @kit.good)
    Theirs => ("敵", @kit.bad)
  }
  canvas.text(x, y, name, color~)
  canvas.bar(
    x + 40.0,
    y,
    w - 90.0,
    16.0,
    left.to_double() / whole.max(1).to_double(),
    color,
  )
  canvas.text(x + w, y, left.to_string(), align=Right)
}

///|
/// One row per unit, under headings: what it dealt or healed, what it took.
fn draw_ledger(
  canvas : @kit.Canvas,
  fighters : Array[@sim.Fighter],
  x : Double,
  y : Double,
  w : Double,
  pitch : Double,
) -> Unit {
  let top = fighters.fold(init=1, (top, fighter) => {
    top.max(fighter.dealt + fighter.healed).max(fighter.taken)
  })
  let bar_w = (w - 180.0) / 2.0 - 10.0
  let given_x = x + 180.0
  let taken_x = given_x + bar_w + 10.0
  canvas.text(given_x, y - 22.0, "与えた", color=@kit.orange)
  canvas.text(taken_x, y - 22.0, "受けた", color=@kit.sky)
  for i, fighter in fighters {
    let y = y + i.to_double() * pitch
    draw_state(canvas, fighter, x, y)
    fn amount(x : Double, value : Int32, label : String, color : Int32) {
      let share = value.to_double() / top.to_double()
      canvas.bar(x, y + 20.0, bar_w, 8.0, share, color)
      canvas.text(x, y, label)
    }

    let (label, color) = if fighter.healed > fighter.dealt {
      ("回復 \{fighter.healed}", @kit.good)
    } else {
      (fighter.dealt.to_string(), @kit.orange)
    }
    amount(given_x, fighter.dealt + fighter.healed, label, color)
    amount(taken_x, fighter.taken, fighter.taken.to_string(), @kit.sky)
  }
}

///|
/// Who it is, and what is left of it or when it fell.
fn draw_state(
  canvas : @kit.Canvas,
  fighter : @sim.Fighter,
  x : Double,
  y : Double,
) -> Unit {
  let alive = fighter.alive()
  draw_piece(
    canvas,
    fighter.kind,
    x + 18.0,
    y + 16.0,
    size=2.0,
    alpha=if alive { 1.0 } else { 0.4 },
  )
  canvas.text(
    x + 44.0,
    y,
    unit_name(fighter.kind, fighter.stars),
    color=if alive { @kit.ink } else { @kit.dim },
  )
  canvas.text(
    x + 44.0,
    y + 18.0,
    if alive {
      "体力 \{fighter.hp}"
    } else {
      "\{fighter.fell_at / 60}秒で倒れた"
    },
    color=if alive { @kit.good } else { @kit.bad },
  )
}
