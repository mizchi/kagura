///|
/// Habits of monsters, in place of traits.
#derive(Eq, Debug)
pub(all) enum Quirk {
  /// Advantage against whoever stands next to another of its side.
  Pack
  /// Gets up once.
  Undying
  /// Burns whoever strikes it in melee.
  Fiery
  /// Heals itself every second.
  Regrows
  /// Attacks against it are at a disadvantage.
  Misty
  /// Starts by jumping behind the enemy.
  Prowler
  /// Stuns and other hindrances last half as long.
  Boss
}

///|
pub fn Quirk::text(self : Quirk) -> String {
  match self {
    Pack => "群れ: 味方が隣にいる相手への攻撃は有利"
    Undying => "不死: 1度だけ起き上がる"
    Fiery => "炎の体: 近くで殴ると火傷する"
    Regrows => "再生: 毎秒HPが戻る"
    Misty => "霧の体: 攻撃は不利になる"
    Prowler => "忍び寄り: 最初に後ろへ回りこむ"
    Boss => "大物: 気絶などが半分の長さになる"
  }
}

///|
#derive(Debug)
pub(all) struct Kind {
  name : String
  /// A few words under the name.
  title : String
  tier : Int32
  /// Folk and calling. Empty for monsters.
  traits : Array[Trait]
  quirks : Array[Quirk]
  hp : Int32
  /// The number an attack roll has to reach.
  ac : Int32
  /// Added to its attack rolls.
  hit : Int32
  dice : Dice
  school : School
  /// Ticks between attacks.
  period : Int32
  range : Int32
  /// Focus a spell takes. Every attack gives 10.
  focus : Int32
  spell : Spell
}

///|
fn hero(
  name : String,
  title : String,
  tier : Int32,
  folk : Trait,
  calling : Trait,
  hp~ : Int32,
  ac~ : Int32,
  hit~ : Int32,
  dice~ : Dice,
  period~ : Int32,
  range~ : Int32 = 1,
  school~ : School = Steel,
  focus~ : Int32,
  spell~ : Spell,
) -> Kind {
  {
    name,
    title,
    tier,
    traits: [folk, calling],
    quirks: [],
    hp,
    ac,
    hit,
    dice,
    school,
    period,
    range,
    focus,
    spell,
  }
}

///|
fn monster(
  name : String,
  title : String,
  tier : Int32,
  quirks : Array[Quirk],
  hp~ : Int32,
  ac~ : Int32,
  hit~ : Int32,
  dice~ : Dice,
  period~ : Int32,
  range~ : Int32 = 1,
  school~ : School = Steel,
  focus~ : Int32,
  spell~ : Spell,
) -> Kind {
  {
    name,
    title,
    tier,
    traits: [],
    quirks,
    hp,
    ac,
    hit,
    dice,
    school,
    period,
    range,
    focus,
    spell,
  }
}

///|
/// Heroes are the first entries of `roster`; monsters follow.
pub let hero_count : Int32 = 28

///|
/// Everyone who can stand on the board, in the order of the sprite sheets.
pub let roster : Array[Kind] = [..heroes(), ..monsters()]

///|
fn heroes() -> Array[Kind] {
  [
    // 1 gold
    hero(
      "ガレス",
      "駆け出しの傭兵",
      1,
      Human,
      Fighter,
      hp=68,
      ac=15,
      hit=4,
      dice=d(1, 8, bonus=2),
      period=72,
      focus=60,
      spell=spell(
        "盾打ち",
        Steel,
        "目の前の敵を打ち、筋力セーブに失敗すると気絶させる",
        [act(Foe, [Harm(d(2, 8, bonus=2)), Stun(90)])],
      ),
    ),
    hero(
      "ブロム",
      "動かざる盾持ち",
      1,
      Dwarf,
      Fighter,
      hp=76,
      ac=16,
      hit=3,
      dice=d(1, 6, bonus=2),
      period=80,
      focus=60,
      spell=spell(
        "仁王立ち",
        Steel,
        "盾を構えて身を守り、周りの敵に自分を狙わせる",
        [
          act(Me, [Shield(d(3, 8, bonus=6))]),
          act(Me, [Taunt(180)], area=Burst(2)),
        ],
      ),
    ),
    hero(
      "リラ",
      "木の葉の見張り",
      1,
      Elf,
      Ranger,
      hp=42,
      ac=12,
      hit=5,
      dice=d(1, 8, bonus=2),
      period=70,
      range=4,
      focus=70,
      spell=spell(
        "狙い撃ち",
        Nature,
        "いちばん弱った敵を必ず射抜く",
        [act(WeakestFoe, [Pierce(d(3, 8, bonus=2))])],
      ),
    ),
    hero(
      "ピップ",
      "どんぐり帽のすり",
      1,
      Halfling,
      Rogue,
      hp=46,
      ac=14,
      hit=5,
      dice=d(1, 6, bonus=3),
      period=54,
      focus=60,
      spell=spell(
        "目つぶし",
        Shadow,
        "砂を投げつけ、反応セーブに失敗した敵の攻撃を不利にする",
        [act(Foe, [Harm(d(2, 6, bonus=2)), Blind(240)])],
      ),
    ),
    hero(
      "グルク",
      "食いしん坊の荒くれ",
      1,
      Orc,
      Barbarian,
      hp=66,
      ac=13,
      hit=4,
      dice=d(1, 10, bonus=2),
      period=78,
      focus=70,
      spell=spell("なぎ払い", Steel, "周りの敵をまとめて斬る", [
        act(Me, [Harm(d(2, 8, bonus=2))], area=Burst(1)),
      ]),
    ),
    hero(
      "オド",
      "酒場つきの司祭",
      1,
      Dwarf,
      Cleric,
      hp=52,
      ac=13,
      hit=3,
      dice=d(1, 6, bonus=1),
      period=80,
      range=3,
      school=Holy,
      focus=50,
      spell=spell(
        "癒しの一杯",
        Holy,
        "いちばん弱った味方を回復する",
        [act(WeakestAlly, [Mend(d(3, 8, bonus=2))])],
      ),
    ),
    hero(
      "シア",
      "見習い魔術師",
      1,
      Fiendkin,
      Wizard,
      hp=40,
      ac=11,
      hit=4,
      dice=d(1, 6, bonus=1),
      period=78,
      range=3,
      school=Fire,
      focus=50,
      spell=spell(
        "火矢",
        Fire,
        "敵ひとりを燃やす。反応セーブで半減",
        [act(Foe, [Harm(d(4, 8))])],
      ),
    ),
    hero(
      "フィン",
      "辻歌いの若者",
      1,
      Human,
      Bard,
      hp=46,
      ac=12,
      hit=4,
      dice=d(1, 6, bonus=1),
      period=74,
      range=3,
      school=Arcane,
      focus=70,
      spell=spell(
        "旅立ちの歌",
        Arcane,
        "隊の全員の動きを4秒速くする",
        [act(EveryAlly, [Haste(35, 240)])],
      ),
    ),
    // 2 gold
    hero(
      "ザラ",
      "角弓の狩人",
      2,
      Orc,
      Ranger,
      hp=54,
      ac=13,
      hit=5,
      dice=d(1, 10, bonus=2),
      period=72,
      range=4,
      focus=70,
      spell=spell(
        "連ね射ち",
        Nature,
        "近い敵から3体を続けて射る",
        [act(Foe, [Harm(d(2, 8, bonus=2))], area=Fan(3))],
      ),
    ),
    hero(
      "エリオン",
      "星読みの老師",
      2,
      Elf,
      Wizard,
      hp=46,
      ac=12,
      hit=4,
      dice=d(1, 6, bonus=2),
      period=78,
      range=4,
      school=Arcane,
      focus=60,
      spell=spell(
        "魔法の矢",
        Arcane,
        "必ず当たる光の矢を4本、敵へばらまく",
        [act(RandomFoe, [Pierce(d(1, 8, bonus=3))], times=4)],
      ),
    ),
    hero(
      "ヴァシュ",
      "旗槍の竜人",
      2,
      Dragonkin,
      Fighter,
      hp=82,
      ac=16,
      hit=5,
      dice=d(1, 8, bonus=3),
      period=74,
      range=2,
      focus=70,
      spell=spell(
        "貫き槍",
        Steel,
        "一直線に並んだ敵を突き通す",
        [act(Foe, [Harm(d(3, 8, bonus=2))], area=Line(3))],
      ),
    ),
    hero(
      "トビ",
      "太鼓腹の太鼓打ち",
      2,
      Halfling,
      Bard,
      hp=54,
      ac=14,
      hit=4,
      dice=d(1, 6, bonus=2),
      period=74,
      range=2,
      school=Arcane,
      focus=80,
      spell=spell("陣太鼓", Arcane, "隊の全員を音の盾で包む", [
        act(EveryAlly, [Shield(d(2, 6, bonus=4))]),
      ]),
    ),
    hero(
      "ネム",
      "影踏みの娘",
      2,
      Fiendkin,
      Rogue,
      hp=52,
      ac=14,
      hit=6,
      dice=d(1, 8, bonus=3),
      period=54,
      focus=70,
      spell=spell(
        "影縫い",
        Shadow,
        "影を刺して傷つけ、意志セーブに失敗すると動きを止める",
        [act(Foe, [Harm(d(3, 6, bonus=2)), Stun(120)])],
      ),
    ),
    hero(
      "セリア",
      "太陽の誓い",
      2,
      Human,
      Paladin,
      hp=80,
      ac=16,
      hit=5,
      dice=d(1, 10, bonus=2),
      period=78,
      school=Holy,
      focus=70,
      spell=spell(
        "裁きの一撃",
        Holy,
        "光の刃で斬り、与えた傷の半分を癒やす",
        [act(Foe, [Harm(d(4, 8))])],
        drain=50,
      ),
    ),
    hero(
      "ドルン",
      "眠れぬ老斧",
      2,
      Dwarf,
      Barbarian,
      hp=84,
      ac=13,
      hit=5,
      dice=d(1, 8, bonus=3),
      period=66,
      focus=70,
      spell=spell(
        "血の怒り",
        Fire,
        "傷をふさぎ、5秒のあいだ激しく動く",
        [act(Me, [Mend(d(3, 8, bonus=2)), Haste(70, 300)])],
      ),
    ),
    // 3 gold
    hero(
      "サエル",
      "月影の双刃",
      3,
      Elf,
      Rogue,
      hp=66,
      ac=15,
      hit=7,
      dice=d(1, 10, bonus=4),
      period=52,
      focus=80,
      spell=spell(
        "月渡り",
        Shadow,
        "いちばん弱った敵へ跳んで斬る。倒せばもう一度",
        [act(WeakestFoe, [Leap, Pierce(d(5, 6, bonus=2))])],
        again=true,
      ),
    ),
    hero(
      "イシュ",
      "香炉の祭司",
      3,
      Dragonkin,
      Cleric,
      hp=74,
      ac=14,
      hit=5,
      dice=d(1, 8, bonus=2),
      period=78,
      range=3,
      school=Fire,
      focus=70,
      spell=spell(
        "浄めの炎",
        Fire,
        "敵とその隣を焼き、いちばん弱った味方を回復する",
        [
          act(Foe, [Harm(d(3, 8))], area=Burst(1)),
          act(WeakestAlly, [Mend(d(4, 8))]),
        ],
      ),
    ),
    hero(
      "ミロ",
      "火薬玉の職人",
      3,
      Halfling,
      Ranger,
      hp=60,
      ac=14,
      hit=6,
      dice=d(1, 10, bonus=3),
      period=74,
      range=4,
      focus=80,
      spell=spell(
        "大玉花火",
        Fire,
        "敵とその隣を爆発でまとめて吹き飛ばす",
        [act(Foe, [Harm(d(5, 6, bonus=4))], area=Burst(1))],
      ),
    ),
    hero(
      "モグ",
      "悔い改めた巨漢",
      3,
      Orc,
      Paladin,
      hp=108,
      ac=17,
      hit=5,
      dice=d(1, 8, bonus=3),
      period=82,
      school=Holy,
      focus=80,
      spell=spell(
        "償いの鐘",
        Holy,
        "自分と隣の味方を守り、周りの敵を引きつける",
        [
          act(Me, [Shield(d(4, 8, bonus=6))], area=Burst(1)),
          act(Me, [Taunt(210)], area=Burst(2)),
        ],
      ),
    ),
    hero(
      "ヴェル",
      "深紅の歌姫",
      3,
      Fiendkin,
      Bard,
      hp=62,
      ac=13,
      hit=6,
      dice=d(1, 8, bonus=3),
      period=74,
      range=3,
      school=Shadow,
      focus=90,
      spell=spell(
        "恐れの歌",
        Shadow,
        "敵の全員を傷つけ、意志セーブに失敗した敵の攻撃を不利にする",
        [act(EveryFoe, [Harm(d(3, 6, bonus=1)), Blind(210)])],
      ),
    ),
    hero(
      "アルド",
      "氷の戦術師",
      3,
      Human,
      Wizard,
      hp=58,
      ac=13,
      hit=5,
      dice=d(1, 8, bonus=2),
      period=80,
      range=4,
      school=Frost,
      focus=70,
      spell=spell(
        "氷の嵐",
        Frost,
        "敵とその隣を凍てつかせる。頑健セーブに失敗すると動けない",
        [act(Foe, [Harm(d(5, 8, bonus=2)), Stun(90)], area=Burst(1))],
      ),
    ),
    // 4 gold
    hero(
      "ヘルガ",
      "黄銅の大筒",
      4,
      Dwarf,
      Ranger,
      hp=86,
      ac=14,
      hit=7,
      dice=d(2, 8, bonus=3),
      period=84,
      range=5,
      focus=80,
      spell=spell(
        "徹甲弾",
        Fire,
        "一直線にいる敵の全員を撃ち抜く",
        [act(FarthestFoe, [Harm(d(6, 8, bonus=4))], area=Line(7))],
      ),
    ),
    hero(
      "イレーヌ",
      "月守りの娘",
      4,
      Elf,
      Cleric,
      hp=80,
      ac=14,
      hit=6,
      dice=d(1, 10, bonus=3),
      period=76,
      range=4,
      school=Holy,
      focus=90,
      spell=spell("月光の泉", Holy, "隊の全員を回復する", [
        act(EveryAlly, [Mend(d(4, 8, bonus=4))]),
      ]),
    ),
    hero(
      "ロー",
      "小さな英雄",
      4,
      Halfling,
      Fighter,
      hp=118,
      ac=17,
      hit=7,
      dice=d(2, 6, bonus=5),
      period=76,
      focus=80,
      spell=spell(
        "巨人殺し",
        Steel,
        "いちばん丈夫な敵へ跳び、最大HPの2割を削る大技を放つ",
        [act(StrongestFoe, [Leap, Crush(20), Pierce(d(3, 10))])],
      ),
    ),
    hero(
      "カドラ",
      "腹に火を飼う竜人",
      4,
      Dragonkin,
      Barbarian,
      hp=130,
      ac=15,
      hit=6,
      dice=d(2, 8, bonus=3),
      period=80,
      school=Fire,
      focus=90,
      spell=spell(
        "灼熱の雄たけび",
        Fire,
        "周りの敵を焼き、頑健セーブに失敗すると気絶させる",
        [act(Me, [Harm(d(5, 8)), Stun(75)], area=Burst(2))],
      ),
    ),
    // 5 gold
    hero(
      "アズラ",
      "金の大魔道士",
      5,
      Dragonkin,
      Wizard,
      hp=100,
      ac=15,
      hit=7,
      dice=d(1, 12, bonus=4),
      period=78,
      range=4,
      school=Fire,
      focus=100,
      spell=spell(
        "流星群",
        Fire,
        "敵のいる場所へ燃える岩を3つ落とす",
        [act(RandomFoe, [Harm(d(6, 8))], area=Burst(1), times=3)],
      ),
    ),
    hero(
      "ヴェスタ",
      "黒羽の誓い",
      5,
      Fiendkin,
      Paladin,
      hp=140,
      ac=17,
      hit=8,
      dice=d(2, 8, bonus=5),
      period=80,
      school=Shadow,
      focus=90,
      spell=spell(
        "堕天の誓い",
        Shadow,
        "2秒のあいだ傷つかず、周りの敵の命を吸う",
        [act(Me, [Untouched(130)]), act(Me, [Harm(d(5, 8))], area=Burst(2))],
        drain=60,
      ),
    ),
    hero(
      "ウルガ",
      "戦神の大槌",
      5,
      Orc,
      Barbarian,
      hp=165,
      ac=15,
      hit=8,
      dice=d(2, 10, bonus=5),
      period=84,
      focus=90,
      spell=spell(
        "大地割り",
        Steel,
        "遠くの敵のもとへ跳び、まわりごと叩き割って気絶させる",
        [
          act(FarthestFoe, [Leap]),
          act(Me, [Harm(d(6, 8, bonus=4)), Stun(90)], area=Burst(2)),
        ],
      ),
    ),
  ]
}
