///|
let side_x : Double = 528.0

///|
let side_w : Double = 424.0

///|
fn Autochess::draw_status(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  canvas.tile((39, 10), 8.0, 4.0, @kit.bad)
  canvas.text(
    44.0,
    12.0,
    "耐久 \{campaign.health}",
    color=if campaign.health <= 6 { @kit.bad } else { @kit.ink },
  )
  canvas.tile((42, 4), 122.0, 4.0, @kit.gold)
  canvas.text(160.0, 12.0, "\{campaign.gold}金", color=@kit.gold)
  draw_rounds(canvas, campaign)
  canvas.text(470.0, 12.0, "第\{campaign.round}戦")
  let fielded = campaign.fielded().length()
  canvas.text(
    side_x + 12.0,
    12.0,
    "並べた兵 \{fielded} / \{campaign.slots}",
    color=if fielded < campaign.slots { @kit.orange } else { @kit.ink },
  )
  canvas.text(
    side_x + 160.0,
    12.0,
    "再戦 あと\{campaign.rematches}回",
    color=@kit.dim,
  )
  canvas.text(
    950.0,
    12.0,
    "敵: \{theme_name(campaign.enemy().theme)}",
    align=Right,
    color=@kit.bad,
  )
}

///|
/// One mark per round: won, lost, now, to come. The last one is taller.
fn draw_rounds(canvas : @kit.Canvas, campaign : @sim.Campaign) -> Unit {
  for i in 0..<@sim.last_round {
    let x = 230.0 + i.to_double() * 19.0
    let color = if i + 1 > campaign.round {
      0x2b3448
    } else if i + 1 == campaign.round {
      @kit.sky
    } else if campaign.losses[i] > 0 {
      @kit.bad
    } else {
      @kit.good
    }
    let boss = i + 1 == @sim.last_round
    let (y, h) = if boss { (10.0, 20.0) } else { (14.0, 12.0) }
    canvas.rect(x, y, 15.0, h, color)
  }
}

///|
/// Everything around the board while preparing.
fn Autochess::draw_shopfront(self : Autochess, canvas : @kit.Canvas) -> Unit {
  self.draw_bench(canvas)
  for i in 0..<@sim.shop_size {
    self.draw_offer(canvas, i, 8.0 + i.to_double() * 138.0, 370.0)
  }
  self.draw_bonds(canvas)
  self.draw_detail(canvas)
  self.draw_money(canvas)
  self.draw_actions(canvas)
}

///|
fn Autochess::draw_bench(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  let y = bench.y
  match self.held_unit() {
    Some(unit) =>
      canvas.button(
        "sell",
        8.0,
        y,
        58.0,
        52.0,
        "売る X\n+\{unit.refund()}金",
        hotkey=Char('X'),
        color=0x7a4a3a,
      )
    None => {
      canvas.text(12.0, y + 10.0, "控え", color=@kit.dim)
      let waiting = campaign.units.length() - campaign.fielded().length()
      canvas.text(
        12.0,
        y + 30.0,
        "\{waiting}/\{@sim.bench_size}",
        color=@kit.dim,
      )
    }
  }
  for slot in 0..<@sim.bench_size {
    self.draw_bench_slot(canvas, slot)
  }
}

///|
fn Autochess::draw_bench_slot(
  self : Autochess,
  canvas : @kit.Canvas,
  slot : Int32,
) -> Unit {
  let (left, top) = bench.corner(slot, 0)
  let over = self.screen.current() == Play &&
    canvas.area("bench_\{slot}", left, top, bench.cell, bench.cell)
  let (x, y, side) = (left + 1.0, top + 1.0, bench.cell - 2.0)
  canvas.rect(x, y, side, side, 0x232c41)
  let line = if over { @kit.ink } else { @kit.panel_border }
  canvas.frame(x, y, side, side, line, line=1.0)
  guard self.campaign.at(Bench(slot)) is Some(unit) else { return }
  let (cx, cy) = bench.center(slot, 0)
  let lifted = self.dragging && unit.id == self.carried_id()
  let alpha = if lifted { 0.35 } else { 1.0 }
  draw_piece(canvas, unit.kind, cx, cy - 2.0, size=2.0, alpha~)
  draw_stars(canvas, unit.stars, cx, cy + 20.0)
  if unit.id == self.held {
    canvas.frame(x, y, side, side, @kit.gold, line=3.0)
  }
}

///|
fn Autochess::draw_offer(
  self : Autochess,
  canvas : @kit.Canvas,
  index : Int32,
  x : Double,
  y : Double,
) -> Unit {
  let campaign = self.campaign
  let w = 132.0
  guard campaign.shop[index] is Some(kind) else {
    canvas.panel(x, y, w, 110.0, fill=0x141a28)
    canvas.text(
      x + w / 2.0,
      y + 47.0,
      "売り切れ",
      align=Center,
      color=@kit.dim,
    )
    return
  }
  let stats = kind.stats()
  let copies = campaign.copies(kind, 1)
  let third = copies == 2
  canvas.button(
    "shop_\{index}",
    x,
    y,
    w,
    106.0,
    "",
    hotkey=Char("12345"[index].unsafe_to_char()),
    selected=third,
    color=0x28334f,
  )
  draw_piece(canvas, kind, x + 24.0, y + 26.0, size=2.0)
  canvas.text(x + 46.0, y + 8.0, kind_name(kind), color=kind_color(kind))
  canvas.text(
    x + w - 6.0,
    y + 8.0,
    "\{stats.cost}金",
    align=Right,
    color=if campaign.gold >= stats.cost { @kit.gold } else { @kit.bad },
  )
  if campaign.open(Bonds) {
    draw_chip(canvas, stats.home, x + 46.0, y + 30.0)
    draw_chip(canvas, stats.craft, x + 70.0, y + 30.0)
  }
  // Copies towards the next star.
  for i in 0..<3 {
    let color = if i < copies { @kit.gold } else { 0x46526f }
    canvas.rect(x + 97.0 + i.to_double() * 11.0, y + 36.0, 8.0, 8.0, color)
  }
  canvas.text(x + 8.0, y + 58.0, kind_role(kind))
  if third {
    canvas.text(x + 8.0, y + 82.0, "買うと★2", color=@kit.gold)
  } else if copies == 1 {
    canvas.text(x + 8.0, y + 82.0, "1体持っている", color=@kit.dim)
  }
  canvas.text(
    x + w - 6.0,
    y + 82.0,
    (index + 1).to_string(),
    align=Right,
    color=@kit.dim,
  )
}

///|
fn Autochess::draw_bonds(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  let (x, y, w, h) = (side_x, 42.0, 208.0, 192.0)
  canvas.panel(x, y, w, h)
  if !campaign.open(Bonds) {
    draw_locked(canvas, x, y, w, h, "特性", Bonds)
    return
  }
  canvas.text(
    x + 8.0,
    y + 7.0,
    "特性 違う兵2体か3体で",
    color=@kit.dim,
  )
  let kinds = campaign.fielded().map(unit => unit.kind)
  let counts = @sim.count_bonds(kinds)
  let after = self.bonds_after().unwrap_or(counts)
  for i, bond in @sim.bonds {
    let top = y + 30.0 + i.to_double() * 26.5
    let level = @sim.bond_level(after[i])
    draw_chip(canvas, bond, x + 8.0, top, lit=level > 0)
    let changed = after[i] != counts[i]
    let need = @sim.bond_steps[if level == 0 { 0 } else { 1 }]
    canvas.text(
      x + 34.0,
      top + 2.0,
      if changed {
        "\{counts[i]}→\{after[i]}"
      } else {
        "\{after[i].min(need)}/\{need}"
      },
      color=if after[i] > counts[i] {
        @kit.good
      } else if after[i] < counts[i] {
        @kit.bad
      } else {
        @kit.dim
      },
    )
    canvas.text(
      x + 70.0,
      top + 2.0,
      bond_effect(bond, level.max(1)),
      color=if level > 0 { @kit.ink } else { 0x6d7894 },
    )
  }
}

///|
/// A panel whose rule has not opened yet.
fn draw_locked(
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  name : String,
  feature : @sim.Feature,
) -> Unit {
  canvas.tile(locked, x + w / 2.0 - 16.0, y + h / 2.0 - 34.0, 0x4a5675)
  canvas.text(
    x + w / 2.0,
    y + h / 2.0 + 4.0,
    "\{name}は第\{feature.opens_at()}戦から",
    align=Center,
    color=@kit.dim,
  )
}

///|
/// The unit to describe: the one under the pointer, else the one in hand, else
/// the enemy that was clicked.
fn Autochess::described(self : Autochess) -> (@sim.Kind, Int32)? {
  let campaign = self.campaign
  if @kit.spot_numbers(self.hover, "shop_") is [index] &&
    campaign.shop[index] is Some(kind) {
    Some((kind, 1))
  } else if read_place(self.hover) is Some(place) &&
    campaign.at(place) is Some(unit) {
    Some((unit.kind, unit.stars))
  } else if self.held_unit() is Some(unit) {
    Some((unit.kind, unit.stars))
  } else if self.pointed_foe() is Some(index) {
    let post = campaign.enemy().posts[index]
    Some((post.kind, post.stars))
  } else {
    None
  }
}

///|
/// Describe a unit, or the next enemy when none is pointed out.
fn Autochess::draw_detail(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let (x, y, w, h) = (742.0, 42.0, 210.0, 192.0)
  canvas.panel(x, y, w, h)
  match self.described() {
    Some((kind, stars)) => self.draw_numbers(canvas, kind, stars, x, y, w)
    None => self.draw_enemy(canvas, x, y, w)
  }
}

///|
fn Autochess::draw_enemy(
  self : Autochess,
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let { theme, posts, } = self.campaign.enemy()
  canvas.text(x + 10.0, y + 10.0, "次の敵", color=@kit.dim)
  canvas.text(x + 10.0, y + 32.0, theme_name(theme), color=@kit.bad)
  canvas.paragraph(x + 10.0, y + 58.0, w - 16.0, theme_advice(theme)) |> ignore
  let worst = @sim.harm_from(posts.length())
  canvas.text(
    x + 10.0,
    y + 166.0,
    "負けると耐久 -\{@sim.harm_from(1)}から-\{worst}",
    color=if worst >= self.campaign.health { @kit.bad } else { @kit.dim },
  )
}

///|
fn Autochess::draw_numbers(
  self : Autochess,
  canvas : @kit.Canvas,
  kind : @sim.Kind,
  stars : Int32,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let stats = kind.stats()
  canvas.text(
    x + 10.0,
    y + 10.0,
    unit_name(kind, stars),
    color=kind_color(kind),
  )
  if self.campaign.open(Bonds) && kind != Warlord {
    draw_chip(canvas, stats.home, x + w - 54.0, y + 8.0)
    draw_chip(canvas, stats.craft, x + w - 30.0, y + 8.0)
  }
  fn pair(left : Double, top : Double, name : String, value : String) {
    canvas.text(left, top, name, color=@kit.dim)
    canvas.text(left + 88.0, top, value, align=Right)
  }

  pair(x + 10.0, y + 34.0, "体力", kind.hp(stars).to_string())
  pair(
    x + 110.0,
    y + 34.0,
    if kind == Healer {
      "回復"
    } else {
      "攻撃"
    },
    kind.attack(stars).to_string(),
  )
  pair(x + 10.0, y + 54.0, "守り", stats.armor.to_string())
  pair(x + 110.0, y + 54.0, "間隔", seconds(stats.period + stats.charge))
  canvas.paragraph(x + 10.0, y + 80.0, w - 16.0, kind_detail(kind)) |> ignore
}

///|
fn Autochess::draw_actions(self : Autochess, canvas : @kit.Canvas) -> Unit {
  let campaign = self.campaign
  if campaign.open(Advance) {
    canvas.button(
      "advance",
      side_x + 274.0,
      272.0,
      140.0,
      34.0,
      if campaign.advanced {
        "前借り済み"
      } else if campaign.round == @sim.last_round {
        "最後は前借りなし"
      } else {
        "前借り +\{@sim.advance_gold}金 [T]"
      },
      enabled=campaign.advance_problem() == "",
      hotkey=Char('T'),
      color=0x6b5a2a,
    )
  }
  let x = 698.0
  self.draw_shop_buttons(canvas, x, 370.0)
  let ready = campaign.can_fight()
  canvas.button(
    "fight",
    x,
    424.0,
    254.0,
    52.0,
    if !ready {
      "兵を盤に置くと戦えます"
    } else if campaign.fielded().length() == 0 {
      "戦わずに進む  [Space]"
    } else {
      "第\{campaign.round}戦を戦う  [Space]"
    },
    enabled=ready,
    hotkey=Space,
    color=go_on,
  )
}

///|
fn Autochess::draw_shop_buttons(
  self : Autochess,
  canvas : @kit.Canvas,
  x : Double,
  y : Double,
) -> Unit {
  let campaign = self.campaign
  let rerolls = campaign.open(Reroll)
  canvas.button(
    "reroll",
    x,
    y,
    124.0,
    44.0,
    if rerolls {
      "引き直し\n\{@sim.reroll_cost}金 [R]"
    } else {
      "引き直し\n第\{@sim.Feature::Reroll.opens_at()}戦から"
    },
    enabled=rerolls,
    hotkey=Char('R'),
  )
  let grows = campaign.open(Slots)
  canvas.button(
    "slot",
    x + 130.0,
    y,
    124.0,
    44.0,
    if !grows {
      "枠を増やす\n第\{@sim.Feature::Slots.opens_at()}戦から"
    } else {
      match campaign.slot_cost() {
        Some(cost) => "枠を増やす\n\{cost}金 [E]"
        None => "枠は最大\n\{@sim.max_slots}体"
      }
    },
    enabled=grows && campaign.slot_cost() is Some(_),
    hotkey=Char('E'),
  )
}
