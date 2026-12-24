///|
/// The player's part of a step, or one beat of something automatic.
fn Rogue::act(self : Rogue, frame : @kit.Frame) -> Unit {
  if self.world.perks > 0 {
    self.act_level(frame)
    return
  }
  if frame.held.length() == 0 {
    self.startled = false
  }
  if self.auto != Still {
    if !self.interrupt(frame) {
      return
    }
  } else if frame.cancel {
    self.picked = -1
    self.watched = -1
  }
  for slot in 0..<10 {
    if frame.key(Char("1234567890"[slot].unsafe_to_char())) {
      self.pick(slot)
      return
    }
  }
  match frame.click {
    "" => self.steer(frame)
    "board" => self.click_board(frame.x, frame.y)
    "map" => self.click_map(frame.x, frame.y)
    "explore" => self.start(Exploring)
    "rest" => self.start(Resting)
    "wait" => self.turn(() => self.world.wait())
    "stairs" => self.press_stairs()
    "swap" => self.turn(() => self.world.swap_weapon())
    "use" => self.use_picked()
    "close" => self.picked = -1
    id =>
      if @kit.spot_numbers(id, "item") is [slot] {
        self.pick(slot)
      } else if @kit.spot_numbers(id, "foe") is [monster] {
        self.watched = if self.watched == monster { -1 } else { monster }
      }
  }
}

///|
/// Go on with what is automatic, or let any input take over. Returns whether
/// that input is still to be obeyed.
fn Rogue::interrupt(self : Rogue, frame : @kit.Frame) -> Bool {
  if frame.click == "" &&
    !frame.cancel &&
    frame.step_direction() is None &&
    frame.keys.length() == 0 {
    self.beat -= 1
    if self.beat <= 0 {
      self.carry_on()
    }
    return false
  }
  // Asking for the same thing again only stops it.
  let same = (frame.click == "explore" && self.auto == Exploring) ||
    (frame.click == "rest" && self.auto == Resting)
  self.auto = Still
  !same
}

///|
let perks : Array[@sim.Perk] = [Vigor, Strength, Breath]

///|
fn Rogue::act_level(self : Rogue, frame : @kit.Frame) -> Unit {
  guard @kit.spot_numbers(frame.click, "perk") is [i] else { return }
  if self.world.choose(perks[i]) {
    self.note("\{perk_name(perks[i])}を伸ばしました。", @kit.gold)
    @kit.play(LevelUp)
    self.advice = self.world.advice()
  } else {
    self.notice.refuse("回復はこれ以上伸びません。")
  }
}

///|
/// Diagonal keys around S, for those who do not use the mouse.
let diagonals : Array[(@kit.Key, Int32, Int32)] = [
  (Char('Q'), -1, -1),
  (Char('E'), 1, -1),
  (Char('Z'), -1, 1),
  (Char('C'), 1, 1),
]

///|
fn Rogue::steer(self : Rogue, frame : @kit.Frame) -> Unit {
  let mut way = frame.step_direction()
  let mut fresh = frame.keys
    .iter()
    .any(key => key is (Up | Down | Left | Right | Char('W' | 'A' | 'S' | 'D')))
  if way is Some(_) && !fresh {
    // Two directions held together become a diagonal.
    let held = (arrow : @kit.Key, letter : Char) => {
      if frame.is_held(arrow) || frame.is_held(Char(letter)) {
        1
      } else {
        0
      }
    }
    let side = held(Right, 'D') - held(Left, 'A')
    let rise = held(Down, 'S') - held(Up, 'W')
    if side != 0 && rise != 0 {
      way = Some((side, rise))
    }
  }
  for diagonal in diagonals {
    if frame.repeat(diagonal.0) {
      way = Some((diagonal.1, diagonal.2))
      fresh = fresh || frame.key(diagonal.0)
    }
  }
  guard way is Some((dx, dy)) else { return }
  if self.startled && !fresh {
    return
  }
  self.startled = false
  self.step_to(self.world.at + @sim.grid.cell(dx, dy))
}

///|
/// Step onto a neighbouring cell, or hit whoever stands there. A spear hits
/// before the last step, because walking into reach gives the first blow away.
fn Rogue::step_to(self : Rogue, to : Int32) -> Unit {
  let world = self.world
  let floor = world.floor()
  let beyond = to + (to - world.at)
  let target = match floor.monster_at(to) {
    None =>
      world
      .visible()
      .iter()
      .find_first(monster => monster.at == beyond && world.reaches(monster))
    found => found
  }
  if target is Some(monster) {
    self.turn(() => world.attack(monster))
  } else if floor.walkable(to) {
    let before = world.visible().map(monster => monster.id)
    self.turn(() => world.walk(to))
    if world.visible().iter().any(monster => !before.contains(monster.id)) {
      self.startled = true
    }
  } else {
    self.notice.refuse("壁があって進めません。")
  }
}

///|
fn Rogue::click_board(self : Rogue, x : Double, y : Double) -> Unit {
  let world = self.world
  let floor = world.floor()
  let at = self.cell_under(x, y)
  self.picked = -1
  if world.visible_at(at) is Some(monster) {
    self.watched = monster.id
    if world.reaches(monster) {
      self.turn(() => world.attack(monster))
    } else {
      self.start(Walking(at))
    }
  } else if at == world.at {
    if floor.cells[at] is (Up | Down) {
      self.press_stairs()
    } else {
      self.turn(() => world.wait())
    }
  } else if !floor.known[at] {
    self.notice.refuse(
      "まだ見ていない場所です。「探索」で調べられます。",
    )
  } else if !floor.walkable(at) {
    self.notice.refuse("壁があって進めません。")
  } else {
    self.start(Walking(at))
  }
}

///|
/// Walk to the known cell nearest to a point of the small map, whose cells are
/// too small to hit exactly.
fn Rogue::click_map(self : Rogue, x : Double, y : Double) -> Unit {
  let floor = self.world.floor()
  let (column, row) = small_map.place(x, y)
  let to = closest_cell(column, row)
  let mut best : Int32? = None
  let mut nearest = 3
  for at, known in floor.known {
    let special = floor.cells[at] is (Down | Up | VaultDoor | Light)
    // The marks are drawn larger than a cell, so they win over the floor.
    let far = @sim.gap(at, to) * 2 - (if special { 1 } else { 0 })
    if known && floor.walkable(at) && far < nearest {
      best = Some(at)
      nearest = far
    }
  }
  match best {
    Some(at) => self.start(Walking(at))
    None =>
      self.notice.refuse(
        "まだ見ていない場所です。「探索」で調べられます。",
      )
  }
}

///|
/// Take the stairs, or walk to whatever ends this floor.
fn Rogue::press_stairs(self : Rogue) -> Unit {
  let world = self.world
  let floor = world.floor()
  if self.advice is Flee(at, _) {
    self.start(Walking(at))
    return
  }
  // In danger the way back up is as good as the way down.
  if floor.cells[world.at] is Down ||
    (floor.cells[world.at] is Up && world.hunted()) {
    self.turn(() => world.take_stairs())
    return
  }
  if world.depth < @sim.depth_count {
    if floor.known[floor.down] {
      self.start(Walking(floor.down))
    } else {
      self.notice.refuse(
        "下り階段はまだ見つかっていません。「探索」で探せます。",
      )
    }
  } else if floor.cells.search(Light) is Some(at) &&
    world.steps_to(at) is Some(_) {
    self.start(Walking(at))
  } else if world.vault_door() is Some(at) {
    self.start(Walking(at))
  } else {
    self.notice.refuse(
      "灯はまだ見つかっていません。「探索」で探せます。",
    )
  }
}

///|
fn Rogue::pick(self : Rogue, slot : Int32) -> Unit {
  if slot >= self.world.pack.length() {
    self.notice.refuse(
      "\{slot_key(slot)}番には何も入っていません。",
    )
  } else if self.picked == slot {
    self.use_picked()
  } else {
    self.picked = slot
    @kit.play(Tick)
  }
}

///|
fn Rogue::use_picked(self : Rogue) -> Unit {
  let slot = self.picked
  self.picked = -1
  self.turn(() => self.world.use_item(slot))
}
