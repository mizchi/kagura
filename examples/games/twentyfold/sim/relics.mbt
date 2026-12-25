///|
#derive(Debug)
pub(all) struct Relic {
  name : String
  text : String
}

///|
/// Found once each in a run, and working for the whole party. In the order of
/// the relic sheet.
pub let relics : Array[Relic] = [
  {
    name: "すり減った二十面体",
    text: "隊の全員が19以上で会心になる",
  },
  { name: "金貨のつぼ", text: "利子の上限+3", },
  {
    name: "傭兵の契約書",
    text: "戦いの前の引き直しが1回無料",
  },
  { name: "竜の心臓", text: "戦いに勝つたび、隊の最大HP+2%", },
  { name: "ほつれた軍旗", text: "前の2列で始める味方のAC+3", },
  {
    name: "黄銅の遠眼鏡",
    text: "後ろの2列で始める味方のダメージ+20%",
  },
  { name: "賢者の石", text: "戦いのたびに経験+2", },
  {
    name: "火の鳥の羽",
    text: "戦いで最初に倒れた味方が、HP半分で起き上がる",
  },
  { name: "金砂の砂時計", text: "開始から2秒、敵は動けない", },
  {
    name: "緑目の指輪",
    text: "敵は呪文へのセーブに失敗しやすい(難易度+4)",
  },
  {
    name: "吸血鬼の杯",
    text: "隊の全員が、与えたダメージの10%を回復",
  },
  { name: "双子の手鏡", text: "英雄が★2か★3になると金+4", },
  {
    name: "小人の金床",
    text: "強敵に勝つとルーンをもう1つ選べる",
  },
  { name: "旅人の角灯", text: "階を下りるたび命運+5", },
  { name: "銀の小冠", text: "隊の人数+1", },
  {
    name: "荒くれの角笛",
    text: "開始から6秒、隊の動きが40%速い",
  },
  {
    name: "金色の油",
    text: "開始時、隊の全員に最大HP15%の盾",
  },
  {
    name: "神々のさいころ",
    text: "階を下りるたびひらめき+1。上限+1",
  },
  { name: "いかさまの札", text: "酒場に来る英雄が1人増える", },
  {
    name: "密偵の地図",
    text: "酒場の顔ぶれが、隊のレベル+1の割合になる",
  },
  { name: "赤い薬箱", text: "戦いに勝つと命運+1", },
  { name: "骨の鍵", text: "宝の部屋で、もう1つ選べる", },
  { name: "黒猫の置物", text: "敵の攻撃は会心にならない", },
  {
    name: "眠る巨人の像",
    text: "前の2列で始める味方の最大HP+25%",
  },
]

///|
pub let worn_die : Int32 = 0

///|
pub let gold_pot : Int32 = 1

///|
pub let contract : Int32 = 2

///|
pub let dragon_heart : Int32 = 3

///|
pub let war_banner : Int32 = 4

///|
pub let spyglass : Int32 = 5

///|
pub let sage_stone : Int32 = 6

///|
pub let phoenix_feather : Int32 = 7

///|
pub let hourglass : Int32 = 8

///|
pub let hex_ring : Int32 = 9

///|
pub let blood_cup : Int32 = 10

///|
pub let twin_mirror : Int32 = 11

///|
pub let anvil : Int32 = 12

///|
pub let travel_lamp : Int32 = 13

///|
pub let small_crown : Int32 = 14

///|
pub let war_horn : Int32 = 15

///|
pub let golden_oil : Int32 = 16

///|
pub let divine_dice : Int32 = 17

///|
pub let marked_cards : Int32 = 18

///|
pub let spy_map : Int32 = 19

///|
pub let potion_crate : Int32 = 20

///|
pub let bone_key : Int32 = 21

///|
pub let black_cat : Int32 = 22

///|
pub let giant_statue : Int32 = 23
