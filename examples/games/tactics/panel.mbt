///|
let panel_x : Double = 736.0

///|
let panel_w : Double = 216.0

///|
fn Tactics::draw_panel(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  canvas.panel(panel_x, 8.0, panel_w, 524.0)
  if world.turn == Red {
    self.draw_log(canvas, "敵の番")
  } else {
    match self.focus {
      Picked(unit, _) | Foe(unit) => self.draw_unit(canvas, unit)
      Placed(unit, _, cell, target) =>
        self.draw_orders(canvas, unit, cell, target)
      Shop(cell) => self.draw_shop(canvas, cell)
      Nothing | Ground(_) => self.draw_log(canvas, "あなたの番")
    }
  }
  self.draw_terrain(canvas)
  let mine = world.turn == Blue && world.winner is None
  let ready = self.ready().length()
  canvas.button(
    "next_unit",
    panel_x + 8.0,
    432.0,
    118.0,
    32.0,
    "次の部隊 [N]",
    enabled=mine && ready > 0,
    hotkey=Char('N'),
  )
  |> ignore
  canvas.button(
    "speed",
    panel_x + 132.0,
    432.0,
    76.0,
    32.0,
    if self.fast {
      "3倍 [F]"
    } else {
      "1倍 [F]"
    },
    selected=self.fast,
    hotkey=Char('F'),
  )
  |> ignore
  canvas.button(
    "end",
    panel_x + 8.0,
    472.0,
    panel_w - 16.0,
    50.0,
    if world.turn == Red {
      "敵の番です"
    } else if self.leaving {
      "本当に終わる\n[Space]"
    } else {
      "ターン終了\n[Space]"
    },
    enabled=mine,
    selected=mine && (self.leaving || (ready == 0 && !self.can_shop())),
    hotkey=Space,
    color=if self.leaving { 0x8a5a2a } else { 0x3c7a4e },
  )
  |> ignore
}

///|
/// Nothing selected: what the enemy did, and what the ground is worth.
fn Tactics::draw_log(
  self : Tactics,
  canvas : @kit.Canvas,
  title : String,
) -> Unit {
  let world = self.world
  let x = panel_x + 12.0
  canvas.text(x, 20.0, title, color=team_color(world.turn))
  canvas.text(
    panel_x + panel_w - 12.0,
    20.0,
    "\{world.round}ターン目",
    align=Right,
    color=@kit.dim,
  )
  if world.turn == Blue {
    canvas.text(
      x,
      46.0,
      "動ける部隊 \{self.ready().length()} / \{world.army(Blue).length()}",
    )
  }
  canvas.text(x, 80.0, "敵がしたこと", color=@kit.dim)
  if self.log.length() == 0 {
    canvas.text(
      x,
      102.0,
      if world.turn == Red {
        "移動しています"
      } else {
        "攻撃や占領はなし"
      },
      color=@kit.dim,
    )
  }
  let skipped = (self.log.length() - 6).max(0)
  for i in 0..<self.log.length().min(6) {
    canvas.text(x, 102.0 + i.to_double() * 20.0, self.log[skipped + i])
  }
  canvas.text(x, 240.0, "攻撃を減らす地形", color=@kit.dim)
  for i, row in [((3, 1), 0x8fd07a, "森", 1), ((0, 19), 0xe9e6da, "家", 1)] {
    let top = 262.0 + i.to_double() * 24.0
    canvas.tile(row.0, x, top, row.1, size=1.0)
    canvas.text(x + 22.0, top, "\{row.2} -\{row.3}")
  }
  canvas.polygon(
    [(x + 100.0, 277.0), (x + 108.0, 263.0), (x + 116.0, 277.0)],
    0xb39c82,
  )
  canvas.text(x + 122.0, 262.0, "山 -2")
  canvas.tile((6, 19), x + 100.0, 286.0, 0xe9e6da, size=1.0)
  canvas.text(x + 122.0, 286.0, "本陣 -2")
}

///|
fn owner_name(side : @sim.Side) -> String {
  match side {
    Blue => "あなたの"
    Red => "敵の"
  }
}

///|
/// One unit's numbers, and its damage against every kind on this map.
fn Tactics::draw_unit(
  self : Tactics,
  canvas : @kit.Canvas,
  unit : @sim.Troop,
) -> Unit {
  let x = panel_x + 12.0
  let stats = unit.kind.stats()
  draw_symbol(canvas, unit.kind, x, 20.0, 2.0, team_color(unit.side))
  canvas.text(x + 42.0, 20.0, owner_name(unit.side), color=@kit.dim)
  canvas.text(x + 42.0, 38.0, unit_name(unit.kind), color=team_color(unit.side))
  canvas.text(x, 64.0, "耐久 \{unit.hp}/\{@sim.full_hp}")
  canvas.bar(
    x + 96.0,
    66.0,
    96.0,
    12.0,
    unit.hp.to_double() / @sim.full_hp.to_double(),
    if unit.hp <= 4 {
      @kit.gold
    } else {
      @kit.good
    },
  )
  let reach = if stats.near == stats.far {
    "隣だけ"
  } else {
    "\{stats.near}〜\{stats.far}マス"
  }
  canvas.text(x, 86.0, "歩き \{stats.pace}   攻撃 \{reach}")
  canvas.text(x, 112.0, unit_trait(unit.kind), color=0xc5d0ea)
  canvas.text(x, 160.0, "与えるダメージ", color=@kit.dim)
  let kinds = self.kinds()
  for i, kind in kinds {
    let left = x + i.to_double() * 49.0
    canvas.rect(left, 180.0, 45.0, 58.0, 0x10141f)
    draw_symbol(
      canvas,
      kind,
      left + 6.0,
      182.0,
      2.0,
      team_color(unit.side.other()),
    )
    let damage = @sim.strike(unit.kind, unit.hp, kind, 0)
    canvas.text(
      left + 22.0,
      218.0,
      damage.to_string(),
      align=Center,
      color=if damage >= 6 {
        @kit.good
      } else if damage <= 2 {
        @kit.bad
      } else {
        @kit.ink
      },
    )
  }
  canvas.text(x, 244.0, "平地にいる相手への数", color=@kit.dim)
  if unit.side == Blue && self.stage > 0 {
    canvas.polygon([(x, 267.0), (x + 13.0, 267.0), (x + 13.0, 280.0)], @kit.bad)
    canvas.text(x + 20.0, 266.0, "次の番に敵が届く", color=@kit.dim)
  }
  canvas.button(
    "cancel",
    panel_x + 8.0,
    290.0,
    panel_w - 16.0,
    34.0,
    if unit.side == Blue {
      "取り消す  [Esc]"
    } else {
      "もどる  [Esc]"
    },
  )
  |> ignore
}

///|
/// Kinds of unit this map can show.
fn Tactics::kinds(self : Tactics) -> Array[@sim.UnitKind] {
  let market = self.world.stage.market
  if market.length() == 0 {
    [Infantry]
  } else {
    market
  }
}

///|
/// The unit stands where it would act: forecast first, then the orders.
fn Tactics::draw_orders(
  self : Tactics,
  canvas : @kit.Canvas,
  unit : @sim.Troop,
  cell : Int32,
  target : @sim.Troop?,
) -> Unit {
  let world = self.world
  let x = panel_x + 12.0
  let can_capture = world.can_capture(unit, cell)
  match target {
    Some(target) => {
      let forecast = world.forecast(unit, cell, target)
      canvas.text(x, 20.0, "攻撃の結果", color=@kit.dim)
      self.draw_change(canvas, target, 42.0, forecast.dealt)
      self.draw_change(canvas, unit, 86.0, forecast.taken)
      let (guard_, own) = (world.cover(target.cell), world.cover(cell))
      canvas.text(
        x,
        132.0,
        if guard_ > 0 {
          "相手は\{terrain_name(world.terrain[target.cell])}で -\{guard_}"
        } else {
          "相手に地形の守りなし"
        },
        color=@kit.dim,
      )
      canvas.text(
        x,
        150.0,
        if forecast.kills {
          "倒すので反撃なし"
        } else if unit.kind == Cannon || target.kind == Cannon {
          "反撃なし"
        } else if own > 0 {
          "自分は\{terrain_name(world.terrain[cell])}で -\{own}"
        } else {
          "自分に地形の守りなし"
        },
        color=@kit.dim,
      )
    }
    None => {
      draw_symbol(canvas, unit.kind, x, 20.0, 2.0, team_color(Blue))
      canvas.text(x + 42.0, 20.0, unit_name(unit.kind), color=team_color(Blue))
      canvas.text(x + 42.0, 38.0, "耐久 \{unit.hp}/\{@sim.full_hp}")
      canvas.text(
        x,
        72.0,
        if can_capture {
          let left = self.claim_left(unit, cell)
          "占領の残り \{left} → \{(left - unit.hp).max(0)}"
        } else {
          "届く敵はいません"
        },
        color=if can_capture { @kit.gold } else { @kit.dim },
      )
    }
  }
  canvas.button(
    "attack",
    panel_x + 8.0,
    178.0,
    panel_w - 16.0,
    40.0,
    "攻撃  [A]",
    enabled=target is Some(_),
    hotkey=Char('A'),
    color=0x9c3b34,
  )
  |> ignore
  canvas.button(
    "capture",
    panel_x + 8.0,
    224.0,
    panel_w - 16.0,
    34.0,
    "占領  [C]",
    enabled=can_capture,
    hotkey=Char('C'),
    color=0x7a6426,
  )
  |> ignore
  canvas.button(
    "wait",
    panel_x + 8.0,
    264.0,
    panel_w - 16.0,
    34.0,
    "待機  [W]",
    hotkey=Char('W'),
  )
  |> ignore
  canvas.button(
    "cancel",
    panel_x + 8.0,
    304.0,
    panel_w - 16.0,
    34.0,
    "取り消す  [Esc]",
  )
  |> ignore
}

///|
/// Strength before and after, as numbers and as a bar with the loss marked.
fn Tactics::draw_change(
  _self : Tactics,
  canvas : @kit.Canvas,
  unit : @sim.Troop,
  y : Double,
  loss : Int32,
) -> Unit {
  let x = panel_x + 12.0
  let full = @sim.full_hp.to_double()
  draw_symbol(canvas, unit.kind, x, y, 2.0, team_color(unit.side))
  canvas.text(x + 42.0, y, "\{unit.hp} → \{unit.hp - loss}")
  canvas.text(
    x + 192.0,
    y,
    if loss == 0 {
      "無傷"
    } else if loss == unit.hp {
      "倒れる"
    } else {
      "-\{loss}"
    },
    align=Right,
    color=if unit.side == Red { @kit.gold } else { @kit.bad },
  )
  canvas.bar(
    x + 42.0,
    y + 20.0,
    150.0,
    10.0,
    unit.hp.to_double() / full,
    @kit.bad,
  )
  canvas.rect(
    x + 42.0,
    y + 20.0,
    150.0 * (unit.hp - loss).to_double() / full,
    10.0,
    @kit.good,
  )
}

///|
fn Tactics::draw_shop(
  self : Tactics,
  canvas : @kit.Canvas,
  cell : Int32,
) -> Unit {
  let world = self.world
  let x = panel_x + 12.0
  canvas.text(x, 18.0, "部隊を作る", color=team_color(Blue))
  canvas.text(
    panel_x + panel_w - 12.0,
    18.0,
    "資金 \{world.gold(Blue)}",
    align=Right,
    color=@kit.gold,
  )
  for i, kind in world.stage.market {
    let y = 42.0 + i.to_double() * 64.0
    let fine = world.build_problem(kind, cell) == ""
    // Left enabled so that pressing it says why it cannot be built.
    canvas.button(
      build_id(kind),
      panel_x + 8.0,
      y,
      panel_w - 16.0,
      56.0,
      "",
      color=if fine { @kit.button_fill } else { @kit.disabled_fill },
      hotkey=Char("1234"[i].unsafe_to_char()),
    )
    |> ignore
    draw_symbol(
      canvas,
      kind,
      panel_x + 16.0,
      y + 11.0,
      2.0,
      if fine {
        @kit.lighten(team_color(Blue), 0.4)
      } else {
        @kit.dim
      },
    )
    canvas.text(panel_x + 58.0, y + 9.0, unit_name(kind))
    canvas.text(
      panel_x + panel_w - 18.0,
      y + 9.0,
      kind.stats().cost.to_string(),
      align=Right,
      color=if world.gold(Blue) >= kind.stats().cost {
        @kit.gold
      } else {
        @kit.bad
      },
    )
    canvas.text(panel_x + 58.0, y + 30.0, unit_use(kind), color=0xc5d0ea)
  }
  canvas.button(
    "cancel",
    panel_x + 8.0,
    304.0,
    panel_w - 16.0,
    34.0,
    "もどる  [Esc]",
  )
  |> ignore
}

///|
/// The ground under the pointer, or the last one clicked.
fn Tactics::draw_terrain(self : Tactics, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let x = panel_x + 12.0
  canvas.rect(panel_x + 8.0, 350.0, panel_w - 16.0, 1.0, @kit.panel_border)
  let cell = if self.aim >= 0 {
    self.aim
  } else {
    match self.focus {
      Ground(cell) | Placed(_, _, cell, _) => cell
      Picked(unit, _) | Foe(unit) => unit.cell
      _ => -1
    }
  }
  if cell < 0 {
    canvas.text(
      x,
      362.0,
      "マスに合わせると、\n地形の説明が出ます。",
      color=@kit.dim,
    )
    return
  }
  let terrain = world.terrain[cell]
  let owner = if !terrain.building() {
    ""
  } else {
    match world.owners[cell] {
      Some(side) => owner_name(side)
      None => "持ち主のない"
    }
  }
  canvas.text(x, 360.0, owner + terrain_name(terrain), color=@kit.gold)
  canvas.text(x, 382.0, terrain_note(terrain), color=0xc5d0ea)
}
