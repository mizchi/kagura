///|
let tile : Double = 32.0

///|
let board_x : Double = 8.0

///|
let board_y : Double = 40.0

///|
let view_columns : Int32 = 22

///|
let view_rows : Int32 = 13

///|
fn cell_place(at : Int32) -> (Double, Double) {
  ((at % @sim.columns).to_double(), (at / @sim.columns).to_double())
}

///|
/// Top left of the view, in cells: the player in the middle, except at the
/// edges of the map.
fn Rogue::camera_target(self : Rogue) -> (Double, Double) {
  let (x, y) = cell_place(self.world.at)
  (
    (x - (view_columns / 2).to_double())
    .max(0.0)
    .min((@sim.columns - view_columns).to_double()),
    (y - (view_rows / 2).to_double())
    .max(0.0)
    .min((@sim.rows - view_rows).to_double()),
  )
}

///|
/// Where a place on the map is drawn now. Whole pixels, so cells leave no gaps.
fn Rogue::to_screen(self : Rogue, place : (Double, Double)) -> (Double, Double) {
  (
    board_x + ((place.0 - self.camera.0) * tile).round(),
    board_y + ((place.1 - self.camera.1) * tile).round(),
  )
}

///|
fn Rogue::center_of(self : Rogue, at : Int32) -> (Double, Double) {
  let (x, y) = self.to_screen(cell_place(at))
  (x + tile / 2.0, y + tile / 2.0)
}

///|
fn Rogue::cell_under(self : Rogue, x : Double, y : Double) -> Int32 {
  @sim.cell_at(
    ((x - board_x) / tile + self.camera.0)
    .floor()
    .to_int()
    .max(0)
    .min(@sim.columns - 1),
    ((y - board_y) / tile + self.camera.1)
    .floor()
    .to_int()
    .max(0)
    .min(@sim.rows - 1),
  )
}

///|
/// Let everything drawn catch up with where it is.
fn Rogue::glide(self : Rogue) -> Unit {
  let (x, y) = cell_place(self.world.at)
  self.place = (
    @kit.approach(self.place.0, x, 0.3),
    @kit.approach(self.place.1, y, 0.3),
  )
  let (cx, cy) = self.camera_target()
  self.camera = (
    self.camera.0 + (cx - self.camera.0) * 0.16,
    self.camera.1 + (cy - self.camera.1) * 0.16,
  )
  self.lunge = (self.lunge.0 * 0.7, self.lunge.1 * 0.7)
  if self.hurt_ticks > 0 {
    self.hurt_ticks -= 1
  }
  for mark in self.marks {
    mark.age += 1
  }
  self.marks.retain(mark => mark.age < 16)
  for monster in self.world.floor().monsters {
    let to = cell_place(monster.at)
    let from = self.places.get(monster.id).unwrap_or(to)
    self.places[monster.id] = if (from.0 - to.0).abs() + (from.1 - to.1).abs() >
      6.0 {
      to
    } else {
      (@kit.approach(from.0, to.0, 0.3), @kit.approach(from.1, to.1, 0.3))
    }
  }
}

///|
/// From 0 to 1 and back, for things that pulse.
fn wave(tick : Int32, period : Int32) -> Double {
  let part = (tick % period).to_double() / period.to_double()
  1.0 - (part * 2.0 - 1.0).abs()
}

///|
/// Ground, wall face and wall top of each floor.
let themes : Array[(Int32, Int32, Int32)] = [
  (0x5a4634, 0x9a7550, 0x33271d),
  (0x3f5038, 0x7c9160, 0x222e20),
  (0x384a5e, 0x6c8bab, 0x1e2a38),
  (0x4c3b5e, 0x9474ae, 0x2b2037),
  (0x5e3833, 0xb36a58, 0x351e1b),
]

///|
/// How bright each ring of the torch light is; the last one is memory only.
let shades : Array[Double] = [1.0, 0.88, 0.76, 0.64, 0.42]

///|
let memory : Int32 = 4

///|
fn Rogue::shade_of(self : Rogue, at : Int32) -> Int32 {
  let world = self.world
  if !world.lit[at] {
    return memory
  }
  let columns = @sim.columns
  let (dx, dy) = (
    at % columns - world.at % columns,
    at / columns - world.at / columns,
  )
  let far = dx * dx + dy * dy
  if world.torch == 0 {
    3
  } else if far <= 5 {
    0
  } else if far <= 14 {
    1
  } else if far <= 28 {
    2
  } else {
    3
  }
}

///|
fn Rogue::draw_board(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let floor = self.world.floor()
  let (ground, face, top) = themes[floor.depth - 1]
  let rings : Array[Array[Int32]] = Array::makei(shades.length(), _ => [])
  let unseen : Array[Int32] = []
  let (left, up) = (
    self.camera.0.floor().to_int(),
    self.camera.1.floor().to_int(),
  )
  for y in up..<(up + view_rows + 1).min(@sim.rows) {
    for x in left..<(left + view_columns + 1).min(@sim.columns) {
      let at = @sim.cell_at(x, y)
      if floor.known[at] {
        rings[self.shade_of(at)].push(at)
      } else {
        unseen.push(at)
      }
    }
  }
  // Solid ground nobody has looked into yet.
  let earth = @kit.mix(@kit.night, top, 0.42)
  canvas.rect(
    board_x,
    board_y,
    view_columns.to_double() * tile,
    view_rows.to_double() * tile,
    earth,
  )
  for at in unseen {
    if at * 13 % 7 < 2 {
      let (x, y) = self.to_screen(cell_place(at))
      canvas.tile(
        (if at % 3 == 0 { 2 } else { 1 }, 0),
        x,
        y,
        @kit.lighten(earth, 0.05),
      )
    }
  }
  // One color at a time: every change of color starts a new draw command.
  for shade, cells in rings {
    let tone = (color : Int32) => @kit.mix(@kit.night, color, shades[shade])
    let open = cells.filter(at => floor.cells[at] != Rock)
    let rock = cells.filter(at => floor.cells[at] == Rock)
    let walls = rock.filter(at => {
      // A wall seen from below shows its bricks, others only their top.
      at + @sim.columns < floor.cells.length() &&
      floor.cells[at + @sim.columns] != Rock
    })
    for at in open {
      let (x, y) = self.to_screen(cell_place(at))
      canvas.rect(x, y, tile, tile, tone(ground))
    }
    for at in open {
      if at * 7 % 11 < 3 {
        let (x, y) = self.to_screen(cell_place(at))
        canvas.tile(
          (if at % 2 == 0 { 1 } else { 5 }, 0),
          x,
          y,
          tone(@kit.lighten(ground, 0.14)),
        )
      }
    }
    for at in rock {
      let (x, y) = self.to_screen(cell_place(at))
      canvas.rect(x, y, tile, tile, tone(top))
    }
    for at in walls {
      let (x, y) = self.to_screen(cell_place(at))
      canvas.rect(x, y, tile, tile, tone(@kit.darken(face, 0.45)))
    }
    for at in walls {
      let (x, y) = self.to_screen(cell_place(at))
      canvas.tile((6, 13), x, y, tone(face))
    }
    for at in open {
      self.draw_fixture(canvas, at, tone, face)
    }
  }
  self.draw_loot(canvas)
}

///|
/// Doors, stairs, pillars and the light.
fn Rogue::draw_fixture(
  self : Rogue,
  canvas : @kit.Canvas,
  at : Int32,
  tone : (Int32) -> Int32,
  face : Int32,
) -> Unit {
  let floor = self.world.floor()
  let (x, y) = self.to_screen(cell_place(at))
  match floor.cells[at] {
    Pillar => canvas.tile((12, 1), x, y, tone(face))
    Door => {
      let open = floor.monster_at(at) is Some(_) || at == self.world.at
      canvas.tile(if open { (4, 3) } else { (3, 3) }, x, y, tone(0xc98d4e))
    }
    VaultDoor => canvas.tile((0, 11), x, y, tone(@kit.gold))
    Down => {
      canvas.rect(x + 1.0, y + 1.0, 30.0, 30.0, tone(0x18202c))
      canvas.tile((3, 6), x, y, tone(0xf0e2b8))
    }
    Up => canvas.tile((2, 6), x, y, tone(0xb8c4d8))
    Light => {
      let glow = wave(canvas.tick, 60)
      canvas.circle(
        x + 16.0,
        y + 16.0,
        23.0 + glow * 6.0,
        @kit.gold,
        alpha=0.22,
      )
      canvas.tile((14, 10), x, y, tone(0xffd060))
    }
    Ground | Rock => ()
  }
}

///|
fn Rogue::draw_loot(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  for loot in world.floor().loot {
    if !loot.marked || !self.in_view(loot.at) {
      continue
    }
    let (x, y) = self.to_screen(cell_place(loot.at))
    let alpha = if world.lit[loot.at] { 1.0 } else { 0.45 }
    let (icon, color) = match loot.item {
      Dose(effect) => (item_icon(effect), item_color(world, effect))
      Arm(weapon) => (weapon_icon(weapon.kind), 0xdfe6f0)
      Plate => ((37, 3), 0x9cc4e8)
    }
    canvas.tile(icon, x, y + 1.0, @kit.night, alpha=alpha * 0.6)
    canvas.tile(icon, x, y - 1.0, color, alpha~)
  }
}

///|
fn Rogue::in_view(self : Rogue, at : Int32) -> Bool {
  let (x, y) = cell_place(at)
  x > self.camera.0 - 1.0 &&
  x < self.camera.0 + view_columns.to_double() &&
  y > self.camera.1 - 1.0 &&
  y < self.camera.1 + view_rows.to_double()
}

///|
/// Cells about to be struck, and the cell the advice points at.
fn Rogue::draw_marks(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let floor = world.floor()
  let pulse = 0.25 + wave(canvas.tick, 40) * 0.5
  for monster in world.visible() {
    if monster.ready && monster.kind.is_brute() {
      for step in @sim.steps {
        let at = monster.at + step
        if floor.walkable(at) && self.in_view(at) {
          let (x, y) = self.to_screen(cell_place(at))
          canvas.rect(x + 1.0, y + 1.0, 30.0, 30.0, @kit.bad, alpha=pulse * 0.5)
        }
      }
    }
    if monster.ready && monster.kind == Archer {
      let (x, y) = self.center_of(monster.at)
      let (px, py) = self.center_of(world.at)
      canvas.line(x, y, px, py, @kit.bad, width=2.0, alpha=pulse)
    }
  }
  if self.picked >= 0 &&
    world.pack[self.picked].effect == Fire &&
    world.knows(Fire) {
    for at in 0..<floor.cells.length() {
      if self.burns(at) && floor.walkable(at) && self.in_view(at) {
        let (x, y) = self.to_screen(cell_place(at))
        canvas.rect(x + 1.0, y + 1.0, 30.0, 30.0, @kit.orange, alpha=0.28)
      }
    }
  }
  let goal = match self.advice {
    Dodge(at) | Lane(at, _) | Flee(at, _) | Outwalk(at) => at
    _ => return
  }
  if self.in_view(goal) {
    let (x, y) = self.to_screen(cell_place(goal))
    canvas.rect(x, y, tile, tile, @kit.good, alpha=pulse * 0.6)
    canvas.frame(x + 1.0, y + 1.0, 30.0, 30.0, @kit.good, line=2.0)
  }
}

///|
fn Rogue::draw_people(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  for monster in world.floor().monsters {
    let lit = world.lit[monster.at]
    // Sleepers stay where they were seen; anyone awake may have moved.
    if !self.in_view(monster.at) ||
      !(lit || (monster.marked && monster.mood is Asleep)) {
      continue
    }
    let place = self.places.get(monster.id).unwrap_or(cell_place(monster.at))
    let (x, y) = self.to_screen(place)
    let color = monster_color(monster.kind)
    let asleep = monster.mood is Asleep
    let alpha = if !lit { 0.35 } else if asleep { 0.7 } else { 1.0 }
    canvas.circle(x + 16.0, y + 28.0, 11.0, @kit.night, alpha=0.35)
    canvas.tile(monster_icon(monster.kind), x, y - 2.0, color, alpha~)
    if !lit {
      continue
    }
    let full = monster.kind.stats().hp
    if monster.hp < full {
      canvas.bar(
        x + 3.0,
        y + 29.0,
        26.0,
        4.0,
        monster.hp.to_double() / full.to_double(),
        @kit.bad,
      )
    }
    if asleep {
      canvas.text(x + 22.0, y - 6.0, "z", color=@kit.sky)
    } else if monster.mood is Afraid(_) {
      canvas.text(x + 24.0, y - 6.0, "逃", color=@kit.good)
    } else if monster.ready {
      canvas.tile((35, 13), x + 20.0, y - 12.0, @kit.bad, size=1.0)
    }
    if monster.id == self.watched {
      canvas.frame(x, y - 1.0, tile, tile, @kit.gold, line=2.0)
    }
  }
  for mark in self.marks {
    let (x, y) = self.to_screen(cell_place(mark.at))
    let fade = 1.0 - mark.age.to_double() / 16.0
    if mark.fell || mark.age < 8 {
      canvas.tile(
        monster_icon(mark.kind),
        x,
        y - 2.0,
        if mark.fell {
          @kit.bad
        } else {
          0xffffff
        },
        alpha=fade,
      )
    }
  }
  self.draw_player(canvas)
}

///|
fn Rogue::draw_player(self : Rogue, canvas : @kit.Canvas) -> Unit {
  let world = self.world
  let (x, y) = self.to_screen(self.place)
  let (x, y) = (x + self.lunge.0, y + self.lunge.1)
  canvas.circle(x + 16.0, y + 28.0, 11.0, @kit.night, alpha=0.4)
  if world.torch > 0 {
    canvas.circle(x + 16.0, y + 14.0, 20.0, 0xffc060, alpha=0.13)
  }
  let color = if world.status == Lost {
    0x7a7f8c
  } else if self.hurt_ticks > 8 {
    @kit.bad
  } else {
    0xffe9b0
  }
  canvas.tile((27, 0), x, y - 2.0, color)
}
