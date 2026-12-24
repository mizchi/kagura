///|
let side_x : Double = 718.0

///|
let side_w : Double = 236.0

///|
/// Corner of the small map, and the size of a cell in it.
let map_x : Double = side_x

///|
let map_y : Double = 8.0

///|
let map_cell : Double = 4.0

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
    color=0x3c7a4e,
  )
  |> ignore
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
  |> ignore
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
  |> ignore
  canvas.button(
    "wait",
    right,
    502.0,
    116.0,
    32.0,
    "待つ [F]",
    hotkey=Char('F'),
  )
  |> ignore
}

///|
/// The whole floor in small, as far as it is known. A click walks there.
fn Rogue::draw_map(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let floor = world.floor()
  let (x0, y0) = (map_x, map_y)
  let (w, h) = (
    @sim.columns.to_double() * map_cell,
    @sim.rows.to_double() * map_cell,
  )
  let hovered = canvas.area("map", x0, y0, w, h)
  canvas.rect(x0, y0, w, h, if hovered { 0x162033 } else { 0x0c111b })
  let dot = (at : Int32, color : Int32, size : Double) => {
    let (x, y) = cell_place(at)
    canvas.rect(
      x0 + (x + 0.5) * map_cell - size / 2.0,
      y0 + (y + 0.5) * map_cell - size / 2.0,
      size,
      size,
      color,
    )
  }
  for at in 0..<floor.cells.length() {
    if floor.known[at] && floor.walkable(at) {
      dot(at, 0x4c586e, map_cell)
    }
  }
  for at, cell in floor.cells {
    if floor.known[at] {
      match cell {
        Down => dot(at, 0xf0e2b8, 6.0)
        VaultDoor | Light => dot(at, @kit.gold, 5.0)
        _ => ()
      }
    }
  }
  for loot in floor.loot {
    if loot.marked {
      dot(loot.at, @kit.violet, 4.0)
    }
  }
  for monster in world.visible() {
    dot(monster.at, @kit.bad, 5.0)
  }
  if self.advice is (Vault(at) | Onward(at)) {
    let grow = wave(canvas.tick, 60) * 3.0
    dot(at, @kit.gold, 7.0 + grow)
  }
  dot(world.at, 0xffffff, 6.0)
  canvas.text(x0 + 168.0, 10.0, floor_name(world.depth), color=@kit.gold)
  canvas.text(x0 + 168.0, 32.0, "\{floor.explored()}%見た")
  canvas.button(
    "notes",
    x0 + 166.0,
    62.0,
    70.0,
    36.0,
    "手帳[K]",
    hotkey=Char('K'),
  )
  |> ignore
}

///|
/// What it is doing, or how far away it is.
fn state_text(monster : @sim.Monster, far : Int32) -> (String, Int32) {
  match monster.mood {
    Asleep => ("寝ている", @kit.sky)
    Afraid(_) => ("逃げ中", @kit.good)
    _ =>
      if monster.ready {
        (
          if monster.kind == Archer {
            "ねらい"
          } else {
            "振り上げ"
          },
          @kit.bad,
        )
      } else {
        (if far <= 1 { "となり" } else { "\{far}マス先" }, @kit.dim)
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
      color=@kit.dim,
      align=Center,
    )
    canvas.paragraph(
      side_x + 14.0,
      top + 44.0,
      side_w - 28.0,
      "敵が見えると、倒すまでの回数と、倒されるまでの回数がここに出ます。",
      color=@kit.dim,
    )
    |> ignore
    return
  }
  for i, monster in seen {
    if i == 4 {
      break
    }
    let y = top + 5.0 + i.to_double() * 42.0
    let hovered = canvas.area(
      "foe\{monster.id}",
      side_x + 3.0,
      y,
      side_w - 6.0,
      41.0,
    )
    if hovered || monster.id == self.watched {
      canvas.rect(side_x + 3.0, y, side_w - 6.0, 41.0, 0x2c3850)
    }
    canvas.tile(
      monster_icon(monster.kind),
      side_x + 6.0,
      y + 6.0,
      monster_color(monster.kind),
      size=1.5,
    )
    canvas.text(
      side_x + 34.0,
      y + 3.0,
      monster_name(monster.kind),
      color=monster_color(monster.kind),
    )
    canvas.bar(
      side_x + 112.0,
      y + 8.0,
      40.0,
      6.0,
      monster.hp.to_double() / monster.kind.stats().hp.to_double(),
      @kit.bad,
    )
    let (state, color) = state_text(monster, @sim.gap(monster.at, world.at))
    canvas.text(side_x + side_w - 8.0, y + 3.0, state, color~, align=Right)
    let duel = world.duel(monster)
    canvas.text(
      side_x + 34.0,
      y + 22.0,
      "倒す \{range_text(duel.fewest, duel.most)}回",
    )
    canvas.text(
      side_x + side_w - 8.0,
      y + 22.0,
      if duel.blows < 10 {
        "倒される \{duel.blows}回"
      } else {
        "倒される\{duel.blows}回"
      },
      color=if duel.blows <= 2 { @kit.bad } else { @kit.ink },
      align=Right,
    )
  }
  let y = top + 178.0
  if world.foes().length() > 0 {
    let left = world.outlook()
    let foes = world.foes()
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
        "\{way} HP \{world.hp}→約\{left}"
      } else {
        "\{way} 倒れる見込み"
      },
      color=if left > 0 { @kit.gold } else { @kit.bad },
    )
  } else if seen.length() > 4 {
    canvas.text(
      side_x + 10.0,
      y,
      "ほか\{seen.length() - 4}体",
      color=@kit.dim,
    )
  }
}

///|
/// The weapon in hand, or the choice between it and the one underfoot.
fn Rogue::draw_weapon(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  match world.weapon_here() {
    Some(weapon) => {
      let (low, high) = weapon.damage()
      canvas.button(
        "swap",
        side_x,
        314.0,
        side_w,
        24.0,
        "\{weapon_name(weapon)} \{low}〜\{high} に持ちかえる[T]",
        hotkey=Char('T'),
        color=0x6a5426,
      )
      |> ignore
    }
    None => {
      canvas.tile(
        weapon_icon(world.weapon.kind),
        side_x + 6.0,
        318.0,
        @kit.ink,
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
        color=@kit.dim,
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
      canvas.frame(x, y, 116.0, 22.0, 0x2a3346)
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
      fill=if hovered || picked { 0x35425c } else { @kit.panel_fill },
      border=if picked { @kit.gold } else { @kit.panel_border },
    )
    canvas.text(x + 4.0, y + 3.0, "\{slot_key(slot)}", color=@kit.dim)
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
      color=if known { @kit.ink } else { @kit.violet },
    )
    if stack.count > 1 {
      canvas.text(
        x + 112.0,
        y + 3.0,
        "\{stack.count}",
        color=@kit.gold,
        align=Right,
      )
    }
  }
}
