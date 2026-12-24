///|
fn part_name(part : @sim.Part) -> String {
  match part {
    Guns => "砲室"
    Shield => "盾室"
    Engine => "機関室"
    Workshop => "工作室"
    Sickbay => "医務室"
    Magazine => "火薬庫"
  }
}

///|
fn part_icon(part : @sim.Part) -> (Int32, Int32) {
  match part {
    Guns => (10, 12)
    Shield => (37, 4)
    Engine => (15, 11)
    Workshop => (43, 5)
    Sickbay => (43, 11)
    Magazine => (45, 9)
  }
}

///|
fn part_color(part : @sim.Part) -> Int32 {
  match part {
    Guns => @kit.orange
    Shield => @kit.sky
    Engine => @kit.gold
    Workshop => 0xd7b98a
    Sickbay => @kit.good
    Magazine => @kit.bad
  }
}

///|
/// What a hit on this enemy room does.
fn aim_effect(part : @sim.Part) -> String {
  match part {
    Guns =>
      "敵の砲の装填が遅くなります。撃たれる前に当てると、こちらの傷が減ります。"
    Shield =>
      "敵の水の盾が1枚減ります。直されるまで戻りません。"
    Engine =>
      "敵が弾をよけなくなります。直されるまで続きます。"
    Magazine =>
      "1発で船体が2減ります。早く沈めたい時に狙います。"
    _ => ""
  }
}

///|
fn gun_name(kind : @sim.GunKind) -> String {
  match kind {
    Light => "軽砲"
    Twin => "二連砲"
    Ripple => "盾くずし"
    Flamer => "火矢砲"
    Lance => "もり砲"
  }
}

///|
fn gun_icon(kind : @sim.GunKind) -> (Int32, Int32) {
  match kind {
    Light => (37, 9)
    Twin => (40, 9)
    Ripple => (36, 11)
    Flamer => (28, 11)
    Lance => (32, 3)
  }
}

///|
fn gun_color(kind : @sim.GunKind) -> Int32 {
  match kind {
    Light => 0xe8e2cf
    Twin => 0xffd9a0
    Ripple => 0x8fd8ff
    Flamer => 0xff9f5a
    Lance => 0xc7f09a
  }
}

///|
fn gun_trait(kind : @sim.GunKind) -> String {
  match kind {
    Light => "装填が早い"
    Twin => "一度に2発"
    Ripple => "敵の盾を2枚はがす。傷はつけない"
    Flamer => "当たった部屋が燃え続ける"
    Lance => "盾を突き抜け、部屋を2目盛り壊す"
  }
}

///|
fn foe_name(kind : @sim.FoeKind) -> String {
  match kind {
    Skiff => "物取りの小舟"
    Ironclad => "鉄張り船"
    Brander => "火吹き船"
    Swift => "早船"
    Hooker => "かぎ縄船"
    Flagship => "黒い大船"
  }
}

///|
/// What to expect from it, and what to do about it.
fn foe_advice(kind : @sim.FoeKind) -> String {
  match kind {
    Skiff => "小さな砲が1門だけの船です。"
    Ironclad =>
      "水の盾が1枚あります。砲をそろえて同時に撃つと、盾を抜けます。"
    Brander =>
      "火の弾を撃ちます。燃えた部屋へ早く乗員を送ると、小さいうちに消せます。"
    Swift =>
      "弾をよくよけます。先に機関室を壊すと、当たるようになります。撃たれた部屋には水が入ります。"
    Hooker =>
      "敵が乗りこんできます。2人以上で追い払います。盾は2枚なので、先に盾室を壊すと楽です。"
    Flagship =>
      "盾は3枚。火の弾と、盾の下を通る魚雷も撃ちます。魚雷の前は、機関に動力を回してよけます。"
  }
}

///|
fn shell_name(shell : @sim.Shell) -> String {
  match shell {
    Ball => "砲弾"
    Blaze => "火の弾"
    Pike => "もり"
    Wave => "大波"
    Borer => "穴あけ弾"
    Torpedo => "魚雷"
    Boat => "乗りこみ"
  }
}

///|
fn shell_color(shell : @sim.Shell) -> Int32 {
  match shell {
    Ball => 0xf4e8c8
    Blaze => 0xff8a3c
    Pike => 0xc7f09a
    Wave => 0x8fd8ff
    Borer => 0x7fb3ff
    Torpedo => 0xc79bff
    Boat => 0xff6b6b
  }
}

///|
fn role_name(role : @sim.Role) -> String {
  match role {
    Gunner => "砲手"
    Fitter => "整備"
    Deckhand => "水夫"
    Guest => "客人"
  }
}

///|
fn role_trait(role : @sim.Role) -> String {
  match role {
    Gunner => "砲室にいると、装填がとくに早くなります。"
    Fitter => "修理・消火・水止めが1.5倍早い人です。"
    Deckhand => "乗りこんできた敵に1.6倍強い人です。"
    Guest => "助けた船の人です。どの仕事も手伝います。"
  }
}

///|
fn role_icon(role : @sim.Role) -> (Int32, Int32) {
  match role {
    Gunner => (27, 4)
    Fitter => (26, 4)
    Deckhand => (25, 4)
    Guest => (26, 1)
  }
}

///|
fn role_color(role : @sim.Role) -> Int32 {
  match role {
    Gunner => 0xffc27a
    Fitter => 0x9fe0a8
    Deckhand => 0x9fc8ff
    Guest => 0xf0b6e0
  }
}

///|
/// The room each of them looks after when nothing is wrong.
fn role_post(role : @sim.Role) -> @sim.Part {
  match role {
    Gunner => Guns
    Fitter => Engine
    Deckhand => Shield
    Guest => Workshop
  }
}

///|
fn cause_name(cause : @sim.Cause) -> String {
  match cause {
    Shells => "敵の砲弾"
    Fires => "火事"
    Leaks => "浸水"
    Torpedoes => "魚雷"
    Raids => "乗りこんできた敵"
    Mishaps => "航路での事故"
  }
}

///|
/// What to try next time, by what cost the most hull.
fn cause_advice(cause : @sim.Cause) -> String {
  match cause {
    Shells =>
      "敵が撃つ前に砲室へ当てて遅らせるか、盾と機関に動力を多めに回してみましょう。"
    Fires =>
      "火は小さいうちなら1人で消せます。燃えた部屋へ、すぐ乗員を送りましょう。"
    Leaks =>
      "水がいっぱいになる前に穴をふさぎましょう。工作室に動力を入れると早く終わります。"
    Torpedoes =>
      "魚雷は盾で止まりません。狙われたら、機関へ動力を移してよけましょう。"
    Raids =>
      "敵が乗りこんだ部屋へ、2人以上をまとめて送りましょう。"
    Mishaps =>
      "船体が減る賭けは、入り江や店の前に選ぶと取り返せます。"
  }
}

///|
fn place_name(kind : @sim.PlaceKind) -> String {
  match kind {
    Sea(foe) => foe_name(foe)
    Bounty(foe) => "手ごわい" + foe_name(foe)
    Market => "船の店"
    Rescue => "助けを求める船"
    Wreck => "沈みかけた船"
    Inlet => "静かな入り江"
    Toll => "海の関所"
  }
}

///|
fn place_icon(kind : @sim.PlaceKind) -> (Int32, Int32) {
  match kind {
    Sea(Flagship) => (38, 11)
    Sea(_) => (30, 11)
    Bounty(_) => (38, 11)
    Market => (41, 4)
    Rescue => (41, 0)
    Wreck => (8, 6)
    Inlet => (11, 12)
    Toll => (20, 12)
  }
}

///|
fn place_color(kind : @sim.PlaceKind) -> Int32 {
  match kind {
    Sea(Flagship) => @kit.bad
    Sea(_) => @kit.orange
    Bounty(_) => @kit.bad
    Market => @kit.gold
    Rescue => 0xf0b6e0
    Wreck => 0xd7b98a
    Inlet => @kit.good
    Toll => @kit.violet
  }
}

///|
/// What waits there, before sailing.
fn place_summary(kind : @sim.PlaceKind) -> String {
  match kind {
    Sea(Flagship) =>
      "港の入口をふさぐ船です。逃げられません。勝てば港に着きます。" +
      foe_advice(Flagship)
    Sea(foe) => "戦いになります。" + foe_advice(foe)
    Bounty(foe) =>
      "船体が3割多く、盾も1枚多い船です。勝った時の品も多くなります。" +
      foe_advice(foe)
    Market =>
      "金貨で船体を直し、大砲や動力を買えます。いらない大砲は売れます。"
    Rescue =>
      "船体を少し使って助けると、乗員が1人増えます。乗員が4人いる時は、お礼の金貨になります。"
    Wreck =>
      "荷物を拾えます。危険を冒して、大砲を探すこともできます。"
    Inlet =>
      "お金を使わずに、船体を直すか、船を強くするかの1つを選べます。"
    Toll =>
      "金貨14枚を払うと、無事に通れます。払わない道も選べます。"
  }
}

///|
/// Told once on arrival.
fn place_story(kind : @sim.PlaceKind) -> String {
  match kind {
    Rescue =>
      "かたむいた船から、手をふる人が見えます。波が高く、近づくと船体が傷つきます。"
    Wreck =>
      "半分沈んだ船のまわりに、荷物が浮いています。"
    Inlet =>
      "波のない入り江です。日が暮れるまでに、1つだけ仕事ができます。"
    Toll =>
      "鎖で海をふさいだ関所です。通行料は金貨14枚です。"
    _ => ""
  }
}

///|
/// What one more unit of power means, before and after the player shares it out.
fn ShipGame::reactor_text(self : ShipGame) -> String {
  if self.knows_power() {
    "動力 +1"
  } else {
    match self.voyage.ship.next_powered() {
      Some(Shield) => "動力 +1(盾が1枚増える)"
      Some(Engine) => "動力 +1(弾をよけやすくなる)"
      Some(Workshop) => "動力 +1(修理が早くなる)"
      _ => "動力 +1"
    }
  }
}

///|
fn ShipGame::gain_text(self : ShipGame, gain : @sim.Gain) -> String {
  match gain {
    Coins(n) => "金貨 +\{n}"
    Hull(n) => if n > 0 { "船体 +\{n}" } else { "船体 \{n}" }
    Weapon(kind) =>
      "\{gun_name(kind)}(\{gun_trait(kind)})と、動力 +\{kind.stats().need}"
    Hand => "乗員が1人増える"
    Reactor => self.reactor_text()
    Level(part) => part_name(part) + "に入る動力の上限 +1"
    Fight(foe) => foe_name(foe) + "と戦い"
  }
}

///|
fn ShipGame::gains_text(self : ShipGame, gains : Array[@sim.Gain]) -> String {
  if gains.length() == 0 {
    "無事に進める"
  } else {
    gains.map(gain => self.gain_text(gain)).join("、")
  }
}

///|
fn ShipGame::deal_text(self : ShipGame, deal : @sim.Deal) -> String {
  let price = if deal.price > 0 { "金貨 -\{deal.price}、" } else { "" }
  price +
  deal.chances
  .map(chance => {
    if deal.chances.length() > 1 {
      "\{chance.percent}%: " + self.gains_text(chance.gains)
    } else {
      self.gains_text(chance.gains)
    }
  })
  .join(" / ")
}

///|
fn ware_name(ware : @sim.Ware) -> String {
  match ware {
    Planks => "船体を直す"
    Boiler => "炉を大きくする"
    Extend(part) => part_name(part) + "を広げる"
    Cannon(kind) => gun_name(kind)
  }
}

///|
fn ShipGame::ware_effect(self : ShipGame, ware : @sim.Ware) -> String {
  match ware {
    Planks => "船体 +\{@sim.planks}"
    Boiler => self.reactor_text()
    Extend(Shield) => "盾の上限 +1枚"
    Extend(_) => "動力の上限 +1"
    Cannon(kind) =>
      "\{gun_trait(kind)}。動力 +\{kind.stats().need} が付く"
  }
}

///|
fn ware_icon(ware : @sim.Ware) -> (Int32, Int32) {
  match ware {
    Planks => (12, 14)
    Boiler => (8, 8)
    Extend(part) => part_icon(part)
    Cannon(kind) => gun_icon(kind)
  }
}

///|
fn ware_color(ware : @sim.Ware) -> Int32 {
  match ware {
    Planks => 0xd7b98a
    Boiler => @kit.gold
    Extend(part) => part_color(part)
    Cannon(kind) => gun_color(kind)
  }
}

///|
/// Ticks as seconds with one decimal.
fn seconds(ticks : Int32) -> String {
  let tenths = (ticks.max(0) + 5) / 6
  "\{tenths / 10}.\{tenths % 10}秒"
}
