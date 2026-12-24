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
        tip(
          "二連砲を積みます。クリックするか [1] を押します。",
        )
      } else if ship.hull * 2 <= ship.max_hull {
        urgent(
          "船体が半分を切っています。船体を直せる選択があれば、先に選びましょう。",
        )
      } else {
        tip(
          "1つ選びます。黄色の文字が、払うものと起こることです。",
        )
      }
    News => tip("「海図へ」で、次の行き先を選びます。")
    Trade =>
      if ship.hull + @sim.planks * 2 <= ship.max_hull {
        tip(
          "先に船体を直すと安全です。余った金貨で、動力か大砲を増やしましょう。",
        )
      } else if ship.spare() == 0 && ship.reactor < ship.gun_need() + 4 {
        tip(
          "動力を増やすと、盾や機関を大砲と同時に動かせます。関所の通行料に14枚残す手もあります。",
        )
      } else {
        tip(
          "買い物がすんだら「店を出る」。使わない大砲は売れます。",
        )
      }
    Arrived | Sunk => tip(again)
    Chart | Fight => {
      let choice = voyage.ways().length() > 1
      if choice && ship.hull * 2 <= ship.max_hull {
        urgent(
          "船体が減っています。入り江や店へ行ける道を選びましょう。",
        )
      } else if choice {
        tip(
          "光っている場所をクリックすると、下に説明が出ます。その先の道も見て決めましょう。",
        )
      } else {
        tip(
          "次の区画へは1本道です。準備ができたら「ここへ進む」。",
        )
      }
    }
  }
}

///|
let again : String = "「もう一度」で、新しい航路に出ます。"

///|
fn tip(text : String) -> (String, Bool) {
  (text, false)
}

///|
fn urgent(text : String) -> (String, Bool) {
  (text, true)
}

///|
fn ShipGame::battle_hint(
  self : ShipGame,
  battle : @sim.Battle,
) -> (String, Bool) {
  if battle.outcome != Fighting {
    return tip(
      if self.screen.current() is Over {
        again
      } else {
        "戦いが終わりました。"
      },
    )
  }
  if battle.ship.crew.get(self.hand) is Some({ role, .. }) {
    return tip(
      "\{role_name(role)}を送る部屋をクリック。\{role_trait(role)}",
    )
  }
  guard battle.target is Some(target) else {
    return tip(
      if self.voyage.column == 0 {
        "敵の船の部屋を1つクリックして、狙いを決めます。早く沈めるなら火薬庫、撃たれたくないなら砲室です。"
      } else {
        foe_advice(battle.foe.kind) + "部屋を選ぶと始まります。"
      },
    )
  }
  if self.knows_crew() {
    if self.danger_hint(battle) is Some(text) {
      return urgent(text)
    }
    if idle_sailor(battle) && repair_hint(battle) is Some(text) {
      return urgent(text)
    }
  }
  if volley_hint(battle) is Some(hint) {
    return hint
  }
  tip(self.aim_hint(battle, target))
}

///|
/// What firing now would do, unless there is only waiting for the guns.
fn volley_hint(battle : @sim.Battle) -> (String, Bool)? {
  let ready = battle.ready_guns()
  let (all, wait) = battle.full_volley()
  if all.length() == 0 {
    return Some(
      urgent(
        if battle.ship.room(Guns).calm() {
          "砲に動力が入っていません。左下の「+」で砲へ入れましょう。"
        } else {
          "砲室が傷ついて、撃てません。砲室にいる乗員が直すと、また撃てます。"
        },
      ),
    )
  }
  if ready.length() == 0 {
    return None
  }
  let now = battle.forecast(ready)
  if now.blocked == 0 {
    return Some(
      tip(
        "今撃てば全部当たります。「撃つ」[Enter] を押します。",
      ),
    )
  }
  if wait == 0 {
    return Some(
      if now.damage > 0 {
        tip(
          "全部の砲がそろいました。盾に\{now.blocked}発止められても、残りが当たります。一斉に撃ちます [Enter]。",
        )
      } else {
        urgent(
          "このまま撃つと、全部盾で止まります。動力を砲へ回すか、砲を増やす必要があります。",
        )
      },
    )
  }
  let later = battle.forecast(all, wait~)
  if later.damage <= now.damage {
    return None
  }
  Some(
    tip(
      "今撃つと盾に\{now.blocked}発止められます。\{seconds(wait)}待ってそろえると、船体を\{later.damage}減らせます。",
    ),
  )
}

///|
/// While the guns load: spare power, or what the present target is good for.
fn ShipGame::aim_hint(
  self : ShipGame,
  battle : @sim.Battle,
  target : @sim.Part,
) -> String {
  let ship = battle.ship
  let dodge = battle.foe.dodge()
  let loading = battle.ready_guns().length() == 0
  if self.knows_power() &&
    @sim.powered.iter().any(part => ship.power_problem(part) == "") {
    "動力が\{ship.spare()}余っています。左下の「+」で部屋に入れましょう。"
  } else if dodge >= 30 && target != Engine {
    "敵は\{dodge}%の弾をよけます。機関室に当てると、よけなくなります。"
  } else if self.voyage.column == 0 && loading {
    "装填を待っています。下の砲の棒がいっぱいになると撃てます。待つ間に、狙いを変えられます。"
  } else {
    (if loading { "装填中です。" } else { "" }) +
    "狙いは\{part_name(target)}。" +
    aim_effect(target)
  }
}

///|
/// A torpedo on its way, or a hull that calls for flight. The answer to both is
/// on the power panel, so there is nothing to say before the player has it.
fn ShipGame::danger_hint(self : ShipGame, battle : @sim.Battle) -> String? {
  guard self.knows_power() else { return None }
  let ship = battle.ship
  let engine = ship.room(Engine)
  if engine.power < engine.level &&
    battle.foe.guns
    .iter()
    .any(gun => gun.aiming() && gun.stats.shell == Torpedo) {
    Some(
      "魚雷が来ます。盾では止まりません。機関に動力を入れると、よけやすくなります。",
    )
  } else if ship.hull * 4 <= ship.max_hull && battle.escape_problem() == "" {
    Some(
      "船体が残り\{ship.hull}です。「逃げる」[T] で、戦いをやめて次の区画へ進めます。",
    )
  } else {
    None
  }
}

///|
/// Somebody has nothing to do now.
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
/// The room that needs hands most and has not got them.
fn repair_hint(battle : @sim.Battle) -> String? {
  let ship = battle.ship
  fn hands(part : @sim.Part) -> Int32 {
    ship.crew
    .iter()
    .filter(sailor => sailor.up() && sailor.bound_for() == part)
    .count()
  }

  if battle.raiders.iter().find_first(raider => hands(raider.room) < 2)
    is Some(raider) {
    return Some(
      "\{part_name(raider.room)}に敵がいます。乗員をクリックしてから、その部屋をクリック。2人以上で勝てます。",
    )
  }
  let alone = ship.rooms.filter(room => hands(room.part) == 0)
  if alone.iter().find_first(room => room.fire > 0.0) is Some(room) {
    Some(
      "\{part_name(room.part)}が燃えています。乗員をクリックしてから、燃えている部屋をクリック。",
    )
  } else if alone.iter().find_first(room => room.hole > 0.0) is Some(room) {
    Some(
      "\{part_name(room.part)}に水が入っています。乗員を送って穴をふさぎましょう。",
    )
  } else if alone
    .iter()
    .find_first(room => room.part != Sickbay && room.damage > 0)
    is Some(room) {
    Some(
      "\{part_name(room.part)}が壊れて、働きが落ちています。乗員を送ると直ります。",
    )
  } else {
    None
  }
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
  let loss = "いちばん船体を減らしたのは\{cause_name(cause)}(-\{taken[worst]})です。"
  let record = "勝った戦い \{voyage.won}、逃げた戦い \{voyage.fled}。"
  if voyage.stage == Arrived {
    [
      "黒い大船を破り、港に着きました。残った船体は \{voyage.ship.hull} / \{voyage.ship.max_hull}。",
      record,
      loss + "次は手ごわい船のいる道にも挑めます。",
    ]
  } else {
    let foe = match voyage.battle {
      Some(battle) => foe_name(battle.foe.kind)
      None => ""
    }
    [
      "区画\{voyage.column + 1}で、\{foe}に沈められました。",
      record,
      loss,
      if cause == Shells && !self.knows_power() {
        "敵が撃つ前に砲室へ当てて、装填を遅らせましょう。壊れた部屋には、早めに乗員を送ります。"
      } else {
        cause_advice(cause)
      },
    ]
  }
}
