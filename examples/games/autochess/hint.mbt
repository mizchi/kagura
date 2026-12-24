///|
/// The one thing worth telling the player now.
fn Autochess::hint(self : Autochess) -> String {
  match self.campaign.phase {
    Prepare => self.preparing_hint()
    Fight => self.fighting_hint()
    _ => "結果を見て、次に進みます。"
  }
}

///|
fn Autochess::preparing_hint(self : Autochess) -> String {
  let campaign = self.campaign
  if self.held_unit() is Some(unit) {
    return self.placing_hint(unit)
  }
  let fielded = campaign.fielded().length()
  let room = campaign.slots - fielded
  let waiting = campaign.units.length() - fielded
  if campaign.units.length() == 0 {
    return if campaign.can_fight() {
      "金がなく、兵もいません。この戦いはあきらめて、次の収入を待ちます。"
    } else {
      "まず兵を買います。下の札をクリックしてください。剣士か盾兵と、弓兵を選ぶと戦いやすくなります。"
    }
  }
  if room > 0 && waiting > 0 {
    return "控えの兵をクリックして、盤の左側に置きます。あと\{room}体並べられます。"
  }
  if room > 0 && campaign.can_buy() {
    return "あと\{room}体並べられます。店で兵を買って増やしましょう。"
  }
  for i, offer in campaign.shop {
    if offer is Some(kind) &&
      campaign.copies(kind, 1) == 2 &&
      campaign.buy_problem(i) == "" {
      return "店の\{kind_name(kind)}を買うと3体そろい、★2になります。"
    }
  }
  // A merged unit left on the bench is worth more than a plain one in play.
  let weakest = campaign
    .fielded()
    .iter()
    .fold(init=9, (low, unit) => low.min(unit.stars))
  for unit in campaign.units {
    if unit.place is Bench(_) && unit.stars > weakest {
      return "控えに★\{unit.stars}の\{kind_name(unit.kind)}がいます。盤の兵に重ねると、入れ替えられます。"
    }
  }
  self.threat_hint().unwrap_or_else(() => self.spending_hint())
}

///|
fn Autochess::placing_hint(self : Autochess, unit : @sim.Recruit) -> String {
  let campaign = self.campaign
  let name = kind_name(unit.kind)
  if unit.place is Bench(_) && campaign.fielded().length() >= campaign.slots {
    "盤の兵に重ねると、\{name}と入れ替わります。並べられるのは\{campaign.slots}体までです。"
  } else if unit.kind.is_ranged() {
    "\{name}を置くマスをクリック。遠くから戦う兵なので、左寄りの後ろが向いています。"
  } else {
    "\{name}を置くマスをクリック。近くで戦う兵なので、右寄りの前が向いています。"
  }
}

///|
/// The board is set: spend, save or fight.
fn Autochess::spending_hint(self : Autochess) -> String {
  let campaign = self.campaign
  if campaign.round == 1 {
    return "準備ができました。右下の「戦う」[Space] で始まります。敵は右側の2体です。"
  }
  let worst = @sim.harm_from(campaign.enemy().posts.length())
  if campaign.health <= worst && campaign.gold >= 3 {
    return "耐久が残り\{campaign.health}です。負けると終わる恐れがあるので、ためた金も使って隊を強くします。"
  }
  if campaign.open(Slots) &&
    campaign.slot_cost() is Some(cost) &&
    campaign.gold >= cost {
    return "\{cost}金で枠を増やせます。控えの兵がいれば、すぐに並べられます。"
  }
  if campaign.open(Interest) && self.gold_to_interest() is Some(1) {
    return "あと1金残すと、次の収入が1増えます。兵を売るか、使う額を1減らすと届きます。"
  }
  if campaign.gold >= 6 && !campaign.open(Interest) {
    return "金が残っています。同じ兵を集めておくと、3体で★2になります。"
  }
  "準備ができたら「戦う」[Space]。\{theme_advice(campaign.enemy().theme)}"
}

///|
/// Gold missing for one more interest, or None at the cap.
fn Autochess::gold_to_interest(self : Autochess) -> Int32? {
  let gold = self.campaign.gold
  if gold >= @sim.interest_step * @sim.interest_cap {
    None
  } else {
    Some(@sim.interest_step - gold % @sim.interest_step)
  }
}

///|
/// Warn about the formation as it stands, using the aim the enemy will take.
fn Autochess::threat_hint(self : Autochess) -> String? {
  let battle = self.campaign.muster()
  let ours = battle.living(Ours)
  for foe in battle.living(Theirs) {
    guard battle.first_target(foe) is Some(target) else { continue }
    let caught = ours
      .filter(ally => foe.kind.covers(target.cell, ally.cell))
      .length()
    match foe.kind {
      Flame if caught >= 2 =>
        return Some(
          "敵の炎術師が、隣り合った\{caught}体をまとめて狙っています。斜めにずらすと、燃え移りません。",
        )
      Cannon if caught >= 3 =>
        return Some(
          "敵の砲手が、上から\{@sim.grid.place(target.cell).1 + 1}段目に並んだ\{caught}体を狙っています。段を分けると被害が減ります。",
        )
      Shadow if target.kind.is_ranged() =>
        return Some(
          "敵の忍びが、いちばん遠い\{kind_name(target.kind)}へ飛んできます。左端に盾兵か剣士を置くと、代わりに受けられます。",
        )
      _ => ()
    }
  }
  None
}

///|
fn Autochess::fighting_hint(self : Autochess) -> String {
  let campaign = self.campaign
  guard campaign.battle is Some(battle) else { return "" }
  match self.aiming {
    Some(Bolt) =>
      return "落雷を落とすマスをクリック。枠の中の敵に当たります。狙う間、戦いはゆっくり進みます。"
    Some(Ward) =>
      return "守るマスをクリック。枠の中の味方を治し、しばらくダメージを半分にします。"
    None => ()
  }
  if !campaign.open(Orders) {
    return "戦いは自動で進みます。相手を全員倒せば勝ちです。「速さ」[F] で早送りできます。"
  }
  if battle.order is Some(_) {
    return "指揮官の技は使いました。あとは兵に任せます。「速さ」[F] で早送りできます。"
  }
  for foe in battle.living(Theirs) {
    if foe.charging > 0 && foe.kind is (Flame | Cannon | Warlord) {
      return "敵の\{kind_name(foe.kind)}が構えています。「落雷」[Q] を当てると、止められます。"
    }
  }
  "「落雷」[Q] は1戦に1回。敵が固まった所か、構えている敵に使うと効きます。"
}

///|
/// Explain the run by the round that cost the most.
fn Autochess::review(self : Autochess) -> Array[String] {
  let campaign = self.campaign
  let mut worst = 0
  for i, loss in campaign.losses {
    if loss > campaign.losses[worst] {
      worst = i
    }
  }
  let harm = campaign.losses[worst]
  if campaign.phase == Cleared {
    let lines = [
      "12の隊すべてに勝ちました。隊の耐久 \{campaign.health} / \{@sim.start_health}。",
    ]
    lines.push(
      if harm == 0 {
        "一度も負けていません。"
      } else {
        "いちばん苦しかったのは第\{worst + 1}戦(耐久 -\{harm})です。"
      },
    )
    let best = campaign.units
      .iter()
      .fold(init=0, (top, unit) => top.max(unit.stars))
    lines.push(
      "いちばん育った兵は★\{best}でした。次は、別の特性の組み合わせで試せます。",
    )
    return lines
  }
  let lines = [
    "第\{campaign.round}戦「\{theme_name(campaign.enemy().theme)}」で、隊の耐久が0になりました。",
  ]
  if worst + 1 != campaign.round {
    lines.push(
      "いちばん多く減ったのは第\{worst + 1}戦(耐久 -\{harm})です。",
    )
  }
  for clue in self.clues {
    lines.push(clue_text(clue))
  }
  lines
}
