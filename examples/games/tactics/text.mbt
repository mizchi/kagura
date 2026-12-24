///|
fn unit_name(kind : @sim.UnitKind) -> String {
  match kind {
    Infantry => "歩兵"
    Rocketeer => "対戦車兵"
    Tank => "戦車"
    Cannon => "砲"
  }
}

///|
/// Two short lines for the side panel.
fn unit_trait(kind : @sim.UnitKind) -> String {
  match kind {
    Infantry => "建物を占領できる\n戦車にはほぼ無力"
    Rocketeer => "占領もできる\n戦車と砲に強い"
    Tank => "速くて歩兵に強い\n山に入れない"
    Cannon => "2〜3マス先を撃つ\n動いた番は撃てない"
  }
}

///|
/// One line for a factory button, at most nine wide characters.
fn unit_use(kind : @sim.UnitKind) -> String {
  match kind {
    Infantry => "占領する"
    Rocketeer => "戦車を倒す"
    Tank => "歩兵を倒す"
    Cannon => "離れて撃つ"
  }
}

///|
fn terrain_name(terrain : @sim.Terrain) -> String {
  match terrain {
    Plain => "平地"
    Forest => "森"
    Mountain => "山"
    River => "川"
    Bridge => "橋"
    House => "家"
    Factory => "工場"
    Base => "本陣"
  }
}

///|
fn terrain_note(terrain : @sim.Terrain) -> String {
  match terrain {
    Plain | Bridge => "守りはありません"
    Forest => "受けるダメージ -1\n戦車と砲は遅くなる"
    Mountain => "受けるダメージ -2\n戦車と砲は入れない"
    River => "どの部隊も渡れない"
    House => "受けるダメージ -1\n持ち主に資金が入る"
    Factory => "受けるダメージ -1\n持ち主が部隊を作る"
    Base => "受けるダメージ -2\n取られると負け"
  }
}

///|
fn map_title(stage : Int32) -> String {
  match stage {
    0 => "地図1  歩兵"
    1 => "地図2  工場と戦車"
    _ => "地図3  砲と対戦車兵"
  }
}

///|
/// The line that always answers "what now?".
fn Tactics::hint(self : Tactics) -> String {
  let world = self.world
  if world.winner is Some(_) {
    return "決着がつきました。"
  }
  if world.turn == Red {
    return match self.reel.queue.get(0) {
      Some(event) => self.narrate(event)
      None => "敵の番です。"
    }
  }
  match self.focus {
    Picked(unit, reach) => self.hint_picked(unit, reach)
    Placed(unit, _, cell, target) => self.hint_placed(unit, cell, target)
    Shop(_) => self.hint_shop()
    Foe(foe) =>
      if foe.kind == Cannon {
        "赤いマスが、この敵の砲の届く範囲です。隣に立てば撃たれず、反撃もされません。"
      } else {
        "赤いマスが、この敵が次の番に攻撃できる範囲です。外で待てば、先に攻撃できるのはあなたです。"
      }
    _ => self.hint_idle()
  }
}

///|
/// Say what the enemy is doing while it does it.
fn Tactics::narrate(self : Tactics, event : @sim.Event) -> String {
  fn who(id : Int32) -> String {
    match self.reel.find(id) {
      Some(actor) => owner_name(actor.side) + unit_name(actor.kind)
      None => "部隊"
    }
  }

  match event {
    Moved(id, _) => who(id) + "が動きます。"
    Struck(from, to, damage, false) =>
      "\{who(from)}が、\{who(to)}を攻撃。ダメージ \{damage}。"
    Struck(from, _, damage, true) =>
      "\{who(from)}が反撃。ダメージ \{damage}。"
    Fell(id) => who(id) + "が倒されました。"
    Claimed(id, cell, left) =>
      "\{who(id)}が\{terrain_name(self.world.terrain[cell])}を占領しています。残り \{left}。"
    Taken(_, cell, _) =>
      "敵が\{terrain_name(self.world.terrain[cell])}を占領しました。"
    Built(_, kind, _, _) =>
      "敵が工場で\{unit_name(kind)}を作りました。"
    Began(_, _) | Repaired(_, _) =>
      "敵の番です。「速さ」[F] で早送りできます。"
  }
}

///|
fn Tactics::hint_idle(self : Tactics) -> String {
  let world = self.world
  let home = world.base(Blue)
  if world.unit_at(home) is Some(foe) &&
    foe.side == Red &&
    world.claims[home] < @sim.full_claim {
    return "敵が本陣を占領しています。残り \{world.claims[home]} です。今すぐ攻撃してください。耐久が減ると、占領も遅くなります。"
  }
  if world.unit_at(home) is None &&
    world
    .army(Red)
    .iter()
    .any(foe => foe.kind.stats().foot && world.reach(foe).can_stop(home)) {
    return "敵の歩兵が、次の番に本陣へ届きます。本陣の上に部隊を1体置けば、入れません。"
  }
  let ready = self.ready().length()
  if ready == 0 {
    if self.can_shop() {
      return "資金が \{world.gold(Blue)} あります。青い工場をクリックすると、部隊を作れます。"
    }
    return "全部の部隊が動きました。「ターン終了」[Space] で敵の番になります。"
  }
  if world.turns_left() <= 2 {
    return "残り\{world.turns_left()}ターン。終わった時に家の多い方が勝ちです。いまは、あなた \{world.houses(Blue)}、敵 \{world.houses(Red)}。"
  }
  self.lesson(ready)
}

///|
/// What this turn of this map is good for learning.
fn Tactics::lesson(self : Tactics, ready : Int32) -> String {
  let world = self.world
  match (self.stage, world.round) {
    (0, 1) if ready == world.army(Blue).length() =>
      "前に出ている敵を、2体で続けて攻撃すると倒せます。青い歩兵を1体クリックしてください。"
    (0, 1) if world.army(Red).length() < 3 =>
      "1体倒しました。残りの歩兵は、近くの家へ動かして「占領」しましょう。次の番も続けると取れます。"
    (0, 1) =>
      "続けて、別の青い歩兵をクリックしてください。弱った敵を攻撃すると、反撃も弱くなります。"
    (0, 2) =>
      "敵をクリックすると、次の番に届く範囲が見えます。弱った味方は、その外か森に置きましょう。"
    (0, _) =>
      "敵を全滅させるか、右端の赤い本陣で「占領」を2回すると勝ちです。"
    (1, 1) =>
      "歩兵で近くの家を占領しましょう。家1つにつき、毎ターン \{@sim.income} の資金が入ります。"
    (1, 2) if self.can_shop() =>
      "青い工場で部隊を作れます。戦車(400)は、歩兵をほぼ一撃で倒します。"
    (1, 3) =>
      "弱った部隊は、自分の家や工場の上で番を始めると、耐久が \{@sim.repair} 戻ります。"
    (2, 1) =>
      "砲は、動かずに2〜3マス先を撃ちます。反撃はされません。歩兵や戦車の後ろに置きましょう。"
    (2, 2) =>
      "戦車には対戦車兵、対戦車兵には歩兵が効きます。部隊をクリックすると、相性が数で出ます。"
    _ =>
      if self.can_shop() {
        "動ける部隊は \{ready} 体。資金は \{world.gold(Blue)} あり、工場で部隊を作れます。"
      } else {
        "動ける部隊は \{ready} 体。先に攻撃した方が有利です。届く敵がいるか、1体ずつ確かめましょう。"
      }
  }
}

///|
/// An own factory is free and something on the market is affordable.
fn Tactics::can_shop(self : Tactics) -> Bool {
  let world = self.world
  for cell, ground in world.terrain {
    if ground == Factory &&
      world.stage.market
      .iter()
      .any(kind => world.build_problem(kind, cell) == "") {
      return true
    }
  }
  false
}

///|
fn Tactics::hint_picked(
  self : Tactics,
  unit : @sim.Troop,
  reach : @sim.Reach,
) -> String {
  let world = self.world
  let foes = world
    .army(Red)
    .filter(foe => self.approach(unit, reach, foe) is Some(_))
  if foes.length() > 0 {
    return if unit.kind == Cannon {
      "赤い枠の敵を、ここから撃てます。動くと、この番は撃てません。"
    } else {
      "赤い枠の敵に届きます。敵をクリックすると、そばへ動き、攻撃の結果が数で出ます。"
    }
  }
  if unit.kind == Cannon {
    return "撃てる敵はいません。次の番に2〜3マス先を狙える所へ、動かしておきましょう。"
  }
  if unit.kind.stats().foot &&
    reach.cells.iter().any(cell => world.can_capture(unit, cell)) {
    return "水色のマスへ動けます。白や赤の建物の上へ動かすと、占領できます。"
  }
  if self.stage == 0 {
    "水色のマスへ動けます。行動を決めるまでは、取り消して選びなおせます。"
  } else {
    "水色のマスへ動けます。赤い三角のあるマスは、次の番に敵の攻撃が届きます。"
  }
}

///|
fn Tactics::hint_placed(
  self : Tactics,
  unit : @sim.Troop,
  cell : Int32,
  target : @sim.Troop?,
) -> String {
  let world = self.world
  match target {
    Some(target) => {
      let forecast = world.forecast(unit, cell, target)
      if forecast.dealt == 0 {
        return "この攻撃では、ダメージを与えられません。ほかの敵を選ぶか、「待機」にしましょう。"
      }
      if forecast.kills {
        return "この攻撃で倒せます。反撃はありません。「攻撃」[A] で決定です。"
      }
      let more = if world.targets(unit, cell).length() > 1 {
        "ほかの赤い枠の敵も選べます。"
      } else {
        ""
      }
      if forecast.taken == 0 {
        return "\{forecast.dealt} 与えて、反撃は受けません。「攻撃」[A] で決定です。\{more}"
      }
      "\{forecast.dealt} 与えて、反撃で \{forecast.taken} 受けます。よければ「攻撃」[A] です。\{more}"
    }
    None =>
      if world.can_capture(unit, cell) {
        let left = (self.claim_left(unit, cell) - unit.hp).max(0)
        if left == 0 {
          "「占領」[C] を押すと、この\{terrain_name(world.terrain[cell])}があなたのものになります。"
        } else {
          "「占領」[C] を押すと、残りが耐久の分だけ減って \{left} になります。次の番も続けると取れます。"
        }
      } else if unit.kind == Cannon && cell != unit.cell {
        "砲は、動いた番には撃てません。「待機」[W] で決めるか、「取り消す」[Esc] で戻せます。"
      } else {
        "ここでよければ「待機」[W]。「取り消す」[Esc] で、動く前に戻せます。"
      }
  }
}

///|
/// Capture work left if this unit works on `cell`: moving in starts afresh.
fn Tactics::claim_left(
  self : Tactics,
  unit : @sim.Troop,
  cell : Int32,
) -> Int32 {
  if unit.cell == cell {
    self.world.claims[cell]
  } else {
    @sim.full_claim
  }
}

///|
fn Tactics::hint_shop(self : Tactics) -> String {
  let world = self.world
  let foes = world.army(Red)
  fn count(kind : @sim.UnitKind) -> Int32 {
    foes.iter().filter(foe => foe.kind == kind).count()
  }

  let (kind, why) = if self.stage == 2 && count(Tank) >= 2 {
    (@sim.UnitKind::Rocketeer, "敵の戦車が\{count(Tank)}台います。")
  } else if count(Infantry) + count(Rocketeer) > count(Tank) + count(Cannon) {
    (Tank, "敵は歩兵が多めです。")
  } else {
    return "資金は次の番に残せます。作った部隊は、次の番から動けます。"
  }
  let short = kind.stats().cost - world.gold(Blue)
  if short <= 0 {
    return "\{why}\{unit_name(kind)}がよく効きます。作った部隊は、次の番から動けます。"
  }
  if short <= world.houses(Blue) * @sim.income {
    return "\{why}よく効く\{unit_name(kind)}まで、あと \{short}。何も作らずに待てば、次の番に作れます。"
  }
  "\{why}よく効く\{unit_name(kind)}まで、あと \{short} 足りません。家を増やすと早くたまります。"
}

///|
/// Explain the result, then name the next thing to try.
fn Tactics::review(self : Tactics) -> Array[String] {
  let world = self.world
  guard world.winner is Some((winner, reason)) else { return [] }
  let (mine, theirs) = (world.tally(Blue), world.tally(Red))
  let (houses, foe_houses) = (world.houses(Blue), world.houses(Red))
  if winner == Blue {
    let how = match reason {
      BaseTaken =>
        "\{world.round}ターン目に、敵の本陣を占領しました。"
      Wiped => "\{world.round}ターン目に、敵を全滅させました。"
      Houses =>
        "期限まで戦い、家の数で勝ちました。あなた \{houses}、敵 \{foe_houses}。"
      Strength =>
        "期限まで戦い、家は同じ数。残った部隊の強さで勝ちました。"
    }
    let next = match self.stage {
      0 =>
        "次の地図では、家から資金が入り、工場で部隊を作れます。"
      1 =>
        "次の地図では、離れて撃つ砲と、戦車に強い対戦車兵が加わります。"
      _ =>
        "3枚の地図をすべて勝ちました。先に動く番と後に動く番を替えると、違う戦いになります。"
    }
    return [
      how,
      "倒した敵 \{theirs.lost}体、失った味方 \{mine.lost}体。",
      next,
    ]
  }
  match reason {
    BaseTaken =>
      [
        "\{world.round}ターン目に、本陣を占領されました。",
        "敵の歩兵が近づいたら、本陣の上に部隊を1体置きましょう。それだけで占領されません。",
      ]
    Wiped =>
      [
        "\{world.round}ターン目に、味方が全滅しました。倒した敵は \{theirs.lost}体です。",
        if self.stage == 0 {
          "ばらばらに攻めず、同じ敵を2体で続けて攻撃しましょう。1体ずつ減らせます。"
        } else if mine.taken < 2 {
          "占領した建物は \{mine.taken}つでした。先に家を取ると、作れる部隊が増えます。"
        } else {
          "敵をクリックして届く範囲を見て、その外で待ちましょう。先に攻撃できます。"
        },
      ]
    Houses =>
      [
        "期限になり、家の数で負けました。あなた \{houses}、敵 \{foe_houses}。",
        "残り3ターンを切ったら、敵の家へ歩兵を送るか、占領中の敵を攻撃しましょう。",
      ]
    Strength =>
      [
        "期限になり、家は同じ数。残った部隊の強さで負けました。",
        "家が1つ多ければ勝ちでした。残り3ターンを切ったら、歩兵を家へ送りましょう。",
      ]
  }
}

///|
/// Refusal while a tried move still waits for its order.
let undecided : String = "先に、この部隊の行動を選んでください。「待機」[W] で決定、「取り消す」[Esc] で戻せます。"
