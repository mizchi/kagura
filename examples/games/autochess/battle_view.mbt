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
  |> ignore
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
  let ours = battle.fighters.filter(fighter => fighter.side == Ours)
  canvas.text(x + 10.0, y + 70.0, "隊の働き", color=@kit.dim)
  draw_ledger(canvas, ours, x + 10.0, y + 92.0, w - 20.0, 56.0)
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
  let (id, key, icon, color, feature) : (
    String,
    @kit.Key,
    (Int32, Int32),
    Int32,
    @sim.Feature,
  ) = match order {
    Bolt => ("bolt", Char('Q'), (30, 11), @kit.gold, Orders)
    Ward => ("ward", Char('W'), (37, 3), @kit.good, Ward)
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
    hotkey=key,
    color=0x40406a,
  )
  |> ignore
  let open = self.campaign.open(feature)
  let ink = if ready { @kit.ink } else { @kit.dim }
  canvas.tile(
    if open {
      icon
    } else {
      (0, 10)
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
      "\{name}  [\{if order == Bolt { "Q" } else { "W" }}]"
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
  let whole = battle.fighters.fold(init=0, (sum, fighter) => {
    if fighter.side == side {
      sum + fighter.max_hp
    } else {
      sum
    }
  })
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
  let bar_x = x + 180.0
  let bar_w = (w - 180.0) / 2.0 - 10.0
  canvas.text(bar_x, y - 22.0, "与えた", color=@kit.orange)
  canvas.text(bar_x + bar_w + 10.0, y - 22.0, "受けた", color=@kit.sky)
  for i, fighter in fighters {
    let row = y + i.to_double() * pitch
    let alive = fighter.alive()
    draw_piece(
      canvas,
      fighter.kind,
      x + 18.0,
      row + 16.0,
      size=2.0,
      alpha=if alive { 1.0 } else { 0.4 },
    )
    canvas.text(
      x + 44.0,
      row,
      if fighter.stars > 1 {
        "\{kind_name(fighter.kind)} ★\{fighter.stars}"
      } else {
        kind_name(fighter.kind)
      },
      color=if alive { @kit.ink } else { @kit.dim },
    )
    canvas.text(
      x + 44.0,
      row + 18.0,
      if alive {
        "体力 \{fighter.hp}"
      } else {
        "\{fighter.fell_at / 60}秒で倒れた"
      },
      color=if alive { @kit.good } else { @kit.bad },
    )
    let given = fighter.dealt + fighter.healed
    canvas.bar(
      bar_x,
      row + 20.0,
      bar_w,
      8.0,
      given.to_double() / top.to_double(),
      if fighter.healed > fighter.dealt {
        @kit.good
      } else {
        @kit.orange
      },
    )
    canvas.text(
      bar_x,
      row,
      if fighter.healed > fighter.dealt {
        "回復 \{fighter.healed}"
      } else {
        fighter.dealt.to_string()
      },
    )
    canvas.bar(
      bar_x + bar_w + 10.0,
      row + 20.0,
      bar_w,
      8.0,
      fighter.taken.to_double() / top.to_double(),
      @kit.sky,
    )
    canvas.text(bar_x + bar_w + 10.0, row, fighter.taken.to_string())
  }
}

///|
/// What each unit did, why a lost battle was lost, and what comes next.
fn Autochess::draw_report(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  guard campaign.battle is Some(battle) else { return }
  canvas.modal()
  let won = campaign.harm == 0
  let ours = battle.fighters.filter(fighter => fighter.side == Ours)
  let w = 700.0
  let lines : Array[String] = []
  if won {
    let best = ours.fold(init=ours[0], (best, fighter) => {
      if fighter.dealt + fighter.healed > best.dealt + best.healed {
        fighter
      } else {
        best
      }
    })
    lines.push("いちばん働いたのは\{kind_name(best.kind)}です。")
  } else {
    for clue in self.clues {
      lines.append(@kit.wrap("・" + clue_text(clue), w - 60.0))
    }
    if campaign.rematches > 0 {
      lines.push(
        "・再戦を選ぶと、減った耐久は元に戻ります。",
      )
    }
  }
  let income = campaign.income(won, campaign.gold)
  let last = campaign.round == @sim.last_round
  let table = ours.length().to_double() * 42.0
  let h = 178.0 + table + lines.length().to_double() * 20.0
  let x = (canvas.width - w) / 2.0
  let y = ((canvas.height - h) / 2.0).round()
  let color = if won { @kit.gold } else { @kit.bad }
  canvas.panel(x, y, w, h, border=color)
  canvas.text(
    x + 30.0,
    y + 18.0,
    if won {
      "第\{campaign.round}戦 勝ち"
    } else {
      "第\{campaign.round}戦 負け"
    },
    size=2.0,
    color~,
  )
  canvas.text(
    x + w - 30.0,
    y + 26.0,
    if won {
      "耐久 \{campaign.health} のまま"
    } else {
      "耐久 -\{campaign.harm} → 残り\{campaign.health}"
    },
    align=Right,
    color=if won { @kit.good } else { @kit.bad },
  )
  if ours.length() > 0 {
    draw_ledger(canvas, ours, x + 30.0, y + 82.0, w - 60.0, 42.0)
  }
  let mut top = y + 88.0 + table
  for line in lines {
    canvas.text(x + 30.0, top, line)
    top += 20.0
  }
  top += 6.0
  let over = campaign.health == 0
  if !over && !(won && last) {
    let extra = if won { "勝ち" } else { "立て直し" }
    let parts = StringBuilder()
    parts.write_string(
      "次の収入  基本\{income.base} +\{extra}\{income.outcome}",
    )
    if campaign.open(Interest) {
      parts.write_string(" +利子\{income.interest}")
    }
    if income.repay > 0 {
      parts.write_string(" -返済\{income.repay}")
    }
    parts.write_string(" = \{income.total()}金")
    canvas.text(x + 30.0, top, parts.to_string(), color=@kit.gold)
  }
  let button_y = y + h - 58.0
  if !won && campaign.rematches > 0 {
    canvas.button(
      "rematch",
      x + 30.0,
      button_y,
      310.0,
      42.0,
      "並べ直して再戦 (あと\{campaign.rematches}回)  [R]",
      hotkey=Char('R'),
      color=0x7a6426,
    )
    |> ignore
  }
  canvas.button(
    "proceed",
    x + w - 280.0,
    button_y,
    250.0,
    42.0,
    if over || (won && last) {
      "結果を見る  [Enter]"
    } else if last {
      "もう一度挑む  [Enter]"
    } else {
      "次の戦いへ  [Enter]"
    },
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}

///|
/// Introduce one rule when it opens.
fn draw_news(canvas : @kit.Canvas, feature : @sim.Feature) -> Unit {
  canvas.modal(alpha=0.6)
  let w = 560.0
  let lines = @kit.wrap(feature_text(feature), w - 116.0)
  let h = 134.0 + lines.length().to_double() * 18.0
  let x = (canvas.width - w) / 2.0
  let y = ((canvas.height - h) / 2.0).round()
  canvas.panel(x, y, w, h, border=@kit.gold)
  let icon = match feature {
    Orders => (30, 11)
    Bonds => (43, 13)
    Slots => (44, 16)
    Interest => (42, 4)
    Reroll => (45, 14)
    Advance => (41, 4)
    Ward => (37, 3)
  }
  canvas.text(x + 90.0, y + 18.0, "新しくできること", color=@kit.dim)
  canvas.text(x + 90.0, y + 40.0, feature_title(feature), color=@kit.gold)
  canvas.tile(icon, x + 24.0, y + 24.0, @kit.gold, size=3.0)
  canvas.text(x + 90.0, y + 68.0, lines.join("\n"))
  canvas.button(
    "news",
    x + w / 2.0 - 100.0,
    y + h - 54.0,
    200.0,
    40.0,
    "わかった  [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
}
