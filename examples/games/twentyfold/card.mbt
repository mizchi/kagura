///|
/// What the card about someone shows. In a battle the numbers are the present
/// ones, with items and traits counted in.
priv struct Sketch {
  kind : Int32
  stars : Int32
  items : Array[Int32]
  hp : String
  ac : Int32
  hit : Int32
  range : Int32
  /// Whether its items can be taken back by clicking on them.
  open : Bool
}

///|
fn sketch(
  kind : Int32,
  stars : Int32,
  items : Array[Int32],
  open~ : Bool = false,
  health~ : Int32 = 0,
) -> Sketch {
  let nature = @sim.roster[kind]
  {
    kind,
    stars,
    items,
    hp: (@sim.health_at(kind, stars) * (100 + health) / 100).to_string(),
    ac: nature.ac,
    hit: nature.hit + stars - 1,
    range: nature.range,
    open,
  }
}

///|
/// A foe as it will enter the battle.
fn foe_sketch(foes : @sim.Encounter, post : @sim.Post) -> Sketch {
  sketch(post.kind, post.stars, post.items, health=foes.health)
}

///|
fn fighter_sketch(fighter : @sim.Fighter) -> Sketch {
  {
    kind: fighter.kind,
    stars: fighter.stars,
    items: fighter.items,
    hp: "\{fighter.hp}/\{fighter.max_hp}",
    ac: fighter.armor(),
    hit: fighter.hit,
    range: fighter.range,
    open: false,
  }
}

///|
/// Left edge and width of the panels on the right.
let side_x : Double = 1018.0

///|
let side_w : Double = 254.0

///|
/// Everything about one hero or monster.
fn draw_card(canvas : @kit.Canvas, y : Double, one : Sketch) -> Unit {
  let nature = @sim.roster[one.kind]
  let ours = one.kind < @sim.hero_count
  page(canvas, side_x, y, side_w, 326.0)
  let left = side_x + 14.0
  let color = if ours { tier_color(nature.tier) } else { berry }
  canvas.text(left, y + 12.0, nature.name, color~)
  stars(
    canvas,
    side_x + side_w - 14.0 - one.stars.to_double() * 7.0,
    y + 20.0,
    one.stars,
    radius=6.5,
  )
  canvas.text(left, y + 31.0, nature.title, color=twig)
  canvas.rect(left, y + 52.0, 72.0, 74.0, color)
  canvas.rect(left + 2.0, y + 54.0, 68.0, 70.0, 0xe9dcb8)
  bust(canvas, one.kind, left + 3.0, y + 55.0, 66.0, 69.0)
  let stats = left + 82.0
  canvas.text(stats, y + 52.0, "HP \{one.hp}", color=bark)
  canvas.text(stats, y + 70.0, "AC \{one.ac}  命中+\{one.hit}", color=bark)
  canvas.text(
    stats,
    y + 88.0,
    "打撃 \{nature.dice.text()}\{strength_text(one.stars)}",
    color=bark,
  )
  canvas.text(
    stats,
    y + 106.0,
    if one.range > 1 {
      "射程 \{one.range}マス"
    } else {
      "近接"
    },
    color=bark,
  )
  let mut top = y + 134.0
  if ours {
    for i, kind in nature.traits {
      let x = left + i.to_double() * 116.0
      canvas.rect(x, top, 24.0, 22.0, 0xb5722c)
      icon(canvas, trait_icon(kind), x + 2.0, top + 1.0, 20.0)
      canvas.text(x + 28.0, top + 3.0, short_name(kind), color=bark)
    }
    top += 30.0
  } else {
    for quirk in nature.quirks {
      top += canvas.paragraph(left, top, 226.0, quirk.text(), color=sea)
    }
    top += 4.0
  }
  icon(canvas, xp_icon, left - 2.0, top - 3.0, 22.0)
  canvas.text(left + 24.0, top, nature.spell.name, color=berry)
  canvas.paragraph(left, top + 20.0, 226.0, nature.spell.text, color=bark)
  |> ignore
  if ours {
    for slot in 0..<@sim.attunement {
      let x = left + slot.to_double() * 46.0
      let y = y + 278.0
      canvas.rect(x, y, 40.0, 38.0, paper_line)
      canvas.rect(x + 2.0, y + 2.0, 36.0, 34.0, paper_shade)
      if slot < one.items.length() {
        if one.open {
          canvas.area("worn_\{slot}", x, y, 40.0, 38.0) |> ignore
        }
        icon(canvas, one.items[slot], x + 2.0, y + 1.0, 36.0)
      }
    }
    if one.open && !one.items.is_empty() {
      canvas.text(
        left + 142.0,
        y + 280.0,
        "押すと\n外します",
        color=twig,
      )
    }
  }
}

///|
/// The longest folk name would not fit beside another.
fn short_name(kind : @sim.Trait) -> String {
  match kind {
    Halfling => "小人族"
    _ => kind.name()
  }
}

///|
fn strength_text(stars : Int32) -> String {
  let percent = @sim.damage_at(stars)
  if percent == 100 {
    ""
  } else {
    " ×\{@kit.tenths(percent / 10)}"
  }
}

///|
/// Names of the foes of a battle with how many there are of each.
fn foe_groups(foes : @sim.Encounter) -> Array[(Int32, Int32, Int32)] {
  let groups : Array[(Int32, Int32, Int32)] = []
  for post in foes.posts {
    match
      groups.search_by(group => group.0 == post.kind && group.1 == post.stars) {
      Some(i) => groups[i] = (post.kind, post.stars, groups[i].2 + 1)
      None => groups.push((post.kind, post.stars, 1))
    }
  }
  groups
}

///|
/// Who waits in the coming battle.
fn draw_foes(canvas : @kit.Canvas, y : Double, foes : @sim.Encounter) -> Unit {
  page(canvas, side_x, y, side_w, 326.0)
  let left = side_x + 14.0
  canvas.rect(left, y + 11.0, 30.0, 30.0, berry)
  icon(canvas, place_icon(foes.place), left + 3.0, y + 14.0, 24.0)
  canvas.text(left + 38.0, y + 10.0, foes.place.name(), color=twig)
  canvas.text(left + 38.0, y + 28.0, foes.name, color=berry)
  let used = canvas.paragraph(left, y + 54.0, 226.0, foes.words, color=bark)
  let mut top = y + 64.0 + used
  for group in foe_groups(foes) {
    let (kind, level, count) = group
    canvas.rect(left, top, 226.0, 40.0, paper_shade)
    bust(canvas, kind, left + 2.0, top + 1.0, 44.0, 38.0)
    canvas.text(left + 52.0, top + 3.0, @sim.roster[kind].name, color=bark)
    let nature = @sim.roster[kind]
    canvas.text(
      left + 52.0,
      top + 21.0,
      "HP \{@sim.health_at(kind, level) * (100 + foes.health) / 100}  AC \{nature.ac}",
      color=twig,
    )
    canvas.text(left + 218.0, top + 4.0, "×\{count}", align=Right, color=berry)
    if level > 1 {
      stars(canvas, left + 204.0, top + 30.0, level, radius=5.0)
    }
    top += 43.0
  }
}
