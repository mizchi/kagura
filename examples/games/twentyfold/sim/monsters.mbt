///|
/// Index of each monster in `roster`.
pub let goblin : Int32 = 28

///|
pub let goblin_archer : Int32 = 29

///|
pub let wolf : Int32 = 30

///|
pub let rat : Int32 = 31

///|
pub let hobgoblin : Int32 = 32

///|
pub let shaman : Int32 = 33

///|
pub let ogre : Int32 = 34

///|
pub let slime : Int32 = 35

///|
pub let skeleton : Int32 = 36

///|
pub let bone_archer : Int32 = 37

///|
pub let zombie : Int32 = 38

///|
pub let ghoul : Int32 = 39

///|
pub let ghost : Int32 = 40

///|
pub let necromancer : Int32 = 41

///|
pub let spider : Int32 = 42

///|
pub let gargoyle : Int32 = 43

///|
pub let cultist : Int32 = 44

///|
pub let salamander : Int32 = 45

///|
pub let minotaur : Int32 = 46

///|
pub let bonfire : Int32 = 47

///|
pub let troll : Int32 = 48

///|
pub let drake : Int32 = 49

///|
pub let black_knight : Int32 = 50

///|
pub let imp : Int32 = 51

///|
pub let goblin_king : Int32 = 52

///|
pub let lich : Int32 = 53

///|
pub let red_dragon : Int32 = 54

///|
pub let mimic : Int32 = 55

///|
fn monsters() -> Array[Kind] {
  [
    // The mushroom mine
    monster(
      "ゴブリン",
      "いたずら者",
      1,
      [Pack],
      hp=44,
      ac=13,
      hit=4,
      dice=d(1, 6, bonus=2),
      period=66,
      focus=70,
      spell=spell("めった打ち", Steel, "続けざまに殴る", [
        act(Foe, [Harm(d(2, 6, bonus=2))]),
      ]),
    ),
    monster(
      "木の葉射ち",
      "ゴブリンの弓兵",
      1,
      [Pack],
      hp=34,
      ac=12,
      hit=4,
      dice=d(1, 6, bonus=2),
      period=72,
      range=4,
      focus=70,
      spell=spell("ひねくれ矢", Nature, "弱った相手を狙う", [
        act(WeakestFoe, [Harm(d(2, 8, bonus=2))]),
      ]),
    ),
    monster(
      "灰色狼",
      "群れの子",
      1,
      [Pack, Prowler],
      hp=44,
      ac=12,
      hit=5,
      dice=d(1, 6, bonus=2),
      period=56,
      focus=60,
      spell=spell(
        "食らいつき",
        Nature,
        "噛みついて動きを止める",
        [act(Foe, [Harm(d(2, 6)), Stun(60)])],
      ),
    ),
    monster(
      "前歯ネズミ",
      "坑道の住人",
      1,
      [],
      hp=32,
      ac=12,
      hit=4,
      dice=d(1, 4, bonus=2),
      period=48,
      focus=60,
      spell=spell("かじる", Nature, "鎧ごとかじる", [
        act(Foe, [Pierce(d(2, 6))]),
      ]),
    ),
    monster(
      "たる鎧の兵",
      "ゴブリンの番兵",
      2,
      [],
      hp=86,
      ac=16,
      hit=4,
      dice=d(1, 8, bonus=1),
      period=80,
      range=2,
      focus=80,
      spell=spell(
        "なべぶた構え",
        Steel,
        "身を守り、周りを引きつける",
        [act(Me, [Shield(d(3, 8))]), act(Me, [Taunt(180)], area=Burst(2))],
      ),
    ),
    monster(
      "仮面の呪い師",
      "ゴブリンの長老",
      2,
      [],
      hp=52,
      ac=12,
      hit=4,
      dice=d(1, 6, bonus=2),
      period=80,
      range=3,
      school=Shadow,
      focus=70,
      spell=spell(
        "呼び子の笛",
        Shadow,
        "味方をいやし、仲間を呼ぶ",
        [act(WeakestAlly, [Mend(d(2, 8))]), act(Me, [Summon(31, 1)])],
      ),
    ),
    monster(
      "寝ぼけオーガ",
      "坑道の力持ち",
      3,
      [],
      hp=170,
      ac=12,
      hit=5,
      dice=d(2, 8, bonus=3),
      period=104,
      focus=80,
      spell=spell("寝返り", Steel, "周りをまとめて押しつぶす", [
        act(Me, [Harm(d(3, 8)), Stun(60)], area=Burst(1)),
      ]),
    ),
    monster(
      "どくろスライム",
      "なんでも溶かす",
      2,
      [Regrows],
      hp=100,
      ac=10,
      hit=4,
      dice=d(1, 8, bonus=1),
      period=80,
      school=Nature,
      focus=80,
      spell=spell("溶かす", Nature, "隣の全員を溶かす", [
        act(Me, [Harm(d(3, 6))], area=Burst(1)),
      ]),
    ),
    // The sunken tomb
    monster(
      "ばけつ骸骨",
      "墓所の兵",
      1,
      [Undying],
      hp=48,
      ac=14,
      hit=5,
      dice=d(1, 8, bonus=2),
      period=68,
      focus=70,
      spell=spell("骨の剣", Steel, "力まかせに斬る", [
        act(Foe, [Harm(d(3, 6, bonus=2))]),
      ]),
    ),
    monster(
      "肋骨の射手",
      "墓所の弓兵",
      1,
      [Undying],
      hp=38,
      ac=13,
      hit=5,
      dice=d(1, 8, bonus=2),
      period=72,
      range=4,
      focus=70,
      spell=spell("骨の矢", Steel, "並んだ相手を貫く", [
        act(Foe, [Harm(d(2, 8, bonus=2))], area=Line(5)),
      ]),
    ),
    monster(
      "ぬいぐるみ屍",
      "つぎはぎの人形",
      2,
      [Undying],
      hp=100,
      ac=10,
      hit=4,
      dice=d(1, 8, bonus=3),
      period=92,
      focus=80,
      spell=spell("抱きしめる", Shadow, "つかんで離さない", [
        act(Foe, [Harm(d(2, 8)), Stun(120)]),
      ]),
    ),
    monster(
      "舌なが屍鬼",
      "腹ぺこの影",
      2,
      [Prowler],
      hp=62,
      ac=13,
      hit=6,
      dice=d(1, 8, bonus=3),
      period=56,
      focus=60,
      spell=spell("しびれ舌", Shadow, "なめて動けなくする", [
        act(Foe, [Harm(d(2, 6)), Stun(90)]),
      ]),
    ),
    monster(
      "敷布の亡霊",
      "さまよう灯",
      2,
      [Misty],
      hp=58,
      ac=12,
      hit=6,
      dice=d(1, 8, bonus=3),
      period=72,
      range=2,
      school=Shadow,
      focus=70,
      spell=spell(
        "うらめしや",
        Shadow,
        "周りの攻撃を不利にする",
        [act(Foe, [Harm(d(3, 6)), Blind(210)], area=Burst(1))],
      ),
    ),
    monster(
      "燭台の死霊術師",
      "墓所の番人",
      3,
      [],
      hp=92,
      ac=13,
      hit=6,
      dice=d(1, 10, bonus=3),
      period=80,
      range=4,
      school=Shadow,
      focus=80,
      spell=spell("起きよ骸", Shadow, "骸骨を呼び、敵を呪う", [
        act(Me, [Summon(36, 1)]),
        act(Foe, [Harm(d(3, 8))]),
      ]),
    ),
    monster(
      "しま足の大グモ",
      "糸つむぎ",
      2,
      [Prowler],
      hp=74,
      ac=13,
      hit=6,
      dice=d(1, 8, bonus=2),
      period=62,
      school=Nature,
      focus=60,
      spell=spell("糸玉", Nature, "糸でからめとる", [
        act(Foe, [Harm(d(2, 6)), Stun(120)]),
      ]),
    ),
    monster(
      "苔石のガーゴイル",
      "眠る彫像",
      3,
      [],
      hp=130,
      ac=17,
      hit=6,
      dice=d(1, 12, bonus=3),
      period=84,
      focus=80,
      spell=spell(
        "石の翼",
        Steel,
        "石に戻って身を守り、周りを打つ",
        [act(Me, [Shield(d(4, 8))]), act(Me, [Harm(d(3, 6))], area=Burst(1))],
      ),
    ),
    // The dragon's forge
    monster(
      "火の頭巾",
      "炉のしもべ",
      1,
      [],
      hp=54,
      ac=13,
      hit=6,
      dice=d(1, 8, bonus=3),
      period=70,
      range=3,
      school=Fire,
      focus=60,
      spell=spell("火の粉", Fire, "敵とその隣を焼く", [
        act(Foe, [Harm(d(3, 6))], area=Burst(1)),
      ]),
    ),
    monster(
      "えりまき火トカゲ",
      "炉の槍兵",
      2,
      [Fiery],
      hp=84,
      ac=14,
      hit=6,
      dice=d(1, 10, bonus=3),
      period=70,
      range=2,
      school=Fire,
      focus=70,
      spell=spell("火吹き", Fire, "一直線に火を吹く", [
        act(Foe, [Harm(d(3, 8))], area=Line(3)),
      ]),
    ),
    monster(
      "鈴のミノタウロス",
      "迷い道の主",
      3,
      [],
      hp=160,
      ac=14,
      hit=7,
      dice=d(2, 8, bonus=4),
      period=84,
      focus=70,
      spell=spell("突進", Steel, "遠くの相手へ突っこむ", [
        act(FarthestFoe, [Leap, Harm(d(4, 8)), Stun(75)]),
      ]),
    ),
    monster(
      "たきぎの精",
      "燃えつづける薪",
      2,
      [Fiery],
      hp=78,
      ac=12,
      hit=6,
      dice=d(1, 10, bonus=2),
      period=68,
      school=Fire,
      focus=70,
      spell=spell("はぜる", Fire, "周りに火をまき散らす", [
        act(Me, [Harm(d(4, 6))], area=Burst(1)),
      ]),
    ),
    monster(
      "鳥の巣トロール",
      "橋の下の大岩",
      3,
      [Regrows],
      hp=190,
      ac=13,
      hit=6,
      dice=d(2, 8, bonus=3),
      period=90,
      focus=90,
      spell=spell("大あくび", Nature, "傷をふさぎ、殴り飛ばす", [
        act(Me, [Mend(d(5, 8))]),
        act(Foe, [Harm(d(3, 8)), Stun(60)]),
      ]),
    ),
    monster(
      "食いしん坊の幼竜",
      "赤竜の末っ子",
      3,
      [Fiery],
      hp=150,
      ac=15,
      hit=7,
      dice=d(2, 8, bonus=3),
      period=82,
      school=Fire,
      focus=80,
      spell=spell("ちいさな息吹", Fire, "一直線に炎を吐く", [
        act(Foe, [Harm(d(5, 6))], area=Line(4)),
      ]),
    ),
    monster(
      "首なし黒騎士",
      "青い火の鎧",
      3,
      [Undying],
      hp=140,
      ac=18,
      hit=7,
      dice=d(2, 8, bonus=4),
      period=86,
      focus=80,
      spell=spell(
        "青火の斬撃",
        Shadow,
        "並んだ相手をまとめて斬る",
        [act(Foe, [Harm(d(4, 8))], area=Burst(1))],
      ),
    ),
    monster(
      "串の小悪魔",
      "台所の盗人",
      1,
      [Misty, Prowler],
      hp=48,
      ac=14,
      hit=6,
      dice=d(1, 8, bonus=2),
      period=54,
      focus=60,
      spell=spell(
        "つまみ食い",
        Shadow,
        "生命を吸う",
        [act(Foe, [Harm(d(3, 6))])],
        drain=100,
      ),
    ),
    // Bosses
    monster(
      "ゴブリン王",
      "玉座車のあるじ",
      5,
      [Boss],
      hp=330,
      ac=14,
      hit=6,
      dice=d(2, 8, bonus=2),
      period=96,
      range=2,
      focus=90,
      spell=spell(
        "王さまの号令",
        Fire,
        "子分を2体呼び、隊を急がせる",
        [
          act(Me, [Summon(28, 2)]),
          act(EveryAlly, [Haste(30, 240)]),
          act(Me, [Harm(d(3, 8))], area=Burst(1)),
        ],
      ),
    ),
    monster(
      "沈んだ墓所の賢者",
      "紙芝居の不死者",
      5,
      [Boss, Undying],
      hp=430,
      ac=15,
      hit=8,
      dice=d(2, 8, bonus=4),
      period=84,
      range=5,
      school=Shadow,
      focus=90,
      spell=spell(
        "千年の朗読",
        Shadow,
        "敵の全員を呪い、骸骨を呼ぶ",
        [act(EveryFoe, [Harm(d(3, 6)), Blind(150)]), act(Me, [Summon(36, 1)])],
        drain=20,
      ),
    ),
    monster(
      "炉の赤竜",
      "二十面の番人",
      5,
      [Boss, Fiery],
      hp=760,
      ac=17,
      hit=9,
      dice=d(3, 8, bonus=6),
      period=88,
      range=2,
      school=Fire,
      focus=90,
      spell=spell(
        "炉の息吹",
        Fire,
        "狙った相手から先を、まるごと焼きはらう",
        [
          act(FarthestFoe, [Harm(d(6, 8))], area=Line(8)),
          act(Foe, [Harm(d(3, 8)), Stun(60)], area=Burst(1)),
        ],
      ),
    ),
    monster(
      "人食い宝箱",
      "宝の守り手",
      4,
      [Boss],
      hp=240,
      ac=15,
      hit=6,
      dice=d(2, 6, bonus=3),
      period=70,
      focus=70,
      spell=spell(
        "まるのみ",
        Nature,
        "飲みこんで気絶させ、傷をふさぐ",
        [act(Foe, [Harm(d(4, 8)), Stun(120)])],
        drain=100,
      ),
    ),
  ]
}
