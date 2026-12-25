///|
/// The six abilities. Heroes try skill checks with them, and each has a rune
/// that is half of a magic item.
#derive(Eq, Hash, Debug)
pub(all) enum Ability {
  Might
  Grace
  Vigor
  Wit
  Sense
  Charm
}

///|
pub let abilities : Array[Ability] = [Might, Grace, Vigor, Wit, Sense, Charm]

///|
pub fn Ability::name(self : Ability) -> String {
  match self {
    Might => "筋力"
    Grace => "敏捷"
    Vigor => "頑健"
    Wit => "知力"
    Sense => "判断"
    Charm => "魅力"
  }
}

///|
/// Who in the party is good at it.
pub fn Ability::experts(self : Ability) -> Array[Trait] {
  match self {
    Might => [Fighter, Barbarian]
    Grace => [Rogue, Ranger]
    Vigor => [Dwarf, Orc]
    Wit => [Wizard, Elf]
    Sense => [Cleric, Halfling]
    Charm => [Bard, Paladin]
  }
}

///|
#derive(Debug)
pub(all) struct Item {
  name : String
  text : String
}

///|
/// Items 0 to 5 are the runes; the rest are the pairs of runes in order.
pub let rune_count : Int32 = 6

///|
/// Runes first, then every pair: the order of the item sheet.
pub let items : Array[Item] = [
  { name: "筋力のルーン", text: "攻撃のダメージ+2", },
  { name: "敏捷のルーン", text: "攻撃の速さ+12%", },
  { name: "頑健のルーン", text: "最大HP+20", },
  { name: "知力のルーン", text: "呪文の威力+20%", },
  { name: "判断のルーン", text: "AC+2", },
  { name: "魅力のルーン", text: "攻撃のd20に+2", },
  // Might with each
  {
    name: "巨人の木槌",
    text: "ダメージ+7。命中すると20%で気絶させる",
  },
  {
    name: "疾風の剣",
    text: "攻撃するたびに5%ずつ速くなる(最大60%)",
  },
  {
    name: "赤布の戦斧",
    text: "攻撃で与えたダメージの30%を回復する",
  },
  { name: "炎の舌", text: "命中すると、さらに1d8の炎", },
  {
    name: "太陽の聖剣",
    text: "自分より最大HPの高い敵へのダメージ+40%",
  },
  {
    name: "首切り包丁",
    text: "18以上で会心。会心のダイスが3倍になる",
  },
  // Grace
  { name: "いだてんの長靴", text: "攻撃の速さ+55%", },
  { name: "影の外套", text: "受ける攻撃がすべて不利になる", },
  {
    name: "ねじれた短剣",
    text: "命中するたびに相手のACを1下げる(最大6)",
  },
  { name: "千里の弓", text: "射程+2。攻撃が有利になる", },
  {
    name: "幸運の金貨",
    text: "攻撃の出目が6以下なら振り直す",
  },
  // Vigor
  { name: "巨人の帯", text: "最大HP+40、さらに+30%", },
  {
    name: "茨の鎧",
    text: "近くで攻撃した敵に、受けたダメージの45%を返す",
  },
  { name: "芽吹きの指輪", text: "毎秒、最大HPの3%を回復する", },
  {
    name: "獅子の大盾",
    text: "開始時、自分と隣の味方に最大HP20%の盾",
  },
  // Wit
  { name: "大魔道士の帽子", text: "呪文の威力+75%", },
  {
    name: "一番星の杖",
    text: "開始時から集中が60たまっている",
  },
  {
    name: "こだまの巻物",
    text: "呪文を使うと、集中の40%が戻る",
  },
  // Sense
  {
    name: "鎮めの護符",
    text: "呪文のダメージ半減。気絶などを受けつけない",
  },
  { name: "聖油の灯", text: "自分がかける回復と盾が+60%", },
  // Charm
  { name: "王さまの冠", text: "持っている間、隊の人数+1", },
]

///|
/// The magic item two runes make, or None when either is not a rune.
pub fn combine(a : Int32, b : Int32) -> Int32? {
  if a < 0 || b < 0 || a >= rune_count || b >= rune_count {
    return None
  }
  let (low, high) = (a.min(b), a.max(b))
  let mut index = rune_count
  for first in 0..<low {
    index += rune_count - first
  }
  Some(index + high - low)
}

///|
/// The two runes in a magic item.
pub fn parts(item : Int32) -> (Int32, Int32)? {
  for a in 0..<rune_count {
    for b in a..<rune_count {
      if combine(a, b) == Some(item) {
        return Some((a, b))
      }
    }
  }
  None
}

///|
pub let maul : Int32 = 6

///|
pub let gale_sword : Int32 = 7

///|
pub let blood_axe : Int32 = 8

///|
pub let flame_tongue : Int32 = 9

///|
pub let sun_blade : Int32 = 10

///|
pub let cleaver : Int32 = 11

///|
pub let swift_boots : Int32 = 12

///|
pub let shadow_cloak : Int32 = 13

///|
pub let twisted_dagger : Int32 = 14

///|
pub let far_bow : Int32 = 15

///|
pub let lucky_coin : Int32 = 16

///|
pub let giant_belt : Int32 = 17

///|
pub let thorn_mail : Int32 = 18

///|
pub let sprout_ring : Int32 = 19

///|
pub let lion_shield : Int32 = 20

///|
pub let archmage_hat : Int32 = 21

///|
pub let star_wand : Int32 = 22

///|
pub let echo_scroll : Int32 = 23

///|
pub let calm_amulet : Int32 = 24

///|
pub let holy_lamp : Int32 = 25

///|
pub let royal_crown : Int32 = 26

///|
/// Most items one hero can attune to.
pub let attunement : Int32 = 3
