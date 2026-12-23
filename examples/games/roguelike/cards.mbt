///|
/// Whatever is under the pointer, or was picked, explained beside it.
fn Rogue::draw_cards(
  self : Rogue,
  canvas : @kit.Canvas,
  hovering : Bool,
) -> Unit {
  let world = self.world
  let (x, y) = canvas.pointer()
  if hovering && self.auto == Still {
    self.draw_cell_card(canvas, self.cell_under(x, y))
  } else {
    let spot = canvas.spot_at(x, y)
    for monster in world.visible() {
      let under = spot is Some(spot) && spot.id == "foe\{monster.id}"
      if under || monster.id == self.watched {
        self.draw_monster_card(canvas, monster)
        break
      }
    }
    if self.picked < 0 && spot is Some(spot) {
      for slot in 0..<world.pack.length() {
        if spot.id == "item\{slot}" {
          self.draw_item_card(canvas, slot)
        }
      }
    }
  }
  if self.picked >= 0 {
    self.draw_item_card(canvas, self.picked)
  }
}

///|
fn Rogue::draw_monster_card(
  self : Rogue,
  canvas : @kit.Canvas,
  monster : @sim.Monster,
) -> Unit {
  let world = self.world
  let kind = monster.kind
  let duel = world.duel(monster)
  let how = if world.knowledge.record(kind).trait_seen || kind == Rat {
    monster_trait(kind)
  } else {
    "戦い方はまだ分かりません。"
  }
  let first = if monster.mood is Asleep {
    "寝ているので、最初の一打は2倍です。"
  } else {
    ""
  }
  let (x, y) = self.center_of(monster.at)
  @kit.tooltip(
    canvas,
    if x > 420.0 {
      x - 296.0
    } else {
      x + 24.0
    },
    y - 30.0,
    monster_name(kind) + "  HP \{monster.hp}",
    "\{range_text(duel.fewest, duel.most)}回打つと倒せます。\{first}1回の傷は最大\{world.worst_wound(kind)}で、\{duel.blows}回打たれると倒れます。\{how}",
    color=monster_color(kind),
    width=272.0,
  )
}

///|
/// What a click on this cell would mean.
fn Rogue::draw_cell_card(
  self : Rogue,
  canvas : @kit.Canvas,
  at : Int32,
) -> Unit {
  let world = self.world
  let floor = world.floor()
  let target = world.visible().iter().find_first(monster => monster.at == at)
  if target is Some(monster) {
    self.draw_monster_card(canvas, monster)
    return
  }
  if !floor.known[at] || !floor.walkable(at) {
    return
  }
  let (x, y) = self.to_screen(cell_place(at))
  canvas.frame(x, y, tile, tile, @kit.gold, line=2.0)
  let thing = if floor.loot_at(at) is Some(loot) && loot.marked {
    match loot.item {
      Dose(effect) => item_name(world, effect)
      Arm(weapon) => {
        let (low, high) = weapon.damage()
        "\{weapon_name(weapon)} \{low}〜\{high}"
      }
      Plate => "防具"
    }
  } else {
    match floor.cells[at] {
      Down => "下り階段"
      Up => "上り階段"
      VaultDoor => "かぎ穴の扉"
      Light => "地の底の灯"
      _ => ""
    }
  }
  let step = if world.foes().length() > 0 && @sim.gap(at, world.at) <= 1 {
    let worst = world.threat(at)
    if at == world.at {
      "待つと 最大-\{worst}"
    } else {
      "動くと 最大-\{worst}"
    }
  } else {
    ""
  }
  let mut top = y - 24.0
  for text in [thing, step] {
    if text != "" {
      let w = @kit.text_width(text) + 14.0
      let left = (x + 16.0 - w / 2.0).max(board_x).min(708.0 - w)
      canvas.panel(left, top, w, 22.0, fill=0x0f1522, border=@kit.gold)
      canvas.text(left + 7.0, top + 3.0, text)
      top -= 24.0
    }
  }
}

///|
fn Rogue::draw_item_card(
  self : Rogue,
  canvas : @kit.Canvas,
  slot : Int32,
) -> Unit {
  let world = self.world
  let effect = world.pack[slot].effect
  let picked = self.picked == slot
  let w = 330.0
  let rows = self
    .describe(slot)
    .map(line => (@kit.wrap(line.0, w - 28.0), line.1))
  let tall = rows.fold(init=0.0, (sum, row) => {
    sum + row.0.length().to_double() * 18.0 + 4.0
  })
  let h = 40.0 + tall + (if picked { 46.0 } else { 6.0 })
  let (x, y) = (380.0, 452.0 - h)
  canvas.panel(x, y, w, h, fill=0x0f1522, border=item_color(world, effect))
  canvas.tile(
    item_icon(effect),
    x + 12.0,
    y + 11.0,
    item_color(world, effect),
    size=1.0,
  )
  canvas.text(x + 34.0, y + 11.0, item_name(world, effect), color=@kit.gold)
  canvas.text(
    x + w - 12.0,
    y + 11.0,
    "\{world.pack[slot].count}個",
    color=@kit.dim,
    align=Right,
  )
  let mut top = y + 34.0
  for row in rows {
    canvas.text(x + 14.0, top, row.0.join("\n"), color=row.1)
    top += row.0.length().to_double() * 18.0 + 4.0
  }
  if picked {
    let verb = if effect.is_potion() { "飲む" } else { "読む" }
    canvas.button(
      "use",
      x + 14.0,
      top + 2.0,
      180.0,
      34.0,
      "\{verb} [Enter]",
      hotkey=Enter,
      color=0x3c7a4e,
    )
    |> ignore
    canvas.button("close", x + 204.0, top + 2.0, 112.0, 34.0, "やめる")
    |> ignore
  }
}

///|
fn Rogue::draw_perks(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.modal(alpha=0.55)
  let (x, y, w) = (170.0, 150.0, 620.0)
  canvas.panel(x, y, w, 210.0, border=@kit.gold)
  canvas.text(
    480.0,
    y + 18.0,
    "レベル\{world.level}",
    size=1.5,
    align=Center,
    color=@kit.gold,
  )
  canvas.text(
    480.0,
    y + 50.0,
    "伸ばすものを1つ選びます",
    align=Center,
  )
  let (low, high) = world.attack_range()
  for i, perk in perks {
    let left = x + 20.0 + i.to_double() * 196.0
    let full = perk == Breath && world.recovery() <= 2
    let lines = match perk {
      Vigor =>
        "HPの最大\n\{world.max_hp}→\{world.max_hp + @sim.vigor_gain}"
      Strength => "攻撃\n\{low}〜\{high}→\{low + 1}〜\{high + 1}"
      Breath =>
        if full {
          "これ以上は\n伸びません"
        } else {
          "HPが1もどる間\n\{world.recovery()}→\{world.recovery() - 1}ターン"
        }
    }
    canvas.text(left + 94.0, y + 84.0, lines, align=Center)
    canvas.button(
      "perk\{i}",
      left,
      y + 138.0,
      188.0,
      46.0,
      "\{perk_name(perk)}  [\{i + 1}]",
      hotkey=Char("123"[i].unsafe_to_char()),
      enabled=!full,
      color=0x3c7a4e,
    )
    |> ignore
  }
}
