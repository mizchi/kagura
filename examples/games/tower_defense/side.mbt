///|
fn TowerDefense::draw_side(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  let x = 736.0
  let w = 216.0
  canvas.panel(x, 8.0, w, 524.0)
  if self.tool is Inspect(tower) {
    self.draw_inspector(canvas, tower, x, w)
  } else {
    canvas.text(x + 12.0, 20.0, "塔を建てる", color=@kit.dim)
    for i, kind in @sim.tower_kinds {
      self.draw_card(
        canvas,
        kind,
        i,
        x + 8.0,
        44.0 + i.to_double() * 74.0,
        w - 16.0,
      )
    }
  }
  let ready = self.world.boulders > 0
  canvas.button(
    "boulder",
    x + 8.0,
    282.0,
    w - 16.0,
    44.0,
    "投石 ×\{self.world.boulders}  [Q]",
    enabled=ready,
    selected=self.tool is Throw,
    hotkey=Char('Q'),
    color=0x6b4a35,
  )
  self.draw_forecast(canvas, x)
  canvas.button(
    "speed",
    x + 8.0,
    432.0,
    w - 16.0,
    30.0,
    if self.fast {
      "速さ 2倍  [F]"
    } else {
      "速さ 1倍  [F]"
    },
    hotkey=Char('F'),
  )
  let last = self.world.wave == @sim.waves.length()
  canvas.button(
    "call",
    x + 8.0,
    472.0,
    w - 16.0,
    50.0,
    if last {
      "最後の波"
    } else {
      "第\{self.world.wave + 1}波を呼ぶ\n[Space]"
    },
    enabled=self.world.can_call(),
    hotkey=Space,
    color=0x3c7a4e,
  )
}

///|
fn TowerDefense::draw_card(
  self : TowerDefense,
  canvas : @kit.Canvas,
  kind : @sim.TowerKind,
  index : Int32,
  x : Double,
  y : Double,
  w : Double,
) -> Unit {
  let open = self.world.unlocked(kind)
  let cost = kind.stats(1).cost
  canvas.button(
    build_id(kind),
    x,
    y,
    w,
    66.0,
    "",
    enabled=open,
    selected=self.tool is Place(chosen) && chosen == kind,
    hotkey=Char("123"[index].unsafe_to_char()),
  )
  if !open {
    canvas.tile((0, 10), x + 12.0, y + 16.0, @kit.dim)
    canvas.text(x + 54.0, y + 16.0, tower_name(kind), color=@kit.dim)
    canvas.text(
      x + 54.0,
      y + 36.0,
      "第\{kind.unlocked_at()}波で解放",
      color=@kit.dim,
    )
    return
  }
  canvas.tile(tower_icon(kind), x + 12.0, y + 12.0, tower_color(kind))
  canvas.text(x + 54.0, y + 10.0, tower_name(kind))
  canvas.text(
    x + w - 12.0,
    y + 10.0,
    "\{cost}",
    align=Right,
    color=if self.world.affords(cost) { @kit.gold } else { @kit.bad },
  )
  canvas.text(x + 54.0, y + 38.0, tower_trait(kind), color=0xc5d0ea)
  if kind != Bow && !self.tried.contains(kind) && canvas.tick / 20 % 2 == 0 {
    canvas.text(x + 88.0, y + 10.0, "新しい", color=@kit.good)
  }
}

///|
fn TowerDefense::draw_inspector(
  self : TowerDefense,
  canvas : @kit.Canvas,
  tower : @sim.Tower,
  x : Double,
  w : Double,
) -> Unit {
  canvas.tile(tower_icon(tower.kind), x + 12.0, 20.0, tower_color(tower.kind))
  canvas.text(
    x + 54.0,
    28.0,
    "\{tower_name(tower.kind)}の塔 Lv\{tower.level}",
    color=@kit.gold,
  )
  draw_growth(canvas, tower, x)
  match tower.upgrade_cost() {
    Some(cost) =>
      canvas.button(
        "upgrade",
        x + 8.0,
        142.0,
        w - 16.0,
        44.0,
        "強化 \{cost}  [U]",
        enabled=self.world.affords(cost),
        hotkey=Char('U'),
        color=0x7a6426,
      )
    None =>
      canvas.text(
        x + w / 2.0,
        156.0,
        "最大まで強化済み",
        align=Center,
        color=@kit.gold,
      )
  }
  canvas.button(
    "sell",
    x + 8.0,
    196.0,
    w - 16.0,
    34.0,
    "売る +\{tower.refund()}  [X]",
    hotkey=Char('X'),
  )
  canvas.button("close", x + 8.0, 238.0, w - 16.0, 32.0, "もどる  [Esc]")
}

///|
/// The tower's numbers, and what the next level makes of them.
fn draw_growth(canvas : @kit.Canvas, tower : @sim.Tower, x : Double) -> Unit {
  fn row(y : Double, name : String, value : (@sim.TowerStats) -> String) {
    canvas.text(x + 14.0, y, name, color=@kit.dim)
    canvas.text(x + 100.0, y, value(tower.stats()), align=Right)
    if tower.level < @sim.max_level {
      let next = tower.kind.stats(tower.level + 1)
      canvas.text(x + 118.0, y, "→", color=@kit.dim)
      canvas.text(x + 200.0, y, value(next), align=Right, color=@kit.good)
    }
  }

  let tenths = (value : Double) => @kit.tenths((value * 10.0).round().to_int())
  row(66.0, "威力", stats => stats.damage.to_string())
  row(90.0, "射程", stats => tenths(stats.range))
  row(114.0, "間隔", stats => tenths(stats.period.to_double() / 60.0))
}

///|
fn TowerDefense::draw_forecast(
  self : TowerDefense,
  canvas : @kit.Canvas,
  x : Double,
) -> Unit {
  let next = self.world.wave
  if next >= @sim.waves.length() {
    return
  }
  canvas.text(x + 12.0, 336.0, "次に来る敵", color=@kit.dim)
  for i, group in @sim.waves[next] {
    let gx = x + 12.0 + (i % 2).to_double() * 100.0
    let gy = 356.0 + (i / 2).to_double() * 36.0
    canvas.tile(enemy_icon(group.kind), gx, gy, enemy_color(group.kind))
    canvas.text(gx + 36.0, gy, enemy_name(group.kind))
    canvas.text(gx + 36.0, gy + 17.0, "\{group.count}体", color=@kit.dim)
  }
}
