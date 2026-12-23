///|
fn build_id(kind : @sim.TowerKind) -> String {
  match kind {
    Bow => "build_bow"
    Cannon => "build_cannon"
    Frost => "build_frost"
  }
}

///|
fn tower_name(kind : @sim.TowerKind) -> String {
  match kind {
    Bow => "弓"
    Cannon => "砲"
    Frost => "氷"
  }
}

///|
fn tower_trait(kind : @sim.TowerKind) -> String {
  match kind {
    Bow => "1体を速く撃つ"
    Cannon => "まとめて爆破する"
    Frost => "周りを遅くする"
  }
}

///|
fn tower_icon(kind : @sim.TowerKind) -> (Int32, Int32) {
  match kind {
    Bow => (38, 5)
    Cannon => (45, 9)
    Frost => (36, 11)
  }
}

///|
fn tower_color(kind : @sim.TowerKind) -> Int32 {
  match kind {
    Bow => 0xffd9a0
    Cannon => 0xff9f5a
    Frost => 0x9fe3ff
  }
}

///|
fn enemy_name(kind : @sim.EnemyKind) -> String {
  match kind {
    Goblin => "小鬼"
    Rat => "ネズミ"
    Wolf => "狼"
    Knight => "騎士"
    Ogre => "大将"
  }
}

///|
fn enemy_icon(kind : @sim.EnemyKind) -> (Int32, Int32) {
  match kind {
    Goblin => (27, 2)
    Rat => (31, 8)
    Wolf => (31, 7)
    Knight => (28, 0)
    Ogre => (30, 6)
  }
}

///|
fn enemy_color(kind : @sim.EnemyKind) -> Int32 {
  match kind {
    Goblin => 0xa8e063
    Rat => 0xe0c9a6
    Wolf => 0xd8dde8
    Knight => 0xb9c4ff
    Ogre => 0xff7b6b
  }
}

///|
/// What the coming wave asks for.
fn advice(wave : Int32) -> String {
  match wave {
    1 => "小鬼が8体。弓2つで止められます。"
    2 =>
      "小鬼が14体。塔をもう1つ増やすか、強化しておきましょう。"
    3 =>
      "ネズミの大群。まとめて吹き飛ばす「砲」が効きます。"
    4 =>
      "足の速い狼。「氷」で遅くすると、ほかの塔が撃つ時間を稼げます。"
    5 =>
      "鎧の騎士。1発ごとの威力を8減らすので、強化前の弓はほとんど効きません。砲か、強化した弓を。"
    6 =>
      "ネズミの大群のあとに狼。砲と氷の両方を働かせましょう。"
    7 =>
      "騎士が9体。1つの塔を最大まで強化すると、鎧を抜けます。"
    8 =>
      "狼の群れと騎士が重なります。氷を折り返しに置くと両方に効きます。"
    9 => "全部まとめて来ます。投石は騎士が固まった所へ。"
    _ =>
      "最後の波。大将は耐久が高く、通すと8減ります。大将をクリックして集中攻撃、投石もためておきましょう。"
  }
}

///|
/// The one thing worth telling the player now.
fn TowerDefense::hint(self : TowerDefense) -> String {
  let world = self.world
  if self.tool is Throw {
    return "投石を落とす場所をクリック。鎧を無視して、円の中の敵全部に当たります。"
  }
  if world.fighting() {
    let mut lead = 0.0
    for enemy in world.enemies {
      lead = lead.max(enemy.walked)
    }
    if lead > @sim.road_length * 0.72 && world.boulders > 0 {
      return "敵が城に近づいています。「投石」[Q] を選んで、敵の上をクリック。"
    }
    if world.wave == 1 {
      return "塔は、城にいちばん近い敵を自動で撃ちます。敵をクリックすると、全部の塔がその敵を優先します。"
    }
    if world.can_call() {
      return "敵が残っていても次の波を呼べます。早く呼ぶと \{@sim.early_bonus} ゴールド多くもらえます。"
    }
    return "戦いの間も、建設と強化ができます。"
  }
  if world.relief > 0 {
    return "敵を通したので、救援費 \{world.relief} が出ました。次の建設か強化で足りない分を、一度だけ補えます。"
  }
  if world.towers.length() == 0 {
    return "まず塔を建てます。道が折り返す所のそばをクリック。円の中が弓の届く範囲です。"
  }
  if world.wave == 0 {
    return if world.gold >= @sim.TowerKind::Bow.stats(1).cost {
      "もう1つ建てられます。離して置くと、撃てる時間が長くなります。"
    } else {
      "準備ができました。右下の「第1波を呼ぶ」[Space] で始まります。"
    }
  }
  if world.wave == 1 && world.towers.iter().all(tower => tower.level == 1) {
    return "ゴールドがたまりました。建てた塔をクリックすると強化できます。別の場所に増やしてもかまいません。"
  }
  "次は第\{world.wave + 1}波。" + advice(world.wave + 1)
}

///|
/// Explain the result by the wave that cost the most.
fn TowerDefense::review(self : TowerDefense) -> Array[String] {
  let world = self.world
  let mut worst = 0
  for i, loss in world.losses {
    if loss > world.losses[worst] {
      worst = i
    }
  }
  if world.status == Won {
    if world.lives == @sim.start_lives {
      ["10の波を、1体も通さずに守り切りました。"]
    } else {
      [
        "10の波を守り切りました。城の耐久 \{world.lives} / \{@sim.start_lives}。",
        "いちばん苦しかったのは第\{worst + 1}波(耐久 -\{world.losses[worst]})です。",
      ]
    }
  } else {
    [
      "第\{world.wave}波で城が落ちました。",
      "いちばん多く通したのは第\{worst + 1}波(耐久 -\{world.losses[worst]})。",
      advice(worst + 1),
    ]
  }
}
