///|
fn monster_name(kind : @sim.MonsterKind) -> String {
  match kind {
    Rat => "洞ネズミ"
    Bat => "コウモリ"
    Goblin => "小鬼"
    Hound => "野犬"
    Archer => "弓手"
    Ogre => "大鬼"
    Spider => "毒グモ"
    Skeleton => "骸骨兵"
    Guardian => "灯の番人"
  }
}

///|
/// What its way of fighting means for the player, once seen.
fn monster_trait(kind : @sim.MonsterKind) -> String {
  match kind {
    Rat => "力も足もふつうです。"
    Bat => "ふらふら飛び、続けてはかみつきません。"
    Goblin =>
      "仲間とまとまって来ます。通路なら1体ずつ戦えます。"
    Hound =>
      "人の2倍の速さで走ります。歩いては逃げられません。"
    Archer =>
      "1ターンねらい、次に射ます。柱や角にかくれると射られません。"
    Ogre =>
      "振り上げた次のターンに打ちます。1歩離れるとはずれます。"
    Spider => "かまれると毒で、1ターンにHPが1ずつ減ります。"
    Skeleton =>
      "よろいで傷を3へらします。足がおそく、歩けば離れられます。"
    Guardian =>
      "振り上げてから打ちます。HPが半分を切ると走り出します。"
  }
}

///|
/// Its way of fighting, as far as the player has seen it. A rat has no secret.
fn known_trait(world : @sim.World, kind : @sim.MonsterKind) -> String? {
  if world.knowledge.record(kind).trait_seen || kind == Rat {
    Some(monster_trait(kind))
  } else {
    None
  }
}

///|
let trait_unknown : String = "戦い方はまだ分かりません。"

///|
fn monster_icon(kind : @sim.MonsterKind) -> (Int32, Int32) {
  match kind {
    Rat => (31, 8)
    Bat => (26, 8)
    Goblin => (25, 2)
    Hound => (31, 7)
    Archer => (31, 1)
    Ogre => (30, 6)
    Spider => (28, 5)
    Skeleton => (29, 6)
    Guardian => (31, 6)
  }
}

///|
fn monster_color(kind : @sim.MonsterKind) -> Int32 {
  match kind {
    Rat => 0xc9a27a
    Bat => 0xb79ae0
    Goblin => 0x8fd06a
    Hound => 0xe0a05a
    Archer => 0x7cc4e8
    Ogre => 0xf08a6a
    Spider => 0xb8e05a
    Skeleton => 0xe8e6d8
    Guardian => 0xffb84a
  }
}

///|
fn effect_name(effect : @sim.Effect) -> String {
  match effect {
    Heal => "治癒"
    Haste => "素早さ"
    Might => "怪力"
    Sleep => "眠り"
    Poison => "毒"
    Teleport => "転移"
    Fear => "おびえ"
    Fire => "炎"
    Map => "地図"
    Alarm => "警鐘"
  }
}

///|
fn item_noun(effect : @sim.Effect) -> String {
  if effect.is_potion() {
    "薬"
  } else {
    "巻物"
  }
}

///|
/// The name the player can use for it: what it does, or only how it looks.
fn item_name(world : @sim.World, effect : @sim.Effect) -> String {
  if world.knows(effect) {
    effect_name(effect) + "の" + item_noun(effect)
  } else {
    look_name(world, effect)
  }
}

///|
fn look_name(world : @sim.World, effect : @sim.Effect) -> String {
  let look = world.look_of(effect)
  if effect.is_potion() {
    ["赤い薬", "青い薬", "緑の薬", "黄色い薬", "白い薬"][look]
  } else {
    [
      "波の巻物", "鳥の巻物", "山の巻物", "花の巻物", "月の巻物",
    ][look]
  }
}

///|
fn item_icon(effect : @sim.Effect) -> (Int32, Int32) {
  if effect.is_potion() {
    (33, 13)
  } else {
    (33, 15)
  }
}

///|
fn item_color(world : @sim.World, effect : @sim.Effect) -> Int32 {
  let look = world.look_of(effect)
  if effect.is_potion() {
    [0xf0706a, 0x6aa8f0, 0x7ad07a, 0xf0d060, 0xe8e8f0][look]
  } else {
    [0x8ad0e0, 0xf0b0c8, 0xb8c88a, 0xf0a878, 0xc8b8f0][look]
  }
}

///|
/// What it does, in numbers. Shown once recognised, and in the notes.
fn effect_text(effect : @sim.Effect) -> String {
  match effect {
    Heal => "HPが最大の7割もどり、毒も消えます。"
    Haste => "14ターンの間、2倍の速さで動けます。"
    Might => "25ターンの間、与える傷が4増えます。"
    Sleep => "4ターン眠ります。敵が近いと打たれ続けます。"
    Poison => "毒で7ターンの間、HPが1ずつ減ります。"
    Teleport =>
      "遠くの部屋へ飛びます。追ってきた敵は見失います。"
    Fear => "見えている敵が12ターン逃げます。"
    Fire =>
      "3マス以内に見える敵を焼きます。深い階ほど強く焼けます。"
    Map => "この階の道と部屋がすべて分かります。"
    Alarm => "この階の敵が起きて集まってきます。"
  }
}

///|
fn weapon_name(weapon : @sim.Weapon) -> String {
  let name = match weapon.kind {
    Dagger => "短剣"
    Sword => "剣"
    Axe => "斧"
    Spear => "槍"
  }
  if weapon.plus > 0 {
    "\{name}+\{weapon.plus}"
  } else {
    name
  }
}

///|
/// Its name and the damage of one hit.
fn weapon_label(weapon : @sim.Weapon) -> String {
  let (low, high) = weapon.damage()
  "\{weapon_name(weapon)} \{low}〜\{high}"
}

///|
fn weapon_text(kind : @sim.WeaponKind) -> String {
  match kind {
    Dagger => "となりの1体を打ちます。"
    Sword => "となりの1体を強く打ちます。"
    Axe => "となりにいる敵を全部まとめて打ちます。"
    Spear =>
      "まっすぐ2マス先まで届き、並んだ敵も突きます。"
  }
}

///|
fn weapon_icon(kind : @sim.WeaponKind) -> (Int32, Int32) {
  match kind {
    Dagger => (34, 6)
    Sword => (33, 8)
    Axe => (41, 7)
    Spear => (36, 3)
  }
}

///|
fn perk_name(perk : @sim.Perk) -> String {
  match perk {
    Vigor => "体力"
    Strength => "腕力"
    Breath => "回復"
  }
}

///|
fn floor_name(depth : Int32) -> String {
  "地下\{depth}階"
}
