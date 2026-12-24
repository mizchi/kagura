///|
let sectors_x : Int32 = 4

///|
let sectors_y : Int32 = 3

///|
let sector_w : Int32 = 10

///|
let sector_h : Int32 = 8

///|
/// One room per sector, kept two cells off the far edges so that a bend always
/// fits between neighbours.
fn sector_room(rng : @random.Rng, sector : Int32, tight : Bool) -> Room {
  let (left, top) = (
    sector % sectors_x * sector_w,
    sector / sectors_x * sector_h,
  )
  let w = if tight { 1 } else { rng.range(4, 7) }
  let h = if tight { 1 } else { rng.range(3, 5) }
  { x: left + 1 + rng.below(8 - w), y: top + 1 + rng.below(6 - h), w, h, }
}

///|
/// Neighbouring sectors, as (left, right) or (upper, lower).
fn sector_links() -> Array[(Int32, Int32)] {
  let links : Array[(Int32, Int32)] = []
  for y in 0..<sectors_y {
    for x in 0..<sectors_x {
      let at = y * sectors_x + x
      if x + 1 < sectors_x {
        links.push((at, at + 1))
      }
      if y + 1 < sectors_y {
        links.push((at, at + sectors_x))
      }
    }
  }
  links
}

///|
/// Cut a one-cell corridor between two rooms and return its mouths.
fn dig(
  rng : @random.Rng,
  cells : Array[Cell],
  a : Room,
  b : Room,
  across : Bool,
) -> (Int32, Int32) {
  fn cut(x : Int32, y : Int32) {
    if cells[cell_at(x, y)] == Rock {
      cells[cell_at(x, y)] = Ground
    }
  }

  if across {
    let (from, to) = (a.x + a.w, b.x - 1)
    let (ya, yb) = (a.y + rng.below(a.h), b.y + rng.below(b.h))
    let bend = rng.range(from + 1, to - 1)
    for x in from..<=to {
      cut(x, if x < bend { ya } else { yb })
    }
    for y in ya.min(yb)..<=ya.max(yb) {
      cut(bend, y)
    }
    (cell_at(from, ya), cell_at(to, yb))
  } else {
    let (from, to) = (a.y + a.h, b.y - 1)
    let (xa, xb) = (a.x + rng.below(a.w), b.x + rng.below(b.w))
    let bend = rng.range(from + 1, to - 1)
    for y in from..<=to {
      cut(if y < bend { xa } else { xb }, y)
    }
    for x in xa.min(xb)..<=xa.max(xb) {
      cut(x, bend)
    }
    (cell_at(xa, from), cell_at(xb, to))
  }
}

///|
/// Pillars break an archer's line and give something to walk around.
fn furnish(rng : @random.Rng, cells : Array[Cell], room : Room) -> Unit {
  if room.w < 6 || room.h < 4 || rng.percent(40) {
    return
  }
  for
    at in [
      cell_at(room.x + 1, room.y + 1),
      cell_at(room.x + room.w - 2, room.y + room.h - 2),
    ] {
    cells[at] = Pillar
  }
}

///|
/// A whole floor. Rooms are joined by a random tree plus a few loops, so there
/// is usually a second way around; the vault is a leaf and never on the way.
fn build(rng : @random.Rng, depth : Int32) -> Floor {
  let count = sectors_x * sectors_y
  let cells = Array::make(columns * rows, Rock)
  let links = sector_links()
  rng.shuffle(links)
  let group = Array::makei(count, i => i)
  let degree = Array::make(count, 0)
  let tree : Array[(Int32, Int32)] = []
  let spare : Array[(Int32, Int32)] = []
  for link in links {
    let (a, b) = (group[link.0], group[link.1])
    if a == b {
      spare.push(link)
      continue
    }
    for i in 0..<count {
      if group[i] == b {
        group[i] = a
      }
    }
    degree[link.0] += 1
    degree[link.1] += 1
    tree.push(link)
  }
  let leaves = Array::makei(count, i => i).filter(i => degree[i] == 1)
  let vault = if depth >= 2 { rng.pick(leaves) } else { -1 }
  let first = {
    let others = Array::makei(count, i => i).filter(i => {
      i != vault && !tree.contains((i, vault)) && !tree.contains((vault, i))
    })
    rng.pick(others)
  }
  let sector_rooms = Array::makei(count, i => {
    sector_room(rng, i, i != vault && i != first && rng.percent(12))
  })
  for room in sector_rooms {
    for y in room.y..<(room.y + room.h) {
      for x in room.x..<(room.x + room.w) {
        cells[cell_at(x, y)] = Ground
      }
    }
  }
  for link in spare {
    if link.0 != vault && link.1 != vault && rng.percent(35) {
      tree.push(link)
    }
  }
  let mouths : Array[Int32] = []
  let mut vault_mouth = -1
  for link in tree {
    let across = link.1 == link.0 + 1
    let (a, b) = dig(
      rng,
      cells,
      sector_rooms[link.0],
      sector_rooms[link.1],
      across,
    )
    if link.0 == vault {
      vault_mouth = a
    } else {
      mouths.push(a)
    }
    if link.1 == vault {
      vault_mouth = b
    } else {
      mouths.push(b)
    }
  }
  for i, room in sector_rooms {
    if i != vault {
      furnish(rng, cells, room)
    }
  }
  if vault_mouth >= 0 {
    cells[vault_mouth] = VaultDoor
  }
  for at in mouths {
    // A door only where the wall continues on both sides of it.
    let shut = (cells[at - 1] == Rock && cells[at + 1] == Rock) ||
      (cells[at - columns] == Rock && cells[at + columns] == Rock)
    if cells[at] == Ground && shut && rng.percent(45) {
      cells[at] = Door
    }
  }
  let start = sector_rooms[first].center()
  cells[start] = if depth > 1 { Up } else { Ground }
  let floor : Floor = {
    depth,
    cells,
    known: Array::make(cells.length(), false),
    monsters: [],
    loot: [],
    rooms: sector_rooms.filter(room => room.w > 1),
    vault: if vault >= 0 {
      Some(sector_rooms[vault])
    } else {
      None
    },
    start,
    up: if depth > 1 {
      start
    } else {
      -1
    },
    down: 0,
  }
  let reach = floor.distances(start, _ => true)
  let mut down = start
  for room in floor.rooms {
    if floor.vault != Some(room) && reach[room.center()] > reach[down] {
      down = room.center()
    }
  }
  if depth < depth_count {
    cells[down] = Down
  }
  let floor = { ..floor, down: if depth < depth_count { down } else { -1 }, }
  populate(rng, floor)
  floor
}

///|
/// A free cell of a room, away from its center where stairs may be.
fn Floor::spot_in(self : Floor, rng : @random.Rng, room : Room) -> Int32 {
  for _ in 0..<60 {
    let at = cell_at(room.x + rng.below(room.w), room.y + rng.below(room.h))
    if self.cells[at] == Ground &&
      self.monster_at(at) is None &&
      self.loot_at(at) is None {
      return at
    }
  }
  room.center()
}

///|
fn random_dose(rng : @random.Rng) -> Item {
  let potion = rng.percent(55)
  let pool = effects.filter(effect => effect.is_potion() == potion)
  let mut roll = rng.below(
    pool.fold(init=0, (sum, effect) => sum + effect.weight()),
  )
  for effect in pool {
    roll -= effect.weight()
    if roll < 0 {
      return Dose(effect)
    }
  }
  Dose(pool[0])
}

///|
fn populate(rng : @random.Rng, floor : Floor) -> Unit {
  let depth = floor.depth
  let halls = floor.rooms.filter(room => {
    !room.contains(floor.start) && floor.vault != Some(room)
  })
  rng.shuffle(halls)
  let mut pack = 0
  fn place(room : Room, kinds : Array[MonsterKind], asleep : Bool) {
    pack += 1
    for kind in kinds {
      floor.monsters.push({
        id: floor.monsters.length() + depth * 100,
        kind,
        pack,
        at: floor.spot_in(rng, room),
        hp: kind.stats().hp,
        energy: 0,
        mood: if asleep {
          Asleep
        } else {
          Roam(rng.pick(steps))
        },
        ready: false,
        marked: false,
      })
    }
  }

  for i, group in bands(depth) {
    place(halls[i % halls.length()], group.kinds, i % 3 != 2)
  }
  fn drop(room : Room, item : Item) {
    floor.loot.push({
      at: floor.spot_in(rng, room),
      item,
      marked: false,
      passed: false,
    })
  }

  // The first floor always has the cure, near enough to be met early.
  let gifts : Array[Item] = match depth {
    1 =>
      [
        Dose(Heal),
        Arm({ kind: rng.pick([Sword, Axe, Spear]), plus: 0, }),
        random_dose(rng),
        random_dose(rng),
        random_dose(rng),
      ]
    2 => [Plate, random_dose(rng), random_dose(rng), random_dose(rng)]
    3 =>
      [
        Arm({ kind: rng.pick([Sword, Axe, Spear]), plus: 1, }),
        random_dose(rng),
        random_dose(rng),
        random_dose(rng),
      ]
    4 => [Plate, random_dose(rng), random_dose(rng), random_dose(rng)]
    _ => [random_dose(rng), random_dose(rng), random_dose(rng)]
  }
  for i, gift in gifts {
    drop(halls[(i + 1) % halls.length()], gift)
  }
  if depth == 1 {
    drop(
      floor.rooms.iter().find_first(room => room.contains(floor.start)).unwrap(),
      random_dose(rng),
    )
  }
  if floor.vault is Some(vault) {
    place(vault, vault_band(depth), true)
    if depth == depth_count {
      floor.cells[vault.center()] = Light
    } else {
      drop(
        vault,
        match depth {
          3 => Plate
          _ => Arm({ kind: rng.pick([Sword, Axe, Spear]), plus: depth / 2, })
        },
      )
      drop(vault, Dose(Heal))
      drop(vault, random_dose(rng))
    }
  }
}
