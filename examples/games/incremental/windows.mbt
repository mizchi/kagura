///|
/// The frame of a window over the stopped game. Returns its left edge.
fn window(
  canvas : @kit.Canvas,
  y : Double,
  w : Double,
  h : Double,
  title : String,
  color : Int32,
) -> Double {
  canvas.modal()
  let x = (960.0 - w) / 2.0
  canvas.panel(x, y, w, h, border=color)
  canvas.text(480.0, y + 18.0, title, size=2.0, align=Center, color~)
  x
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
  let x = window(canvas, 60.0, 780.0, 420.0, title, @kit.gold)
  canvas.text(480.0, 120.0, lead, align=Center)
  for i, offer in offers {
    let left = x + 24.0 + i.to_double() * 374.0
    let (top, w) = (156.0, 358.0)
    canvas.button(offer.id, left, top, w, 268.0, "", hotkey=offer.hotkey)
    |> ignore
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

///|
fn Workshop::draw_voyages(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let x = window(canvas, 56.0, 800.0, 428.0, "遠征の行き先", @kit.violet)
  canvas.text(
    480.0,
    114.0,
    "船は1隻です。戻るまで次の遠征には出せません。月の石は、夜明けのあとも残ります。",
    align=Center,
  )
  let stone_percent = (@sim.stone_bonus * 100.0).round().to_int()
  for i, port in @sim.ports {
    let course = port.course()
    let left = x + 20.0 + i.to_double() * 256.0
    let (top, w) = (142.0, 248.0)
    canvas.button(
      port_id(port),
      left,
      top,
      w,
      224.0,
      "",
      hotkey=Char("123"[i].unsafe_to_char()),
    )
    |> ignore
    canvas.tile(port_icon(port), left + 14.0, top + 12.0, @kit.violet, size=3.0)
    canvas.text(left + 74.0, top + 14.0, port_name(port), size=2.0)
    fn row(y : Double, name : String, value : String, color : Int32) {
      canvas.text(left + 16.0, y, name, color=0xb7c1dc)
      canvas.text(left + w - 16.0, y, value, align=Right, color~)
    }

    row(
      top + 74.0,
      "かかる時間",
      seconds(world.voyage_ticks(port).to_double() / 60.0),
      @kit.ink,
    )
    let chance = world.chance(port)
    row(
      top + 98.0,
      "成功率",
      "\{chance}%",
      if chance >= 75 {
        @kit.good
      } else if chance >= 45 {
        @kit.gold
      } else {
        @kit.orange
      },
    )
    canvas.text(left + 16.0, top + 130.0, "成功すると", color=0xb7c1dc)
    canvas.text(
      left + w - 16.0,
      top + 150.0,
      if course.stones > 0 {
        "月の石 \{course.stones}個"
      } else {
        "星くず \{amount(world.voyage_dust(port))}"
      },
      align=Right,
      color=@kit.gold,
    )
    canvas.text(
      left + w - 16.0,
      top + 170.0,
      if course.stones > 0 {
        "全部の稼ぎ +\{course.stones * stone_percent}%"
      } else {
        "稼ぎの\{course.haul}秒分"
      },
      align=Right,
      color=0xb7c1dc,
    )
  }
  canvas.text(
    480.0,
    382.0,
    "失敗すると: 星くず \{amount(world.salvage_dust())} と海図1枚。海図1枚で、全部の成功率がずっと \{@sim.chart_bonus} 上がります。",
    align=Center,
    color=@kit.sky,
  )
  canvas.text(
    480.0,
    404.0,
    "いま 月の石 \{world.stones}個 / 海図 \{world.charts}枚",
    align=Center,
    color=@kit.dim,
  )
  canvas.button("close", 390.0, 434.0, 180.0, 36.0, "もどる  [Esc]")
  |> ignore
}

///|
fn Workshop::draw_dawn(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let more = world.new_seeds()
  let x = window(canvas, 40.0, 740.0, 460.0, "夜明けを迎える", @kit.gold)
  canvas.text(
    480.0,
    94.0,
    "夜をやり直します。集めた量に応じて星の種をもらい、前より速く進めます。",
    align=Center,
  )
  let (top, w) = (128.0, 338.0)
  let (left, right) = (x + 24.0, x + 378.0)
  canvas.rect(left, top, w, 178.0, 0x1c3328)
  canvas.frame(left, top, w, 178.0, @kit.good, line=1.0)
  canvas.text(left + 16.0, top + 12.0, "残るもの", color=@kit.good)
  let kept = [
    "灯台 \{world.floor}段",
    "星の種 \{world.seeds} → \{world.seeds + more}個",
    "月の石 \{world.stones}個",
    "海図 \{world.charts}枚",
  ]
  if world.voyage is Some(_) {
    kept.push("遠征中の船")
  }
  for i, line in kept {
    canvas.text(left + 16.0, top + 40.0 + i.to_double() * 26.0, line)
  }
  canvas.rect(right, top, w, 178.0, 0x35202a)
  canvas.frame(right, top, w, 178.0, @kit.bad, line=1.0)
  canvas.text(right + 16.0, top + 12.0, "消えるもの", color=@kit.bad)
  let machines = @sim.goods
    .filter(good => good.is_machine() && world.count(good) > 0)
    .map(good => "\{good_name(good)}\{world.count(good)}")
    .join("、")
  for
    i, line in [
      "星くず \{amount(world.dust)}",
      if machines == "" {
        "仕組み"
      } else {
        machines
      },
      "磨き布\{world.count(Cloth)}、網\{world.count(Net)}、笛\{world.count(Flute)}",
      "流儀とレンズの使い道(選び直せる)",
    ] {
    canvas.text(right + 16.0, top + 40.0 + i.to_double() * 26.0, line)
  }
  canvas.text(
    480.0,
    324.0,
    "全部の稼ぎ \{tenths(world.blessing())}倍 → \{tenths(world.blessing(more_seeds=more))}倍",
    size=2.0,
    align=Center,
    color=@kit.gold,
  )
  let need = @sim.seeds_need(world.seeds + more + 1) - world.gathered
  let wait = match world.wait_for(world.dust + need) {
    Some(wait) => "(約\{seconds(wait)})"
    None => ""
  }
  canvas.text(
    480.0,
    368.0,
    "次の種まで、あと \{amount(need)}\{wait}",
    align=Center,
  )
  canvas.text(
    480.0,
    392.0,
    "種は、いちばん多く集めた夜の量で決まります。早くやり直しても得にはなりません。",
    align=Center,
    color=@kit.dim,
  )
  canvas.button(
    "close",
    x + 60.0,
    432.0,
    270.0,
    46.0,
    "もう少し集める  [Esc]",
  )
  |> ignore
  canvas.button(
    "accept",
    x + 410.0,
    432.0,
    270.0,
    46.0,
    "種 +\{more} で夜明けへ  [Enter]",
    hotkey=Enter,
    color=0x9a5a34,
  )
  |> ignore
}

///|
fn Workshop::draw_menu(self : Workshop, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let x = window(canvas, 70.0, 560.0, 400.0, "休憩中", @kit.sky)
  for
    i, line in [
      "空をクリック: 網を投げる(押したままで投げ続ける)", "1〜7: 買う(押したままで続けて買う)",
      "T: 灯台を建てる   E: 遠征   R: 夜明け", "M: 音を消す / 出す",
    ] {
    canvas.text(x + 40.0, 130.0 + i.to_double() * 26.0, line)
  }
  canvas.text(
    480.0,
    250.0,
    "星の種 \{world.seeds}個 / 月の石 \{world.stones}個 / 海図 \{world.charts}枚",
    align=Center,
    color=@kit.gold,
  )
  canvas.text(
    480.0,
    276.0,
    "進み具合は、このブラウザに自動で保存されます。",
    align=Center,
    color=@kit.dim,
  )
  canvas.button(
    "close",
    x + 130.0,
    312.0,
    300.0,
    48.0,
    "つづける  [Enter]",
    hotkey=Enter,
    color=0x3c7a4e,
  )
  |> ignore
  canvas.button(
    "fresh",
    x + 130.0,
    384.0,
    300.0,
    40.0,
    if self.sure {
      "もう一度押すと、続きを消して始めます"
    } else {
      "最初から始める"
    },
    color=if self.sure { 0x8a3a3a } else { @kit.button_fill },
  )
  |> ignore
}
