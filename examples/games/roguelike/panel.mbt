///|
let side_x : Double = 718.0

///|
let side_w : Double = 236.0

///|
let small_map : @kit.Board = {
  x: side_x,
  y: 8.0,
  cell: 4.0,
  columns: @sim.grid.columns,
  rows: @sim.grid.rows,
}

///|
fn Rogue::draw_side(self : Rogue, canvas : @kit.Canvas) -> Unit {
  self.draw_map(canvas)
  self.draw_foes(canvas)
  self.draw_weapon(canvas)
  self.draw_pack(canvas)
  let busy = self.auto == Exploring
  let resting = self.auto == Resting
  let left = side_x
  let right = side_x + 120.0
  canvas.button(
    "explore",
    left,
    466.0,
    116.0,
    32.0,
    if busy {
      "止まる[Space]"
    } else {
      "探索 [Space]"
    },
    hotkey=Space,
    selected=busy,
    color=ui.go,
  )
  canvas.button(
    "rest",
    right,
    466.0,
    116.0,
    32.0,
    if resting {
      "起きる [R]"
    } else {
      "休む [R]"
    },
    hotkey=Char('R'),
    selected=resting,
  )
  canvas.button(
    "stairs",
    left,
    502.0,
    116.0,
    32.0,
    if self.world.depth == @sim.depth_count {
      "灯へ [V]"
    } else {
      "階段 [V]"
    },
    hotkey=Char('V'),
  )
  canvas.button(
    "wait",
    right,
    502.0,
    116.0,
    32.0,
    "待つ [F]",
    hotkey=Char('F'),
  )
}

///|
/// The whole floor in small, as far as it is known. A click walks there.
fn Rogue::draw_map(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let floor = world.floor()
  let (left, top) = (small_map.x, small_map.y)
  let hovered = small_map.area(canvas, "map")
  let back = if hovered { ui.button } else { ui.panel }
  canvas.rect(left, top, small_map.width(), small_map.height(), back)
  let dot = (at : Int32, color : Int32, size : Double) => {
    let (column, row) = @sim.grid.place(at)
    let (x, y) = small_map.center(column, row)
    canvas.rect(x - size / 2.0, y - size / 2.0, size, size, color)
  }
  for at in 0..<floor.cells.length() {
    if floor.known[at] && floor.walkable(at) {
      dot(at, @kit.mix(ui.page, ui.edge, 0.6), small_map.cell)
    }
  }
  for at, cell in floor.cells {
    if floor.known[at] {
      match cell {
        Down => dot(at, 0xf0e2b8, 6.0)
        VaultDoor | Light => dot(at, ui.gold, 5.0)
        _ => ()
      }
    }
  }
  for loot in floor.loot {
    if loot.marked {
      dot(loot.at, ui.violet, 4.0)
    }
  }
  for monster in world.visible() {
    dot(monster.at, ui.bad, 5.0)
  }
  if self.advice is (Vault(at) | Onward(at)) {
    let grow = wave(canvas.tick, 60) * 3.0
    dot(at, ui.gold, 7.0 + grow)
  }
  dot(world.at, 0xffffff, 6.0)
  canvas.text(left + 168.0, 10.0, floor_name(world.depth), color=ui.gold)
  canvas.text(left + 168.0, 32.0, "\{floor.explored()}%見た")
  canvas.button(
    "notes",
    left + 166.0,
    62.0,
    70.0,
    36.0,
    "手帳[K]",
    hotkey=Char('K'),
  )
}

///|
/// What it is doing, or how far away it is.
fn state_text(monster : @sim.Monster, far : Int32) -> (String, Int32) {
  match monster.mood {
    Asleep => ("寝ている", ui.sky)
    Afraid(_) => ("逃げ中", ui.good)
    _ =>
      if monster.ready {
        (
          if monster.kind == Archer {
            "ねらい"
          } else {
            "振り上げ"
          },
          ui.bad,
        )
      } else {
        (if far <= 1 { "となり" } else { "\{far}マス先" }, ui.dim)
      }
  }
}

///|
/// Everyone in view, nearest first, with how a fight would go.
fn Rogue::draw_foes(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let seen = world.visible()
  seen.sort_by((a, b) => @sim.gap(a.at, world.at) - @sim.gap(b.at, world.at))
  let top = 110.0
  canvas.panel(side_x, top, side_w, 200.0)
  if seen.length() == 0 {
    canvas.text(
      side_x + side_w / 2.0,
      top + 14.0,
      "敵は見えていません",
      color=ui.dim,
      align=Center,
    )
    canvas.paragraph(
      side_x + 14.0,
      top + 44.0,
      side_w - 28.0,
      "敵が見えると、倒すまでの回数と、倒されるまでの回数がここに出ます。",
      color=ui.dim,
    )
    |> ignore
    return
  }
  for i, monster in seen {
    if i < 4 {
      self.draw_foe(canvas, monster, top + 5.0 + i.to_double() * 42.0)
    }
  }
  if world.foes().length() > 0 {
    self.draw_prospect(canvas, top + 178.0)
  } else if seen.length() > 4 {
    canvas.text(
      side_x + 10.0,
      top + 178.0,
      "ほか\{seen.length() - 4}体",
      color=ui.dim,
    )
  }
}

///|
fn Rogue::draw_foe(
  self : Rogue,
  canvas : @kit.Canvas,
  monster : @sim.Monster,
  y : Double,
) -> Unit {
  let world = self.world
  let id = "foe\{monster.id}"
  let hovered = canvas.area(id, side_x + 3.0, y, side_w - 6.0, 41.0)
  if hovered || monster.id == self.watched {
    canvas.rect(side_x + 3.0, y, side_w - 6.0, 41.0, ui.button)
  }
  let color = monster_color(monster.kind)
  let icon = monster_icon(monster.kind)
  canvas.tile(icon, side_x + 6.0, y + 6.0, color, size=1.5)
  canvas.text(side_x + 34.0, y + 3.0, monster_name(monster.kind), color~)
  let health = monster.hp.to_double() / monster.kind.stats().hp.to_double()
  canvas.bar(side_x + 112.0, y + 8.0, 40.0, 6.0, health, ui.bad)
  let right = side_x + side_w - 8.0
  let (state, color) = state_text(monster, @sim.gap(monster.at, world.at))
  canvas.text(right, y + 3.0, state, color~, align=Right)
  let duel = world.duel(monster)
  let hits = range_text(duel.fewest, duel.most)
  canvas.text(side_x + 34.0, y + 22.0, "倒す \{hits}回")
  canvas.text(
    right,
    y + 22.0,
    if duel.blows < 10 {
      "倒される \{duel.blows}回"
    } else {
      "倒される\{duel.blows}回"
    },
    color=if duel.blows <= 2 { ui.bad } else { ui.ink },
    align=Right,
  )
}

///|
/// What fighting everyone in view would leave.
fn Rogue::draw_prospect(self : Rogue, canvas : @kit.Canvas, y : Double) -> Unit {
  let foes = self.world.foes()
  let left = self.world.outlook()
  let way = if foes.length() > 1 {
    "全部と戦うと"
  } else if foes[0].kind.is_brute() {
    "よけて戦うと"
  } else {
    "戦うと"
  }
  canvas.text(
    side_x + 10.0,
    y,
    if left > 0 {
      "\{way} HP \{self.world.hp}→約\{left}"
    } else {
      "\{way} 倒れる見込み"
    },
    color=if left > 0 { ui.gold } else { ui.bad },
  )
}

///|
/// The weapon in hand, or the choice between it and the one underfoot.
fn Rogue::draw_weapon(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  match world.weapon_here() {
    Some(weapon) =>
      canvas.button(
        "swap",
        side_x,
        314.0,
        side_w,
        24.0,
        "\{weapon_label(weapon)} に持ちかえる[T]",
        hotkey=Char('T'),
        color=ui.boost,
      )
    None => {
      canvas.tile(
        weapon_icon(world.weapon.kind),
        side_x + 6.0,
        318.0,
        ui.ink,
        size=1.0,
      )
      let reach = match world.weapon.kind {
        Axe => "となり全部"
        Spear => "2マス先まで"
        _ => "となり1体"
      }
      canvas.text(side_x + 28.0, 318.0, weapon_name(world.weapon))
      canvas.text(
        side_x + side_w - 8.0,
        318.0,
        reach,
        color=ui.dim,
        align=Right,
      )
    }
  }
}

///|
fn Rogue::draw_pack(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  for slot in 0..<10 {
    let x = side_x + (slot % 2).to_double() * 120.0
    let y = 342.0 + (slot / 2).to_double() * 24.0
    guard world.pack.get(slot) is Some(stack) else {
      canvas.frame(x, y, 116.0, 22.0, ui.off_edge)
      continue
    }
    let known = world.knows(stack.effect)
    let hovered = canvas.area("item\{slot}", x, y, 116.0, 22.0)
    let picked = self.picked == slot
    canvas.panel(
      x,
      y,
      116.0,
      22.0,
      fill=if hovered || picked {
        @kit.lighten(ui.button, 0.12)
      } else {
        ui.panel
      },
      border=if picked { ui.gold } else { ui.edge },
    )
    canvas.text(x + 4.0, y + 3.0, "\{slot_key(slot)}", color=ui.dim)
    canvas.tile(
      item_icon(stack.effect),
      x + 14.0,
      y + 3.0,
      item_color(world, stack.effect),
      size=1.0,
    )
    canvas.text(
      x + 33.0,
      y + 3.0,
      if known {
        effect_name(stack.effect)
      } else {
        look_name(world, stack.effect)
      },
      color=if known { ui.ink } else { ui.violet },
    )
    if stack.count > 1 {
      canvas.text(
        x + 112.0,
        y + 3.0,
        "\{stack.count}",
        color=ui.gold,
        align=Right,
      )
    }
  }
}
