///|
/// The choices that come with a part of the lighthouse open by themselves.
fn Workshop::open_choice(self : Workshop) -> Unit {
  if self.window == Closed && self.dawn_light == 0 {
    if self.world.must_choose_style() {
      self.window = ChooseStyle
    } else if self.world.must_choose_lens() {
      self.window = ChooseLens
    }
  }
}

///|
fn Workshop::settle_style(self : Workshop, style : @sim.Style) -> Unit {
  self.world.choose_style(style)
  self.settle(
    match style {
      Hands =>
        "網で取る星くずが\{tenths(@sim.hands_bonus)}倍になりました。網もすぐ投げ直せます。"
      Gears =>
        "仕組みの働きが\{tenths(@sim.gears_bonus)}倍になりました。3個以上まとめて取ると、しばらく2倍速で動きます。"
    },
  )
}

///|
fn Workshop::settle_lens(self : Workshop, lens : @sim.Lens) -> Unit {
  self.world.choose_lens(lens)
  self.settle(
    match lens {
      Meteors =>
        "左から金の流れ星が来ます。速いので、通り道に網を投げて待ち受けます。"
      Harbor =>
        "遠征が半分の時間で終わり、成功しやすくなりました。船を休ませずに出します。"
    },
  )
}

///|
/// Close the choice and tell what it brought.
fn Workshop::settle(self : Workshop, news : String) -> Unit {
  self.window = Closed
  self.notice.say(news)
  self.keep()
  @kit.play(LevelUp)
}

///|
priv struct Offer {
  id : String
  title : String
  icon : (Int32, Int32)
  color : Int32
  hotkey : @kit.Key
  /// What it does.
  facts : Array[String]
  /// How the game is played with it.
  play : String
}

///|
/// Two large cards side by side; pressing one takes it.
fn draw_offers(
  canvas : @kit.Canvas,
  title : String,
  lead : String,
  note : String,
  offers : Array[Offer],
) -> Unit {
  let (x, _) = @kit.window(canvas, 780.0, 420.0, title, y=60.0, head=18.0)
  canvas.text(480.0, 120.0, lead, align=Center)
  for i, offer in offers {
    let left = x + 24.0 + i.to_double() * 374.0
    let (top, w) = (156.0, 358.0)
    canvas.button(offer.id, left, top, w, 268.0, "", hotkey=offer.hotkey)
    canvas.tile(offer.icon, left + 18.0, top + 16.0, offer.color, size=3.0)
    canvas.text(
      left + 78.0,
      top + 24.0,
      offer.title,
      size=2.0,
      color=offer.color,
    )
    let mut y = top + 82.0
    for fact in offer.facts {
      canvas.rect(left + 18.0, y + 5.0, 6.0, 6.0, offer.color)
      y += canvas.paragraph(left + 32.0, y, w - 50.0, fact) + 7.0
    }
    canvas.paragraph(
      left + 18.0,
      top + 212.0,
      w - 36.0,
      offer.play,
      color=0xc5d0ea,
    )
    |> ignore
  }
  canvas.text(480.0, 446.0, note, align=Center, color=@kit.dim)
}

///|
fn Workshop::draw_style_choice(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let hand = world.hand_rate
  let machine = world.machine_rate()
  let value = world.star_value()
  let lead = if world.night == 1 {
    "いまの稼ぎは、網が毎秒 \{rate(hand)}、仕組みが毎秒 \{rate(machine)} です。"
  } else {
    let share = (world.last_net_share * 100.0).round().to_int()
    "前の夜の稼ぎは、網が \{share}%、仕組みと遠征が \{100 - share}% でした。"
  }
  let hands_facts = [
    "網で取る星くずが\{tenths(@sim.hands_bonus)}倍。\n1個 \{rate(value)} → \{rate(value * @sim.hands_bonus)}",
    "網を投げる間隔が 0.5秒 → 0.3秒",
  ]
  let both = hand + machine
  if machine > 0.0 {
    hands_facts.push(
      "いまの腕なら、合わせて\n毎秒 \{rate(both)} → \{rate(both + hand * (@sim.hands_bonus - 1.0))}",
    )
  }
  let gears_facts = [
    if machine > 0.0 {
      "仕組みの働きが\{tenths(@sim.gears_bonus)}倍。\n毎秒 \{rate(machine)} → \{rate(machine * @sim.gears_bonus)}"
    } else {
      "仕組みの働きが\{tenths(@sim.gears_bonus)}倍"
    },
    "\{@sim.chain_catch}個以上まとめて取ると、\{@sim.rush_ticks / 60}秒間 仕組みが2倍速",
  ]
  if machine > 0.0 {
    let after = hand + machine * @sim.gears_bonus
    gears_facts.push(
      "いまの腕なら、合わせて\n毎秒 \{rate(both)} → \{rate(after)}、2倍速で \{rate(after + machine * @sim.gears_bonus)}",
    )
  }
  draw_offers(
    canvas,
    "工房の流儀を選ぶ",
    lead,
    "流儀は、夜明けを迎えるたびに選び直せます。",
    [
      {
        id: "hands",
        title: "投網の流儀",
        icon: (2, 15),
        color: 0x9be0a4,
        hotkey: Char('1'),
        facts: hands_facts,
        play: "自分の網が主役になります。狙って投げ続けるほど早く進みます。",
      },
      {
        id: "gears",
        title: "歯車の流儀",
        icon: (15, 11),
        color: @kit.orange,
        hotkey: Char('2'),
        facts: gears_facts,
        play: "仕組みが主役になります。網は、2倍速を切らさないために投げます。",
      },
    ],
  )
}

///|
fn Workshop::draw_lens_choice(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  draw_offers(
    canvas,
    "レンズの使い道を選ぶ",
    "灯台の光を、空へ向けるか、港へ向けるかを決めます。",
    "使い道も、夜明けを迎えるたびに選び直せます。",
    [
      {
        id: "meteors",
        title: "流れ星を呼ぶ",
        icon: (29, 11),
        color: @kit.gold,
        hotkey: Char('1'),
        facts: [
          "\{@sim.meteor_gap}秒ごとに、金の流れ星が空を横切る",
          "網で取ると、稼ぎの\{@sim.meteor_haul.to_int()}秒分。\nいまなら 1個 \{amount(world.meteor_value())}",
        ],
        play: "速い流れ星を、通り道で待ち受けて取ります。",
      },
      {
        id: "harbor",
        title: "港を照らす",
        icon: (10, 19),
        color: @kit.violet,
        hotkey: Char('2'),
        facts: [
          "遠征の時間が半分になる。\n月なら \{@sim.Port::Moon.course().seconds}秒 → \{@sim.Port::Moon.course().seconds / 2}秒",
          "成功率が \{@sim.harbor_bonus} 上がる。\n月なら \{world.chance(Moon)}% → \{(world.chance(Moon) + @sim.harbor_bonus).min(@sim.best_chance)}%",
        ],
        play: "船を休ませずに出し、月の石で稼ぎを増やします。",
      },
    ],
  )
}
