///|
/// The one thing worth telling the player now, and whether it is urgent.
fn ShipGame::hint(self : ShipGame) -> (String, Bool) {
  let voyage = self.voyage
  if voyage.battle is Some(battle) {
    return self.battle_hint(battle)
  }
  let ship = voyage.ship
  match voyage.stage {
    Choose =>
      if voyage.page is Some({ kind: Spoils, .. }) && voyage.column == 0 {
        (
          "二連砲を積みます。クリックするか [1] を押します。",
          false,
        )
      } else if ship.hull * 2 <= ship.max_hull {
        (
          "船体が半分を切っています。船体を直せる選択があれば、先に選びましょう。",
          true,
        )
      } else {
        (
          "1つ選びます。黄色の文字が、払うものと起こることです。",
          false,
        )
      }
    News => ("「海図へ」で、次の行き先を選びます。", false)
    Trade =>
      if ship.hull + @sim.planks * 2 <= ship.max_hull {
        (
          "先に船体を直すと安全です。余った金貨で、動力か大砲を増やしましょう。",
          false,
        )
      } else if ship.spare() == 0 && ship.reactor < ship.gun_need() + 4 {
        (
          "動力を増やすと、盾や機関を大砲と同時に動かせます。関所の通行料に14枚残す手もあります。",
          false,
        )
      } else {
        (
          "買い物がすんだら「店を出る」。使わない大砲は売れます。",
          false,
        )
      }
    Arrived | Sunk =>
      ("「もう一度」で、新しい航路に出ます。", false)
    _ => {
      let ahead = voyage.ways()
      if ahead.length() > 1 && ship.hull * 2 <= ship.max_hull {
        (
          "船体が減っています。入り江や店へ行ける道を選びましょう。",
          true,
        )
      } else if ahead.length() > 1 {
        (
          "光っている場所をクリックすると、下に説明が出ます。その先の道も見て決めましょう。",
          false,
        )
      } else {
        (
          "次の区画へは1本道です。準備ができたら「ここへ進む」。",
          false,
        )
      }
    }
  }
}

///|
/// Crew who could go to a room now.
fn idle_sailor(battle : @sim.Battle) -> Bool {
  battle.ship.crew
  .iter()
  .any(sailor => {
    sailor.up() &&
    sailor.route.length() == 0 &&
    battle.ship.room(sailor.room).calm()
  })
}

///|
fn ShipGame::battle_hint(
  self : ShipGame,
  battle : @sim.Battle,
) -> (String, Bool) {
  let ship = battle.ship
  let foe = battle.foe
  if battle.outcome != Fighting {
    return (
      if self.screen.current() is Over {
        "「もう一度」で、新しい航路に出ます。"
      } else {
        "戦いが終わりました。"
      },
      false,
    )
  }
  if self.hand >= 0 {
    return (
      "\{role_name(ship.crew[self.hand].role)}を送る部屋をクリック。\{role_trait(ship.crew[self.hand].role)}",
      false,
    )
  }
  guard battle.target is Some(target) else {
    return if self.voyage.column == 0 {
      (
        "敵の船の部屋を1つクリックして、狙いを決めます。早く沈めるなら火薬庫、撃たれたくないなら砲室です。",
        false,
      )
    } else {
      (foe_advice(foe.kind) + "部屋を選ぶと始まります。", false)
    }
  }
  if self.crisis_hint(battle) is Some(hint) {
    return hint
  }
  let ready = battle.ready_guns()
  let (all, wait) = battle.full_volley()
  if all.length() == 0 {
    return if ship.room(Guns).calm() {
      (
        "砲に動力が入っていません。左下の「+」で砲へ入れましょう。",
        true,
      )
    } else {
      (
        "砲室が傷ついて、撃てません。砲室にいる乗員が直すと、また撃てます。",
        true,
      )
    }
  }
  if ready.length() > 0 {
    let now = battle.forecast(ready)
    if now.blocked == 0 {
      return (
        "今撃てば全部当たります。「撃つ」[Enter] を押します。",
        false,
      )
    }
    if wait == 0 {
      return if now.damage > 0 {
        (
          "全部の砲がそろいました。盾に\{now.blocked}発止められても、残りが当たります。一斉に撃ちます [Enter]。",
          false,
        )
      } else {
        (
          "このまま撃つと、全部盾で止まります。動力を砲へ回すか、砲を増やす必要があります。",
          true,
        )
      }
    }
    let later = battle.forecast(all, wait~)
    if later.damage > now.damage {
      return (
        "今撃つと盾に\{now.blocked}発止められます。\{seconds(wait)}待ってそろえると、船体を\{later.damage}減らせます。",
        false,
      )
    }
  }
  if self.knows_power() &&
    @sim.powered.iter().any(part => ship.power_problem(part) == "") {
    return (
      "動力が\{ship.spare()}余っています。左下の「+」で部屋に入れましょう。",
      false,
    )
  }
  if foe.dodge() >= 30 && target != Engine {
    return (
      "敵は\{foe.dodge()}%の弾をよけます。機関室に当てると、よけなくなります。",
      false,
    )
  }
  if self.voyage.column == 0 && ready.length() == 0 {
    return (
      "装填を待っています。下の砲の棒がいっぱいになると撃てます。待つ間に、狙いを変えられます。",
      false,
    )
  }
  (
    (if ready.length() == 0 { "装填中です。" } else { "" }) +
    "狙いは\{part_name(target)}。" +
    aim_effect(target),
    false,
  )
}

///|
/// Trouble on board, most urgent first, but only while someone is free to act on
/// it.
fn ShipGame::crisis_hint(
  self : ShipGame,
  battle : @sim.Battle,
) -> (String, Bool)? {
  let ship = battle.ship
  if !self.knows_crew() {
    return None
  }
  for gun in battle.foe.guns {
    if self.knows_power() &&
      gun.aiming() &&
      gun.stats.shell == Torpedo &&
      ship.room(Engine).power < ship.room(Engine).level {
      return Some(
        (
          "魚雷が来ます。盾では止まりません。機関に動力を入れると、よけやすくなります。",
          true,
        ),
      )
    }
  }
  if ship.hull * 4 <= ship.max_hull && battle.escape_problem() == "" {
    return Some(
      (
        "船体が残り\{ship.hull}です。「逃げる」[T] で、戦いをやめて次の区画へ進めます。",
        true,
      ),
    )
  }
  if !idle_sailor(battle) {
    return None
  }
  fn hands(part : @sim.Part) -> Int32 {
    ship.crew
    .iter()
    .filter(sailor => sailor.up() && sailor.bound_for() == part)
    .count()
  }

  for raider in battle.raiders {
    if hands(raider.room) < 2 {
      return Some(
        (
          "\{part_name(raider.room)}に敵がいます。乗員をクリックしてから、その部屋をクリック。2人以上で勝てます。",
          true,
        ),
      )
    }
  }
  for room in ship.rooms {
    if room.fire > 0.0 && hands(room.part) == 0 {
      return Some(
        (
          "\{part_name(room.part)}が燃えています。乗員をクリックしてから、燃えている部屋をクリック。",
          true,
        ),
      )
    }
  }
  for room in ship.rooms {
    if room.hole > 0.0 && hands(room.part) == 0 {
      return Some(
        (
          "\{part_name(room.part)}に水が入っています。乗員を送って穴をふさぎましょう。",
          true,
        ),
      )
    }
  }
  for room in ship.rooms {
    if room.part != Sickbay && room.damage > 0 && hands(room.part) == 0 {
      return Some(
        (
          "\{part_name(room.part)}が壊れて、働きが落ちています。乗員を送ると直ります。",
          true,
        ),
      )
    }
  }
  None
}

///|
/// Explain the result by what cost the most hull.
fn ShipGame::review(self : ShipGame) -> Array[String] {
  let voyage = self.voyage
  let taken = voyage.taken
  let mut worst = 0
  for i, amount in taken {
    if amount > taken[worst] {
      worst = i
    }
  }
  let cause = @sim.causes[worst]
  let record = "勝った戦い \{voyage.won}、逃げた戦い \{voyage.fled}。"
  if voyage.stage == Arrived {
    [
      "黒い大船を破り、港に着きました。残った船体は \{voyage.ship.hull} / \{voyage.ship.max_hull}。",
      record,
      "いちばん船体を減らしたのは\{cause_name(cause)}(-\{taken[worst]})です。次は手ごわい船のいる道にも挑めます。",
    ]
  } else {
    let foe = match voyage.battle {
      Some(battle) => foe_name(battle.foe.kind)
      None => ""
    }
    [
      "区画\{voyage.column + 1}で、\{foe}に沈められました。",
      record,
      "いちばん船体を減らしたのは\{cause_name(cause)}(-\{taken[worst]})です。",
      if cause == Shells && !self.knows_power() {
        "敵が撃つ前に砲室へ当てて、装填を遅らせましょう。壊れた部屋には、早めに乗員を送ります。"
      } else {
        cause_advice(cause)
      },
    ]
  }
}
