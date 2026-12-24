///|
let grass : Int32 = 0x2f5139

///|
let road : Int32 = 0x8a7350

///|
impl @kit.Game for TowerDefense with fn draw(self, canvas) {
  canvas.rect(0.0, 0.0, 960.0, 540.0, @kit.night)
  self.fx.shaken(canvas, () => {
    self.draw_ground(canvas)
    self.draw_traces(canvas)
    for tower in self.world.towers {
      self.draw_tower(canvas, tower)
    }
    self.draw_enemies(canvas)
    self.fx.draw(canvas)
  })
  let hovering = canvas.area(
    "board",
    board_x,
    board_y,
    @sim.columns.to_double() * cell,
    @sim.rows.to_double() * cell,
  )
  if hovering && self.screen == Play {
    self.draw_cursor(canvas)
  }
  self.draw_status(canvas)
  self.draw_side(canvas)
  let urgent = self.notice_ticks > 0
  @kit.hint_bar(
    canvas,
    board_x,
    486.0,
    720.0,
    46.0,
    if urgent {
      self.notice
    } else {
      self.hint()
    },
    color=if urgent { @kit.orange } else { @kit.sky },
  )
  match self.screen {
    Title =>
      @kit.title_card(
        canvas,
        title="峠の砦",
        goal="10回の波から城を守るタワーディフェンス。敵を通すと城の耐久が減り、0になると負けです。",
        steps=[
          {
            icon: tower_icon(Bow),
            color: tower_color(Bow),
            text: "道のそばに塔を建てる。敵は左上から入り、右下の城まで歩きます。",
          },
          {
            icon: (41, 4),
            color: @kit.gold,
            text: "敵を倒すとゴールドが入る。塔を増やすか、建てた塔をクリックして強化します。",
          },
          {
            icon: (20, 5),
            color: 0xc9b79c,
            text: "危なくなったら投石。敵をクリックすると、全部の塔がその敵を狙います。",
          },
        ],
        controls="マウスかタッチ  /  1 2 3 塔   Q 投石   Space 波   F 早送り   M 消音",
      )
    Over =>
      @kit.result_card(
        canvas,
        won=self.world.status == Won,
        title=if self.world.status == Won {
          "砦を守り切った"
        } else {
          "砦が落ちた"
        },
        lines=self.review(),
      )
    Play => ()
  }
}

///|
fn TowerDefense::draw_ground(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  for row in 0..<@sim.rows {
    for column in 0..<@sim.columns {
      let x = board_x + column.to_double() * cell
      let y = board_y + row.to_double() * cell
      if @sim.is_road(column, row) {
        canvas.rect(x, y, cell, cell, road)
        // Edge the road where it meets grass.
        for side in [(0, -1), (0, 1), (-1, 0), (1, 0)] {
          let (sx, sy) = (column + side.0, row + side.1)
          if @sim.inside(sx, sy) && !@sim.is_road(sx, sy) {
            let edge = @kit.darken(road, 0.35)
            match side {
              (0, -1) => canvas.rect(x, y, cell, 4.0, edge)
              (0, 1) => canvas.rect(x, y + cell - 4.0, cell, 4.0, edge)
              (-1, 0) => canvas.rect(x, y, 4.0, cell, edge)
              _ => canvas.rect(x + cell - 4.0, y, 4.0, cell, edge)
            }
          }
        }
      } else {
        let shade = if (column + row) % 2 == 0 {
          grass
        } else {
          @kit.darken(grass, 0.08)
        }
        canvas.rect(x, y, cell, cell, shade)
        let tuft = (column * 7 + row * 13) % 5
        if tuft < 2 {
          canvas.tile((5 + tuft, 0), x + 8.0, y + 8.0, 0x3f6448)
        }
      }
    }
  }
  // Where they come from and where they are going, until the first wave.
  if self.world.wave == 0 {
    let drift = (canvas.tick / 2 % 48).to_double() / 48.0
    for i in 0..<(@sim.road_length.to_int() / 2) {
      let at = i.to_double() * 2.0 + 1.0 + drift * 2.0
      let (x, y) = to_screen(@sim.road_point(at))
      let (nx, ny) = to_screen(@sim.road_point(at + 0.1))
      let icon = if nx > x + 1.0 {
        (24, 20)
      } else if nx < x - 1.0 {
        (26, 20)
      } else if ny > y {
        (25, 20)
      } else {
        (23, 20)
      }
      canvas.tile(icon, x - 8.0, y - 8.0, 0xd9c79c, size=1.0)
    }
  }
  let (x, y) = to_screen(@sim.road_point(@sim.road_length))
  canvas.tile((6, 19), x - 24.0, y - 30.0, @kit.ink, size=3.0)
}

///|
fn TowerDefense::draw_tower(
  self : TowerDefense,
  canvas : @kit.Canvas,
  tower : @sim.Tower,
) -> Unit {
  let (x, y) = to_screen(tower.center())
  let color = tower_color(tower.kind)
  canvas.rect(x - 20.0, y - 14.0, 40.0, 36.0, 0x222a3c)
  canvas.rect(x - 20.0, y - 20.0, 40.0, 36.0, 0x4b5672)
  canvas.frame(x - 20.0, y - 20.0, 40.0, 36.0, 0x7d8bb0)
  canvas.tile(tower_icon(tower.kind), x - 16.0, y - 18.0, color)
  for i in 0..<tower.level {
    canvas.rect(x - 14.0 + i.to_double() * 10.0, y + 14.0, 8.0, 5.0, @kit.gold)
  }
  if self.tool is Inspect(chosen) && physical_equal(chosen, tower) {
    let range = tower.stats().range * cell
    canvas.circle(x, y, range, @kit.ink, alpha=0.1)
    canvas.ring(x, y, range, @kit.gold)
    canvas.frame(x - 24.0, y - 24.0, 48.0, 48.0, @kit.gold)
  }
}

///|
fn TowerDefense::draw_enemies(
  self : TowerDefense,
  canvas : @kit.Canvas,
) -> Unit {
  for enemy in self.world.enemies {
    let (x, y) = to_screen(enemy.position())
    let (ahead, _) = to_screen(@sim.road_point(enemy.walked + 0.05))
    let size = match enemy.kind {
      Ogre => 3.0
      Rat => 1.0
      _ => 2.0
    }
    let half = 8.0 * size
    let bob = if (canvas.tick / 7 + enemy.id) % 2 == 0 { 0.0 } else { -2.0 }
    let color = if enemy.chilled > 0 {
      0x8fd8ff
    } else {
      enemy_color(enemy.kind)
    }
    // Rats and wolves are drawn facing left.
    let flip = (enemy.kind == Rat || enemy.kind == Wolf) && ahead > x
    canvas.circle(x, y + half - 2.0, half * 0.7, 0x000000, alpha=0.25)
    canvas.tile(
      enemy_icon(enemy.kind),
      x - half,
      y - half + bob,
      color,
      size~,
      flip~,
    )
    if enemy.hp < enemy.max_hp {
      let w = half * 1.8
      canvas.bar(
        x - w / 2.0,
        y - half - 8.0,
        w,
        4.0,
        enemy.hp.to_double() / enemy.max_hp.to_double(),
        @kit.good,
      )
    }
    if enemy.id == self.world.focus {
      canvas.tile((25, 14), x - 24.0, y - 24.0, @kit.bad, size=3.0)
    }
  }
}

///|
fn TowerDefense::draw_traces(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  for trace in self.traces {
    let age = trace.age.to_double() / 14.0
    let (x0, y0) = to_screen(trace.from)
    let (x1, y1) = to_screen(trace.to)
    let color = tower_color(trace.kind)
    match trace.kind {
      Bow =>
        if trace.age < 7 {
          canvas.line(x0, y0 - 8.0, x1, y1, color, alpha=1.0 - age * 1.6)
        }
      Cannon => {
        if trace.age < 5 {
          canvas.line(x0, y0 - 8.0, x1, y1, color, width=5.0, alpha=0.7)
        }
        canvas.circle(
          x1,
          y1,
          @sim.splash * cell * (0.4 + age * 0.6),
          color,
          alpha=0.55 * (1.0 - age),
        )
      }
      Frost =>
        canvas.ring(
          x0,
          y0,
          (20.0 + age * 90.0).min(120.0),
          color,
          width=4.0,
          alpha=1.0 - age,
        )
    }
  }
}

///|
/// Show what a click would do at the pointed cell.
fn TowerDefense::draw_cursor(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  let (px, py) = canvas.pointer()
  let column = ((px - board_x) / cell).floor().to_int()
  let row = ((py - board_y) / cell).floor().to_int()
  let left = board_x + column.to_double() * cell
  let top = board_y + row.to_double() * cell
  let (x, y) = (left + cell / 2.0, top + cell / 2.0)
  match self.tool {
    Throw => {
      canvas.circle(px, py, 60.0, @kit.orange, alpha=0.25)
      canvas.ring(px, py, 60.0, @kit.orange, width=3.0)
    }
    Place(kind) if self.world.tower_at(column, row) is None =>
      if !@sim.is_road(column, row) {
        let fine = self.world.build_problem(kind, column, row) == ""
        let color = if fine { @kit.good } else { @kit.bad }
        let range = kind.stats(1).range * cell
        canvas.circle(x, y, range, color, alpha=0.12)
        canvas.ring(x, y, range, color)
        canvas.frame(left, top, cell, cell, color)
        canvas.tile(tower_icon(kind), x - 16.0, y - 16.0, color, alpha=0.7)
      }
    _ => canvas.frame(left, top, cell, cell, @kit.ink, alpha=0.5)
  }
}

///|
fn TowerDefense::draw_status(self : TowerDefense, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.tile((39, 10), 10.0, 6.0, @kit.bad)
  canvas.text(
    48.0,
    14.0,
    "城の耐久 \{world.lives}",
    color=if world.lives <= 4 { @kit.bad } else { @kit.ink },
  )
  canvas.tile((41, 4), 170.0, 6.0, @kit.gold)
  canvas.text(208.0, 14.0, "\{world.gold} ゴールド", color=@kit.gold)
  if world.relief > 0 {
    canvas.text(330.0, 14.0, "救援費 \{world.relief}", color=@kit.good)
  }
  canvas.text(
    728.0,
    14.0,
    "第\{world.wave}波 / \{@sim.waves.length()}",
    align=Right,
  )
  let left = world.enemies.length() + world.waiting()
  if left > 0 {
    canvas.text(
      610.0,
      14.0,
      "残りの敵 \{left}",
      align=Right,
      color=@kit.dim,
    )
  }
}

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
  |> ignore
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
  |> ignore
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
  |> ignore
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
  |> ignore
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
  let stats = tower.stats()
  canvas.tile(tower_icon(tower.kind), x + 12.0, 20.0, tower_color(tower.kind))
  canvas.text(
    x + 54.0,
    28.0,
    "\{tower_name(tower.kind)}の塔 Lv\{tower.level}",
    color=@kit.gold,
  )
  let next = if tower.level < @sim.max_level {
    Some(tower.kind.stats(tower.level + 1))
  } else {
    None
  }
  fn row(y : Double, name : String, now : String, then : String) {
    canvas.text(x + 14.0, y, name, color=@kit.dim)
    canvas.text(x + 100.0, y, now, align=Right)
    if next is Some(_) {
      canvas.text(x + 118.0, y, "→", color=@kit.dim)
      canvas.text(x + 200.0, y, then, align=Right, color=@kit.good)
    }
  }

  fn tenths(value : Double) -> String {
    let n = (value * 10.0).round().to_int()
    "\{n / 10}.\{n % 10}"
  }

  row(
    66.0,
    "威力",
    stats.damage.to_string(),
    match next {
      Some(next) => next.damage.to_string()
      None => ""
    },
  )
  row(
    90.0,
    "射程",
    tenths(stats.range),
    match next {
      Some(next) => tenths(next.range)
      None => ""
    },
  )
  row(
    114.0,
    "間隔",
    tenths(stats.period.to_double() / 60.0),
    match next {
      Some(next) => tenths(next.period.to_double() / 60.0)
      None => ""
    },
  )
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
      |> ignore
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
  |> ignore
  canvas.button("close", x + 8.0, 238.0, w - 16.0, 32.0, "もどる  [Esc]")
  |> ignore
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
