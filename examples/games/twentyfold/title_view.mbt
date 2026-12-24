///|
fn Twentyfold::draw_title(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  ground(canvas, title_picture)
  let (page_index, left, top, w, h, _) = icon_places[logo_icon]
  canvas.image(
    pages[figure_pages + page_index],
    (left.to_double(), top.to_double(), w.to_double(), h.to_double()),
    70.0,
    54.0,
    510.0,
    510.0 * h.to_double() / w.to_double(),
  )
  if loading() {
    canvas.text(
      325.0,
      400.0,
      "絵を読みこんでいます" + "…",
      align=Center,
      color=cream,
    )
    return
  }
  canvas.rect(94.0, 236.0, 462.0, 60.0, 0x10202c, alpha=0.5)
  canvas.paragraph(
    110.0,
    248.0,
    430.0,
    "英雄を雇って盤に並べると、戦いはd20の判定で自動で進みます。3階の迷宮を、分かれ道を選びながら下ります。",
    color=cream,
  )
  |> ignore
  let y = self.draw_departures(canvas, 322.0) + 76.0
  canvas.text(110.0, y, "難易度", color=honey)
  for level, name in @sim.difficulty_names {
    knob(
      canvas,
      "level_\{level}",
      110.0 + level.to_double() * 87.0,
      y + 24.0,
      82.0,
      40.0,
      if level <= self.record.open {
        name
      } else {
        "？"
      },
      enabled=level <= self.record.open,
      selected=level == self.difficulty,
    )
  }
  canvas.text(
    110.0,
    y + 76.0,
    level_text(self.record, self.difficulty),
    color=cream,
  )
  canvas.text(
    110.0,
    y + 98.0,
    "踏破すると、次の難易度を選べるようになります。",
    color=straw,
  )
  canvas.text(
    110.0,
    680.0,
    "マウスかタッチで操作します。Mで音を消せます。",
    color=straw,
  )
}

///|
/// The ways into the maze, from `y` down. Returns the top of the last one.
fn Twentyfold::draw_departures(
  self : Twentyfold,
  canvas : @kit.Canvas,
  y : Double,
) -> Double {
  let mut y = y
  if self.run is Some(run) {
    knob(
      canvas,
      "resume",
      110.0,
      y,
      430.0,
      54.0,
      "続きから  第\{run.floor + 1}階 \{@sim.floor_names[run.floor]}・\{@sim.difficulty_names[run.difficulty]}  [Enter]",
      hotkey=Enter,
      color=leaf,
    )
    y += 68.0
  }
  // Enter never throws a saved run away, unless this button has the focus.
  if self.run is Some(_) {
    knob(
      canvas,
      "start",
      110.0,
      y,
      430.0,
      54.0,
      "新しい旅に出る(いまの旅は消えます)",
      color=berry,
    )
  } else {
    knob(
      canvas,
      "start",
      110.0,
      y,
      430.0,
      54.0,
      "旅に出る  [Enter]",
      hotkey=Enter,
      color=berry,
    )
  }
  y
}

///|
fn level_text(record : Record, level : Int32) -> String {
  let cleared = record.cleared[level]
  let best = record.best[level]
  if cleared > 0 {
    "踏破 \{cleared}回"
  } else if best > 0 {
    "いちばん遠くまで: 第\{best / @sim.depth + 1}階の\{best % @sim.depth + 1}つ目"
  } else {
    "まだ記録がありません"
  }
}

///|
/// Whose picture stands for each backer, and what they say.
let patrons : Array[(Int32, String, String)] = [
  (
    0, "酒場のアナグマ", "うちの常連を連れていきな。つけは宝で払ってもらうよ。",
  ),
  (
    2, "占いのカメ", "玉に見えたのは、この二人と、この品。あとは運しだい。",
  ),
  (
    3, "鍛冶屋のモグラ", "腕は保証する。底で見つけた鉄は、少し分けてくれ。",
  ),
]

///|
fn Twentyfold::draw_embark(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) && run.stage is Embark(offers) else { return }
  ground(canvas, title_picture)
  canvas.rect(0.0, 0.0, screen_w, screen_h, 0x140b1c, alpha=0.55)
  title_plate(
    canvas, "後ろ盾を選ぶ", "遺物を1つと、最初の英雄を2人もらえます。遺物は旅の終わりまで働きます。",
  )
  for i, offer in offers {
    let x = 120.0 + i.to_double() * 352.0
    let y = 166.0
    let lit = canvas.area("patron_\{i}", x, y, 336.0, 500.0)
    page(canvas, x, y, 336.0, 500.0, edge=if lit { honey } else { paper_line })
    let (face, name, words) = patrons[i % patrons.length()]
    shadow(canvas, x + 64.0, y + 118.0, 90.0)
    stand(canvas, folk_places[face], x + 64.0, y + 118.0, look={
      ..plain,
      scale: 0.86,
      tall: breath(self.frame, i),
    })
    canvas.text(x + 126.0, y + 22.0, name, color=berry)
    canvas.paragraph(x + 126.0, y + 46.0, 194.0, words, color=twig) |> ignore
    // The relic.
    canvas.rect(x + 16.0, y + 134.0, 304.0, 104.0, paper_shade)
    icon(canvas, relic_icon(offer.relic), x + 22.0, y + 150.0, 64.0)
    let relic = @sim.relics[offer.relic]
    canvas.text(x + 94.0, y + 146.0, relic.name, color=bark)
    canvas.paragraph(x + 94.0, y + 168.0, 216.0, relic.text, color=twig)
    |> ignore
    // The two heroes.
    for j, kind in offer.heroes {
      let nature = @sim.roster[kind]
      let top = y + 246.0 + j.to_double() * 98.0
      canvas.rect(x + 16.0, top, 304.0, 92.0, paper_shade)
      canvas.rect(x + 16.0, top, 5.0, 92.0, tier_color(nature.tier))
      bust(canvas, kind, x + 26.0, top + 4.0, 78.0, 86.0)
      canvas.text(x + 112.0, top + 8.0, nature.name, color=bark)
      canvas.text(x + 112.0, top + 28.0, nature.title, color=twig)
      for k, one in nature.traits {
        let left = x + 112.0 + k.to_double() * 104.0
        canvas.rect(left, top + 54.0, 26.0, 26.0, 0xb5722c)
        icon(canvas, trait_icon(one), left + 2.0, top + 56.0, 22.0)
        canvas.text(left + 30.0, top + 59.0, short_name(one), color=bark)
      }
    }
    let lit = canvas.points_at("patron_\{i}")
    canvas.text(
      x + 168.0,
      y + 458.0,
      if lit {
        "この後ろ盾と行く"
      } else {
        "クリックで選ぶ"
      },
      align=Center,
      color=if lit { berry } else { twig },
    )
  }
  knob(canvas, "leave_run", 1160.0, 14.0, 108.0, 30.0, "表紙へ")
}

///|
/// The end of a run: how far it went, and with whom.
fn Twentyfold::draw_over(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) else { return }
  let won = run.stage is Ended(true)
  if won {
    ground(canvas, title_picture)
  } else {
    ground(canvas, grounds[floor_of(run)])
    canvas.rect(0.0, 0.0, screen_w, screen_h, 0x1a1030, alpha=0.6)
  }
  let (x, y) = if won { (70.0, 70.0) } else { (350.0, 70.0) }
  let w = 580.0
  page(canvas, x, y, w, 420.0)
  let middle = x + w / 2.0
  canvas.text(
    middle,
    y + 28.0,
    if won {
      "迷宮を踏破した"
    } else {
      "旅はここまで"
    },
    size=2.0,
    align=Center,
    color=if won { leaf } else { berry },
  )
  canvas.text(
    middle,
    y + 70.0,
    if won {
      "二十面の底で、炉の火が静かになりました。"
    } else {
      "命運が尽きました。最後の相手は「\{run.last_foe}」です。"
    },
    align=Center,
    color=bark,
  )
  let rows = [
    ("難易度", @sim.difficulty_names[run.difficulty]),
    (
      "進んだ道のり",
      if won {
        "3階すべて"
      } else {
        "第\{run.floor + 1}階 \{@sim.floor_names[run.floor]}"
      },
    ),
    ("戦い", "\{run.wins}勝 \{run.losses}敗"),
    ("倒した敵", "\{run.felled}"),
    ("隊の格", "\{run.rank}"),
  ]
  for i, row in rows {
    let top = y + 108.0 + i.to_double() * 26.0
    canvas.text(x + 130.0, top, row.0, color=twig)
    canvas.text(x + w - 130.0, top, row.1, align=Right, color=bark)
  }
  for i, relic in run.relics {
    if i >= 12 {
      break
    }
    icon(
      canvas,
      relic_icon(relic),
      middle -
      run.relics.length().min(12).to_double() * 21.0 +
      i.to_double() * 42.0,
      y + 250.0,
      40.0,
    )
  }
  if won && run.difficulty < @sim.difficulty_names.length() - 1 {
    canvas.text(
      middle,
      y + 306.0,
      "難易度「\{@sim.difficulty_names[run.difficulty + 1]}」を選べるようになりました。",
      align=Center,
      color=sea,
    )
  }
  knob(
    canvas,
    "retry",
    middle - 230.0,
    y + 346.0,
    220.0,
    48.0,
    "もう一度旅に出る",
    color=berry,
  )
  knob(
    canvas,
    "title",
    middle + 10.0,
    y + 346.0,
    220.0,
    48.0,
    "表紙へ戻る",
  )
  draw_party(
    canvas,
    run,
    self.frame,
    if won {
      360.0
    } else {
      640.0
    },
    650.0,
    84.0,
  )
}
