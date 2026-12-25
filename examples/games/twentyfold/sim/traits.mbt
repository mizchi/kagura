///|
/// What a hero is and what a hero does. Fielding several different heroes of
/// one trait strengthens it.
#derive(Eq, Hash, Debug)
pub(all) enum Trait {
  Human
  Elf
  Dwarf
  Halfling
  Orc
  Fiendkin
  Dragonkin
  Fighter
  Barbarian
  Paladin
  Rogue
  Ranger
  Wizard
  Cleric
  Bard
}

///|
/// Folk first, then callings: the order of the emblem sheet.
pub let traits : Array[Trait] = [
  Human,
  Elf,
  Dwarf,
  Halfling,
  Orc,
  Fiendkin,
  Dragonkin,
  Fighter,
  Barbarian,
  Paladin,
  Rogue,
  Ranger,
  Wizard,
  Cleric,
  Bard,
]

///|
pub fn Trait::index(self : Trait) -> Int32 {
  match self {
    Human => 0
    Elf => 1
    Dwarf => 2
    Halfling => 3
    Orc => 4
    Fiendkin => 5
    Dragonkin => 6
    Fighter => 7
    Barbarian => 8
    Paladin => 9
    Rogue => 10
    Ranger => 11
    Wizard => 12
    Cleric => 13
    Bard => 14
  }
}

///|
pub fn Trait::is_folk(self : Trait) -> Bool {
  self.index() < 7
}

///|
pub fn Trait::name(self : Trait) -> String {
  match self {
    Human => "人間"
    Elf => "エルフ"
    Dwarf => "ドワーフ"
    Halfling => "ハーフリング"
    Orc => "オーク"
    Fiendkin => "魔族"
    Dragonkin => "竜人"
    Fighter => "戦士"
    Barbarian => "蛮族"
    Paladin => "聖騎士"
    Rogue => "盗賊"
    Ranger => "野伏"
    Wizard => "魔術師"
    Cleric => "僧侶"
    Bard => "詩人"
  }
}

///|
/// How many different heroes each level takes.
pub fn Trait::steps(self : Trait) -> Array[Int32] {
  match self {
    Paladin | Rogue | Cleric | Bard => [2, 3]
    _ => [2, 4]
  }
}

///|
/// Level reached with this many different heroes: 0, 1 or 2.
pub fn Trait::level(self : Trait, count : Int32) -> Int32 {
  self.steps().filter(step => count >= step).length()
}

///|
/// The number each level is about; `effect` says what it means.
pub fn Trait::amount(self : Trait, level : Int32) -> Int32 {
  let (low, high) = match self {
    Human => (2, 5)
    Elf => (1, 2)
    Dwarf => (18, 38)
    Halfling => (1, 2)
    Orc => (25, 60)
    Fiendkin => (4, 11)
    Dragonkin => (14, 36)
    Fighter => (3, 6)
    Barbarian => (50, 110)
    Paladin => (14, 28)
    Rogue => (45, 100)
    Ranger => (30, 65)
    Wizard => (25, 65)
    Cleric => (2, 5)
    Bard => (3, 6)
  }
  match level {
    0 => 0
    1 => low
    _ => high
  }
}

///|
pub fn Trait::effect(self : Trait, level : Int32) -> String {
  let n = self.amount(level)
  match self {
    Human => "戦いに勝つと金+\{n}"
    Elf =>
      if level < 2 {
        "エルフの攻撃は有利(2回振って良い方)"
      } else {
        "隊の全員の攻撃が有利"
      }
    Dwarf => "ドワーフの受けるダメージ-\{n}%"
    Halfling =>
      if level < 2 {
        "ハーフリングへの攻撃は不利(2回振って悪い方)"
      } else {
        "隊の全員への攻撃が不利"
      }
    Orc => "オークは倒れる一撃を1度だけ耐え、HP\{n}%で立つ"
    Fiendkin => "魔族を攻撃した敵を炎\{n}で焼く(★で増える)"
    Dragonkin =>
      "竜人はHPが半分を切ると炎\{n}の息を吐く(★で増える)"
    Fighter => "戦士のAC+\{n}"
    Barbarian => "蛮族はHPが減るほど速い。最大+\{n}%"
    Paladin => "開始時、聖騎士と隣の味方に最大HP\{n}%の盾"
    Rogue =>
      "盗賊は最初に敵の後ろへ跳び、味方と隣り合う敵へのダメージ+\{n}%"
    Ranger => "野伏は\{n}%で続けて2射目を放つ"
    Wizard => "隊の呪文の威力+\{n}%"
    Cleric => "隊の全員が毎秒、最大HPの\{n}%を回復"
    Bard => "隊の全員のd20に+\{n}"
  }
}

///|
/// Different heroes of each trait, in the order of `traits`.
pub fn count_traits(kinds : Array[Int32]) -> Array[Int32] {
  let seen : Array[Int32] = []
  let counts = traits.map(_ => 0)
  for kind in kinds {
    if !seen.contains(kind) {
      seen.push(kind)
      for item in roster[kind].traits {
        counts[item.index()] += 1
      }
    }
  }
  counts
}
