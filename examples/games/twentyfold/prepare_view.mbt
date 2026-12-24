///|
fn Twentyfold::draw_prepare(self : Twentyfold, canvas : @kit.Canvas) -> Unit {
  guard self.run is Some(run) && run.stage is Prepare(foes) else { return }
  ground(canvas, grounds[run.floor], up=140.0)
  draw_field(canvas, ours_lit=self.held is Hero(_))
  draw_bench(canvas)
  cell_areas(canvas)
  for seat in 0..<@sim.bench {
    let (x, y) = seat_point(seat)
    canvas.area("seat_\{seat}", x - 45.0, y - 70.0, 90.0, 84.0) |> ignore
  }
  self.mark_target(canvas, run)
  self.draw_line_up(canvas, run, foes)
  self.draw_tavern(canvas, run)
  draw_traits(canvas, run.counts())
  draw_relics(canvas, run)
  self.draw_subject(canvas, run, foes)
  self.draw_bag(canvas, run)
  draw_top(canvas, run)
  self.draw_hint(canvas, self.hint(run))
  self.fx.draw(canvas)
  self.draw_held(canvas, run)
  if self.held is Nothing {
    explain_things(canvas, run, self.hover)
    self.explain_tavern(canvas, run)
  } else {
    self.explain_joining(canvas, run)
  }
}

///|
fn Twentyfold::draw_hint(
  self : Twentyfold,
  canvas : @kit.Canvas,
  hint : String,
) -> Unit {
  let text = match self.notice.text() {
    "" => hint
    text => text
  }
  if text == "" {
    return
  }
  let lines = @kit.wrap(text, 680.0)
  let w = lines.fold(init=0.0, (most, line) => most.max(@kit.text_width(line)))
  let h = lines.length().to_double() * 18.0 + 14.0
  let x = ((210.0 + 1010.0 - w) / 2.0 - 16.0).round()
  let warning = self.notice.is_warning()
  page(
    canvas,
    x,
    50.0,
    w + 32.0,
    h,
    edge=if warning { berry } else { paper_line },
  )
  canvas.text(
    x + 16.0,
    58.0,
    lines.join("\n"),
    color=if warning { berry } else { bark },
  )
}

///|
/// The seats of those who wait: a long bench at the edge of the ground.
fn draw_bench(canvas : @kit.Canvas) -> Unit {
  canvas.rect(236.0, 552.0, 770.0, 18.0, 0x1a0f08, alpha=0.35)
  plank(canvas, 232.0, 546.0, 770.0, 20.0)
  canvas.text(238.0, 548.0, "控え", color=straw)
  for seat in 0..<@sim.bench {
    let (x, _) = seat_point(seat)
    canvas.rect(x - 38.0, 550.0, 76.0, 4.0, 0x83593a)
  }
}

///|
/// Light up the place the pointer is over.
fn Twentyfold::mark_target(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  if @kit.spot_numbers(self.hover, "cell_") is [cell] {
    let ours = @sim.place_of(cell).0 < @sim.half
    if ours || foe_at(run, cell) is Some(_) {
      hex_edge(canvas, cell, if ours { honey } else { coral }, width=3.0)
    }
  }
  // How far the hero in hand, or the one described, can strike.
  let pinned = match self.pin {
    Hero(id) => run.hero(id)
    _ => None
  }
  if pinned is Some(hero) && hero.cell >= 0 {
    hex(canvas, hero.cell, honey, 0.35)
  }
}

///|
fn hero_badge(hero : @sim.Hero) -> Badge {
  {
    hp: 1.0,
    shield: 0.0,
    focus: 0.0,
    stars: hero.stars,
    items: hero.items,
    ours: true,
  }
}

///|
/// A slow breath, a little different for everyone.
fn breath(frame : Int32, id : Int32) -> Double {
  1.0 + @math.sin(frame.to_double() * 0.055 + id.to_double() * 1.7) * 0.018
}

///|
/// Monsters of the last cells are drawn larger than life, but not too large.
fn figure_scale(kind : Int32) -> Double {
  if kind >= @sim.goblin_king {
    0.86
  } else {
    plain.scale
  }
}

///|
/// Both sides as they stand, far ones first, and the bench.
fn Twentyfold::draw_line_up(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
  foes : @sim.Encounter,
) -> Unit {
  let held = match self.held {
    Hero(id) => id
    _ => -1
  }
  for row in 0..<@sim.rows {
    for column in 0..<@sim.columns {
      let cell = @sim.cell_at(column, row)
      let (x, y) = cell_point(cell)
      let y = y + 16.0
      if run.on_cell(cell) is Some(hero) {
        self.draw_hero(canvas, hero, held)
      } else if foe_at(run, cell) is Some(index) {
        let post = foes.posts[index]
        let scale = figure_scale(post.kind)
        shadow(canvas, x, y, 92.0 * scale)
        stand(canvas, idle_places[post.kind], x, y, look={
          ..plain,
          scale,
          left: true,
          tall: breath(self.frame, index + 40),
        })
        draw_badge(
          canvas,
          x,
          y - figure_height(post.kind, scale) - 14.0,
          {
            hp: 1.0,
            shield: 0.0,
            focus: 0.0,
            stars: post.stars,
            items: post.items,
            ours: false,
          },
          wide=badge_width(post.kind),
        )
      }
    }
  }
  for seat in 0..<@sim.bench {
    if run.on_seat(seat) is Some(hero) {
      self.draw_hero(canvas, hero, held)
    }
  }
}

///|
fn Twentyfold::draw_hero(
  self : Twentyfold,
  canvas : @kit.Canvas,
  hero : @sim.Hero,
  held : Int32,
) -> Unit {
  let (x, y) = hero_point(hero)
  let waits = hero.cell < 0
  let scale = if waits { 0.5 } else { plain.scale }
  let lifted = hero.id == held
  shadow(canvas, x, y, 88.0 * scale)
  stand(canvas, idle_places[hero.kind], x, y, look={
    ..plain,
    scale,
    tall: breath(self.frame, hero.id),
    alpha: if lifted {
      0.4
    } else {
      1.0
    },
  })
  if lifted {
    return
  }
  let top = y - figure_height(hero.kind, scale)
  if waits {
    if hero.stars > 1 {
      stars(canvas, x, top - 4.0, hero.stars, radius=5.0)
    }
    for i, item in hero.items {
      icon(canvas, item, x - 34.0 + i.to_double() * 16.0, y - 12.0, 16.0)
    }
  } else {
    draw_badge(canvas, x, top - 14.0, hero_badge(hero))
  }
}

///|
/// What the player holds follows the pointer.
fn Twentyfold::draw_held(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  let (x, y) = canvas.pointer()
  if x < 0.0 {
    return
  }
  match self.held {
    Hero(id) =>
      if run.hero(id) is Some(hero) {
        stand(canvas, idle_places[hero.kind], x, y + 44.0, look={
          ..plain,
          turn: @math.sin(self.frame.to_double() * 0.16) * 0.05,
          alpha: 0.92,
        })
      }
    Loot(index) =>
      if index < run.bag.length() {
        icon(canvas, run.bag[index], x - 22.0, y - 22.0, 44.0)
      }
    Nothing => ()
  }
}

///|
/// The tavern below the board: who can be hired, and what else gold buys.
fn Twentyfold::draw_tavern(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  plank(canvas, 0.0, 578.0, screen_w, 146.0)
  // Rank, lessons and new faces.
  let goal = run.next_rank()
  canvas.text(16.0, 588.0, "隊の格 \{run.rank}", color=cream)
  canvas.text(
    200.0,
    588.0,
    match goal {
      Some(goal) => "\{run.xp}/\{goal}"
      None => "最高"
    },
    align=Right,
    color=straw,
  )
  gauge(
    canvas,
    17.0,
    608.0,
    182.0,
    6.0,
    match goal {
      Some(goal) => run.xp.to_double() / goal.to_double()
      None => 1.0
    },
    0x7cc8ff,
  )
  canvas.area("about_rank", 8.0, 582.0, 200.0, 36.0) |> ignore
  knob(
    canvas,
    "learn",
    12.0,
    622.0,
    192.0,
    40.0,
    "稽古 \{@sim.lesson_price}金  [F]",
    enabled=run.can_learn(),
    hotkey=Char('F'),
    color=sea,
  )
  knob(
    canvas,
    "reroll",
    12.0,
    670.0,
    192.0,
    40.0,
    if run.free_rolls > 0 {
      "引き直し 無料  [D]"
    } else {
      "引き直し \{@sim.reroll_price}金  [D]"
    },
    enabled=run.can_reroll(),
    hotkey=Char('D'),
    color=0xa66a1e,
  )
  let count = run.shop.length()
  let gap = 6.0
  let w = (794.0 - gap * (count - 1).to_double()) / count.to_double()
  for slot, kind in run.shop {
    draw_ticket(
      canvas,
      run,
      slot,
      kind,
      214.0 + slot.to_double() * (w + gap),
      586.0,
      w,
    )
  }
  // Holding a hero turns the tavern into the place to part with it.
  if self.held is Hero(id) && run.hero(id) is Some(hero) {
    canvas.area("sell", 0.0, 578.0, 1012.0, 146.0) |> ignore
    canvas.rect(214.0, 586.0, 794.0, 126.0, 0x2a120c, alpha=0.72)
    canvas.frame(
      214.0,
      586.0,
      794.0,
      126.0,
      if self.hover == "sell" {
        honey
      } else {
        straw
      },
      line=3.0,
    )
    canvas.text(
      611.0,
      632.0,
      "ここに放すと \{@sim.worth(hero.kind, hero.stars)}金で売ります",
      align=Center,
      size=2.0,
      color=cream,
    )
  }
  knob(
    canvas,
    "hold",
    side_x,
    586.0,
    side_w,
    34.0,
    if run.held {
      "取り置き中(次も同じ顔ぶれ)"
    } else {
      "この顔ぶれを取り置く"
    },
    selected=run.held,
  )
  knob(
    canvas,
    "fight",
    side_x,
    628.0,
    side_w,
    84.0,
    "戦う\n[Space]",
    enabled=run.ready(),
    hotkey=Space,
    color=berry,
  )
}

///|
/// One face in the tavern.
fn draw_ticket(
  canvas : @kit.Canvas,
  run : @sim.Run,
  slot : Int32,
  kind : Int32,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let h = 126.0
  if kind < 0 {
    canvas.rect(x, y, w, h, dark_wood, alpha=0.6)
    canvas.frame(x, y, w, h, 0x6d4a31, line=1.0)
    return
  }
  let nature = @sim.roster[kind]
  let color = tier_color(nature.tier)
  let lit = canvas.area("shop_\{slot}", x, y, w, h)
  let can = run.can_buy(slot)
  canvas.rect(x, y, w, h, dark_wood)
  canvas.rect(x + 2.0, y + 2.0, w - 4.0, h - 4.0, color)
  canvas.rect(x + 5.0, y + 5.0, w - 10.0, h - 36.0, 0xefe2c0)
  canvas.rect(
    x + 5.0,
    y + h - 58.0,
    w - 10.0,
    27.0,
    @kit.mix(color, 0xefe2c0, 0.62),
  )
  bust(
    canvas,
    kind,
    x + w - 92.0,
    y + 7.0,
    84.0,
    88.0,
    tint=if can { 0xffffff } else { 0xb0a898 },
  )
  for i, kind in nature.traits {
    let top = y + 9.0 + i.to_double() * 27.0
    canvas.rect(x + 8.0, top, 25.0, 24.0, @kit.darken(color, 0.25))
    icon(canvas, trait_icon(kind), x + 9.0, top + 1.0, 23.0)
  }
  canvas.text(x + 9.0, y + h - 24.0, nature.name, color=cream)
  icon(canvas, gold_icon, x + w - 44.0, y + h - 29.0, 24.0)
  canvas.text(
    x + w - 8.0,
    y + h - 24.0,
    nature.tier.to_string(),
    align=Right,
    color=if run.gold >= nature.tier { cream } else { 0xffb3a0 },
  )
  let copies = run.copies(kind, 1)
  if copies >= 2 {
    canvas.rect(x + 8.0, y + 67.0, 42.0, 22.0, berry)
    canvas.text(x + 29.0, y + 70.0, "★2", align=Center, color=honey)
  } else if copies + run.copies(kind, 2) > 0 {
    canvas.rect(x + 8.0, y + 67.0, 42.0, 22.0, leaf)
    canvas.text(x + 29.0, y + 70.0, "仲間", align=Center, color=cream)
  }
  if lit {
    canvas.frame(x, y, w, h, honey, line=3.0)
  } else if copies >= 2 {
    canvas.frame(x, y, w, h, honey, line=2.0)
  }
}

///|
/// The panel on the right: whoever the pointer is over, else whoever was
/// picked, else the foes of this battle.
fn Twentyfold::draw_subject(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
  foes : @sim.Encounter,
) -> Unit {
  let y = 50.0
  let idle = self.held is Nothing
  if idle &&
    @kit.spot_numbers(self.hover, "shop_") is [slot] &&
    slot < run.shop.length() &&
    run.shop[slot] >= 0 {
    draw_card(canvas, y, sketch(run.shop[slot], 1, []))
  } else if idle && hero_at(run, self.hover) is Some(hero) {
    draw_card(
      canvas,
      y,
      sketch(hero.kind, hero.stars, hero.items, open=self.pin == Hero(hero.id)),
    )
  } else if @kit.spot_numbers(self.hover, "cell_") is [cell] &&
    foe_at(run, cell) is Some(index) {
    let post = foes.posts[index]
    draw_card(canvas, y, foe_sketch(foes, post))
  } else {
    match self.pin {
      Hero(id) if run.hero(id) is Some(hero) =>
        draw_card(
          canvas,
          y,
          sketch(hero.kind, hero.stars, hero.items, open=true),
        )
      Foe(index) if index < foes.posts.length() => {
        let post = foes.posts[index]
        draw_card(canvas, y, foe_sketch(foes, post))
      }
      _ => draw_foes(canvas, y, foes)
    }
  }
}

///|
/// How many things the bag shows at once.
let bag_page : Int32 = 15

///|
/// Runes and magic items nobody holds.
fn Twentyfold::draw_bag(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  let y = 384.0
  page(canvas, side_x, y, side_w, 188.0)
  canvas.text(side_x + 14.0, y + 11.0, "荷物", color=berry)
  if run.bag.is_empty() {
    canvas.paragraph(
      side_x + 14.0,
      y + 36.0,
      226.0,
      "戦いの報酬や行商で手に入れたルーンが、ここに入ります。",
      color=twig,
    )
    |> ignore
  }
  let pages = (run.bag.length() + bag_page - 1) / bag_page
  // Things given away can leave the last page empty.
  let shown = self.bag_shown.min((pages - 1).max(0))
  if pages > 1 {
    knob(
      canvas,
      "turn_bag",
      side_x + side_w - 96.0,
      y + 6.0,
      84.0,
      24.0,
      "\{shown + 1}/\{pages} 次へ",
    )
  }
  let first = shown * bag_page
  for i in first..<run.bag.length().min(first + bag_page) {
    let item = run.bag[i]
    let place = i - first
    let x = side_x + 13.0 + (place % 5).to_double() * 46.0
    let y = y + 34.0 + (place / 5).to_double() * 48.0
    let lit = canvas.area("bag_\{i}", x, y, 44.0, 46.0)
    canvas.rect(x, y, 43.0, 44.0, if lit { honey } else { paper_line })
    canvas.rect(x + 2.0, y + 2.0, 39.0, 40.0, paper_shade)
    icon(
      canvas,
      item,
      x + 2.0,
      y + 2.0,
      39.0,
      alpha=if self.held == Loot(i) { 0.35 } else { 1.0 },
    )
  }
}

///|
/// The odds of the tavern, when the pointer is over the rank.
fn Twentyfold::explain_tavern(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  if self.hover != "about_rank" {
    return
  }
  let odds = run
    .odds()
    .mapi((i, percent) => "\{i + 1}金の英雄 \{percent}%")
    .join("\n")
  slip(
    canvas,
    16.0,
    420.0,
    "隊の格 \{run.rank}",
    "盤に\{run.limit()}人まで並べられます。上がると、高い英雄が酒場に来やすくなります。\n\{odds}",
  )
}

///|
/// What an item in hand would become with the hero under the pointer.
fn Twentyfold::explain_joining(
  self : Twentyfold,
  canvas : @kit.Canvas,
  run : @sim.Run,
) -> Unit {
  guard self.held is Loot(index) &&
    index < run.bag.length() &&
    hero_at(run, self.hover) is Some(hero) else {
    return
  }
  let (x, y) = canvas.pointer()
  let item = run.bag[index]
  let name = @sim.roster[hero.kind].name
  match run.fitting(hero.id, item) {
    Some((_, made)) if made != item =>
      slip(
        canvas,
        x + 28.0,
        y + 20.0,
        @sim.items[made].name,
        "\{name}の持つルーンと合わさります。\n\{item_effect(made)}",
      )
    Some(_) =>
      slip(canvas, x + 28.0, y + 20.0, "\{name}に渡す", item_effect(item))
    None =>
      slip(
        canvas,
        x + 28.0,
        y + 20.0,
        name,
        "もう\{@sim.attunement}つ持っています。",
      )
  }
}
