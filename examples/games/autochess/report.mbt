///|
/// Dim what is behind and draw a box in the middle. Unlike the window of the
/// kit, its title is left to the caller. Returns its top left corner.
fn open_box(
  canvas : @kit.Canvas,
  w : Double,
  h : Double,
  border : Int32,
  dim : Double,
) -> (Double, Double) {
  canvas.modal(alpha=dim)
  let x = (canvas.width - w) / 2.0
  let y = ((canvas.height - h) / 2.0).round()
  canvas.panel(x, y, w, h, border~)
  (x, y)
}

///|
/// What each unit did, why a lost battle was lost, and what comes next.
fn Autochess::draw_report(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  guard campaign.battle is Some(battle) else { return }
  let won = campaign.harm == 0
  let ours = battle.team(Ours)
  let w = 700.0
  let lines = self.report_lines(ours, w - 60.0)
  let table = ours.length().to_double() * 42.0
  let h = 178.0 + table + lines.length().to_double() * 20.0
  let color = if won { @kit.gold } else { @kit.bad }
  let (x, y) = open_box(canvas, w, h, color, 0.72)
  canvas.text(
    x + 30.0,
    y + 18.0,
    "第\{campaign.round}戦 \{if won { "勝ち" } else { "負け" }}",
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
  let ends = campaign.health == 0 || (won && campaign.round == @sim.last_round)
  if !ends {
    canvas.text(x + 30.0, top + 6.0, self.next_income(), color=@kit.gold)
  }
  self.draw_ways_on(canvas, x, y + h - 58.0, w, ends)
}

///|
/// Who did most in a battle won, or why it was lost.
fn Autochess::report_lines(
  self : Autochess,
  ours : Array[@sim.Fighter],
  width : Double,
) -> Array[String] {
  if self.campaign.harm == 0 {
    let best = ours.fold(init=ours[0], (best, fighter) => {
      if fighter.dealt + fighter.healed > best.dealt + best.healed {
        fighter
      } else {
        best
      }
    })
    return ["いちばん働いたのは\{kind_name(best.kind)}です。"]
  }
  let lines : Array[String] = []
  for clue in self.clues {
    lines.append(@kit.wrap("・" + clue_text(clue), width))
  }
  if self.campaign.rematches > 0 {
    lines.push(
      "・再戦を選ぶと、減った耐久は元に戻ります。",
    )
  }
  lines
}

///|
/// The income this battle brings, part by part.
fn Autochess::next_income(self : Autochess) -> String {
  let campaign = self.campaign
  let won = campaign.harm == 0
  let income = campaign.income(won, campaign.gold)
  let extra = if won { "勝ち" } else { "立て直し" }
  let interest = if campaign.open(Interest) {
    " +利子\{income.interest}"
  } else {
    ""
  }
  let repay = if income.repay > 0 { " -返済\{income.repay}" } else { "" }
  "次の収入  基本\{income.base} +\{extra}\{income.outcome}\{interest}\{repay} = \{income.total()}金"
}

///|
/// Fight again or go on. `ends` says that the run is over.
fn Autochess::draw_ways_on(
  self : Autochess,
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  ends : Bool,
) -> Unit {
  let campaign = self.campaign
  if campaign.harm > 0 && campaign.rematches > 0 {
    canvas.button(
      "rematch",
      x + 30.0,
      y,
      310.0,
      42.0,
      "並べ直して再戦 (あと\{campaign.rematches}回)  [R]",
      hotkey=Char('R'),
      color=0x7a6426,
    )
  }
  canvas.button(
    "proceed",
    x + w - 280.0,
    y,
    250.0,
    42.0,
    if ends {
      "結果を見る  [Enter]"
    } else if campaign.round == @sim.last_round {
      "もう一度挑む  [Enter]"
    } else {
      "次の戦いへ  [Enter]"
    },
    hotkey=Enter,
    color=go_on,
  )
}

///|
/// Introduce one rule when it opens.
fn draw_news(canvas : @kit.Canvas, feature : @sim.Feature) -> Unit {
  let w = 560.0
  let lines = @kit.wrap(feature_text(feature), w - 116.0)
  let h = 134.0 + lines.length().to_double() * 18.0
  let (x, y) = open_box(canvas, w, h, @kit.gold, 0.6)
  canvas.text(x + 90.0, y + 18.0, "新しくできること", color=@kit.dim)
  canvas.text(x + 90.0, y + 40.0, feature_title(feature), color=@kit.gold)
  canvas.tile(feature_icon(feature), x + 24.0, y + 24.0, @kit.gold, size=3.0)
  canvas.text(x + 90.0, y + 68.0, lines.join("\n"))
  canvas.button(
    "news",
    x + w / 2.0 - 100.0,
    y + h - 54.0,
    200.0,
    40.0,
    "わかった  [Enter]",
    hotkey=Enter,
    color=go_on,
  )
}
