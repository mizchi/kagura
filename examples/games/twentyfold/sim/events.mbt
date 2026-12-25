///|
/// Something a run hands over, or takes when the number is below zero.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) enum Prize {
  Gold(Int32)
  Xp(Int32)
  Fate(Int32)
  Inspiration(Int32)
  /// Percent of extra hit points for the whole party, for the whole run.
  Heart(Int32)
  /// A rune or a magic item.
  Item(Int32)
  Relic(Int32)
  /// A hero of this kind with this many stars.
  Recruit(Int32, Int32)
  /// Settled when it is handed over.
  AnyRune
  AnyItem
  AnyRelic
  AnyHero(Int32)
}

///|
fn signed(value : Int32) -> String {
  if value < 0 {
    "\{value}"
  } else {
    "+\{value}"
  }
}

///|
pub fn Prize::text(self : Prize) -> String {
  match self {
    Gold(n) => "金\{signed(n)}"
    Xp(n) => "経験\{signed(n)}"
    Fate(n) => "命運\{signed(n)}"
    Inspiration(n) => "ひらめき\{signed(n)}"
    Heart(n) => "隊の最大HP\{signed(n)}%"
    Item(item) => items[item].name
    Relic(relic) => "遺物「\{relics[relic].name}」"
    Recruit(kind, stars) => "\{roster[kind].name} ★\{stars}が仲間になる"
    AnyRune => "ルーン"
    AnyItem => "魔法の品"
    AnyRelic => "遺物"
    AnyHero(tier) => "\{tier}金の英雄"
  }
}

///|
/// One thing to do at an event. Without a check it simply happens.
pub struct Choice {
  label : String
  check : (Ability, Int32)?
  /// Paid before anything is rolled.
  toll : Array[Prize]
  good : Array[Prize]
  good_text : String
  bad : Array[Prize]
  bad_text : String
}

///|
pub struct Happening {
  name : String
  text : String
  choices : Array[Choice]
}

///|
fn try_it(
  label : String,
  ability : Ability,
  against : Int32,
  good : Array[Prize],
  good_text : String,
  bad : Array[Prize],
  bad_text : String,
  toll~ : Array[Prize] = [],
) -> Choice {
  {
    label,
    check: Some((ability, against)),
    toll,
    good,
    good_text,
    bad,
    bad_text,
  }
}

///|
fn just(
  label : String,
  good : Array[Prize],
  good_text : String,
  toll~ : Array[Prize] = [],
) -> Choice {
  { label, check: None, toll, good, good_text, bad: [], bad_text: "", }
}

///|
/// In the order of the scene sheet.
pub let happenings : Array[Happening] = [
  {
    name: "石に刺さった剣",
    text: "苔むした台座に、柄まで光る剣が刺さっている。台座のまわりには、抜こうとした者たちの落とし物が散らばっている。",
    choices: [
      try_it(
        "力まかせに引き抜く",
        Might,
        14,
        [AnyItem],
        "台座ごと割れて、剣が抜けた。光がひとつの品に変わる。",
        [Fate(-2)],
        "びくともしない。みんなで腰を痛めた。",
      ),
      try_it(
        "正しい持ち主だと名乗る",
        Charm,
        15,
        [AnyRelic],
        "剣は笑うように震え、古い宝を差し出した。",
        [],
        "剣はだまったままだ。",
      ),
      just(
        "落とし物の金貨を拾う",
        [Gold(4)],
        "台座のまわりから金貨を集めた。",
      ),
    ],
  },
  {
    name: "裂け目の吊り橋",
    text: "底の見えない裂け目に、古い吊り橋がかかっている。縄は半分ほど、ネズミにかじられている。",
    choices: [
      try_it(
        "身軽な者が先に渡る",
        Grace,
        13,
        [Gold(6), AnyRune],
        "向こう岸に、先に来た誰かの荷物が残っていた。",
        [Fate(-3)],
        "縄が切れた。落ちはしなかったが、寿命が縮んだ。",
      ),
      try_it(
        "体を張って縄を支える",
        Vigor,
        12,
        [Xp(8)],
        "全員が渡りきった。隊の息が合ってきた。",
        [Fate(-1), Xp(2)],
        "何とか渡ったが、腕が上がらない。",
      ),
      just(
        "遠回りする",
        [Gold(2)],
        "時間はかかったが、道ばたで金貨を拾った。",
      ),
    ],
  },
  {
    name: "鉄の扉",
    text: "顔のついた鉄の扉が、なぞなぞを出したくてうずうずしている。わきには古い錠前もある。",
    choices: [
      try_it(
        "なぞなぞに答える",
        Wit,
        14,
        [AnyRune, AnyRune],
        "正解だ。扉は満足そうに開いた。",
        [Fate(-2)],
        "まちがいだ。扉の説教は1時間つづいた。",
      ),
      try_it(
        "話のすきに錠を開ける",
        Grace,
        13,
        [AnyRune, Gold(3)],
        "錠が小さく鳴って、開いた。",
        [Gold(-3)],
        "見つかった。通行料を取られた。",
      ),
      just(
        "また今度にする",
        [Gold(2)],
        "扉は寂しそうに、小銭をくれた。",
      ),
    ],
  },
  {
    name: "傷ついた騎士",
    text: "壁にもたれて、狐の騎士が休んでいる。鎧はへこみ、包帯はもう足りていない。",
    choices: [
      try_it(
        "手当てをする",
        Sense,
        12,
        [AnyHero(3)],
        "騎士は礼を言い、頼れる仲間を呼んでくれた。",
        [Gold(3)],
        "うまく巻けなかったが、騎士は礼に金貨をくれた。",
      ),
      just(
        "薬を分ける",
        [AnyHero(3), Gold(4)],
        "騎士はすっかり元気になり、仲間と金貨を託してくれた。",
        toll=[Fate(-3)],
      ),
      just(
        "旅の話を聞く",
        [Inspiration(1)],
        "騎士の武勇伝に、胸が熱くなった。",
      ),
    ],
  },
  {
    name: "地底の泉",
    text: "光る苔に囲まれた泉がわいている。底のほうで、何かがきらきらしている。",
    choices: [
      just(
        "水を飲んで休む",
        [Fate(5)],
        "体の芯から力がわいてきた。",
      ),
      try_it(
        "底まで潜る",
        Vigor,
        13,
        [AnyRune, AnyRune],
        "息が続いた。底のルーンをつかんで戻る。",
        [Fate(-2)],
        "途中で苦しくなり、水を飲んでしまった。",
      ),
      try_it(
        "金貨を投げて願う",
        Charm,
        12,
        [AnyRelic],
        "泉が光り、願いにこたえて宝が浮かんできた。",
        [],
        "金貨は音もなく沈んでいった。",
        toll=[Gold(-6)],
      ),
    ],
  },
  {
    name: "小悪魔の賭け",
    text: "小悪魔が札を並べて手招きしている。にこにこしすぎている。",
    choices: [
      try_it(
        "勝負に乗る",
        Charm,
        13,
        [Gold(12)],
        "勝った。小悪魔は歯ぎしりしながら金貨を払った。",
        [Gold(-5)],
        "負けた。最初から勝てる札ではなかった。",
      ),
      try_it(
        "いかさまを見抜く",
        Sense,
        15,
        [AnyRelic],
        "そでの中の札をつかんだ。口止めに宝をくれた。",
        [Fate(-3)],
        "言いがかりだと騒がれ、尻尾でたたかれた。",
      ),
      just("誘いを断る", [Xp(3)], "だまされない目が育った。"),
    ],
  },
  {
    name: "眠る巨人",
    text: "道をふさいで巨人が眠っている。いびきのたびに、懐の宝が見え隠れする。",
    choices: [
      try_it(
        "懐の宝をそっと抜く",
        Grace,
        15,
        [AnyItem, Gold(4)],
        "起こさずに抜き取った。",
        [Fate(-4)],
        "巨人が寝返りを打った。",
      ),
      try_it(
        "子守歌を歌う",
        Charm,
        13,
        [Heart(6)],
        "巨人はほほえんだ。その夢の力が隊に宿る。",
        [Fate(-1)],
        "音が外れた。巨人が眉をひそめる。",
      ),
      just(
        "足もとを通りすぎる",
        [Gold(3)],
        "落ちていた金貨だけ拾った。",
      ),
    ],
  },
  {
    name: "フクロウの書庫",
    text: "幽霊のフクロウが、誰も来ない書庫で本を並べなおしている。",
    choices: [
      try_it(
        "古文書を読む",
        Wit,
        13,
        [Xp(12)],
        "昔の戦術が、いまの隊にぴたりとはまった。",
        [Xp(3)],
        "半分も読めなかったが、挿絵は役に立った。",
      ),
      try_it(
        "本を並べるのを手伝う",
        Sense,
        13,
        [Inspiration(2)],
        "フクロウは喜び、とっておきの一節を読んでくれた。",
        [Fate(-1), Inspiration(1)],
        "棚が倒れてきた。それでもフクロウは礼を言った。",
      ),
      just(
        "一冊もらって出る",
        [Xp(5)],
        "道中で読む本ができた。",
      ),
    ],
  },
]
