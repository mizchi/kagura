///|
/// The floor is divided evenly, with one room in each part.
let sectors : @grid2d.Grid = @grid2d.Grid::new(4, 3)

///|
let sector_w : Int32 = 10

///|
let sector_h : Int32 = 8

///|
/// One room per sector, kept two cells off the far edges so that a bend always
/// fits between neighbours.
fn sector_room(rng : @random.Rng, sector : Int32, tight : Bool) -> Room {
  let (column, row) = sectors.place(sector)
  let (left, top) = (column * sector_w, row * sector_h)
  let w = if tight { 1 } else { rng.range(4, 7) }
  let h = if tight { 1 } else { rng.range(3, 5) }
  { x: left + 1 + rng.below(8 - w), y: top + 1 + rng.below(6 - h), w, h, }
}

///|
/// Neighbouring sectors, as (left, right) or (upper, lower).
fn sector_links() -> Array[(Int32, Int32)] {
  let links : Array[(Int32, Int32)] = []
  for sector in 0..<sectors.size() {
    sectors.each_beside(sector, steps=[(1, 0), (0, 1)], other => {
      links.push((sector, other))
    })
  }
  links
}

///|
/// How a floor is laid out, before anything is cut into the rock.
priv struct Plan {
  /// One room for each sector.
  rooms : Array[Room]
  /// Sectors joined by a corridor.
  links : Array[(Int32, Int32)]
  /// Sector of the closed room, or -1.
  vault : Int32
  /// Sector the player begins in.
  first : Int32
}

///|
/// Pick links that join all sectors without a loop. Returns them, and the ones
/// left over.
fn span(
  links : Array[(Int32, Int32)],
) -> (Array[(Int32, Int32)], Array[(Int32, Int32)]) {
  let group = Array::makei(sectors.size(), i => i)
  let tree : Array[(Int32, Int32)] = []
  let spare : Array[(Int32, Int32)] = []
  for link in links {
    let (a, b) = (group[link.0], group[link.1])
    if a == b {
      spare.push(link)
      continue
    }
    for i, other in group {
      if other == b {
        group[i] = a
      }
    }
    tree.push(link)
  }
  (tree, spare)
}

///|
/// Rooms are joined by a random tree plus a few loops, so there is usually a
/// second way around; the vault is a leaf and never on the way.
fn plan(rng : @random.Rng, depth : Int32) -> Plan {
  let links = sector_links()
  rng.shuffle(links)
  let (tree, spare) = span(links)
  let all = Array::makei(sectors.size(), i => i)
  let vault = if depth >= 2 {
    let leaves = all.filter(i => {
      tree.iter().filter(link => link.0 == i || link.1 == i).count() == 1
    })
    rng.pick(leaves)
  } else {
    -1
  }
  let first = rng.pick(
    all.filter(i => {
      i != vault && !tree.contains((i, vault)) && !tree.contains((vault, i))
    }),
  )
  let rooms = all.map(i => {
    sector_room(rng, i, i != vault && i != first && rng.percent(12))
  })
  for link in spare {
    if link.0 != vault && link.1 != vault && rng.percent(35) {
      tree.push(link)
    }
  }
  { rooms, links: tree, vault, first, }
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
    if cells[grid.cell(x, y)] == Rock {
      cells[grid.cell(x, y)] = Ground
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
    (grid.cell(from, ya), grid.cell(to, yb))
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
    (grid.cell(xa, from), grid.cell(xb, to))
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
      grid.cell(room.x + 1, room.y + 1),
      grid.cell(room.x + room.w - 2, room.y + room.h - 2),
    ] {
    cells[at] = Pillar
  }
}

///|
/// Cut the rooms and corridors of a plan out of solid rock.
fn carve(rng : @random.Rng, plan : Plan) -> Array[Cell] {
  let cells = Array::make(grid.size(), Rock)
  for room in plan.rooms {
    for y in room.y..<(room.y + room.h) {
      for x in room.x..<(room.x + room.w) {
        cells[grid.cell(x, y)] = Ground
      }
    }
  }
  let mouths : Array[Int32] = []
  let mut vault_mouth = -1
  for link in plan.links {
    let (a, b) = dig(
      rng,
      cells,
      plan.rooms[link.0],
      plan.rooms[link.1],
      link.1 == link.0 + 1,
    )
    for end in [(link.0, a), (link.1, b)] {
      if end.0 == plan.vault {
        vault_mouth = end.1
      } else {
        mouths.push(end.1)
      }
    }
  }
  for i, room in plan.rooms {
    if i != plan.vault {
      furnish(rng, cells, room)
    }
  }
  if vault_mouth >= 0 {
    cells[vault_mouth] = VaultDoor
  }
  hang_doors(rng, cells, mouths)
  cells
}

///|
/// Close some corridor mouths with a door, but only where the wall continues on
/// both sides of it.
fn hang_doors(
  rng : @random.Rng,
  cells : Array[Cell],
  mouths : Array[Int32],
) -> Unit {
  for at in mouths {
    let between = step => cells[at - step] == Rock && cells[at + step] == Rock
    if cells[at] == Ground &&
      (between(1) || between(grid.columns)) &&
      rng.percent(45) {
      cells[at] = Door
    }
  }
}

///|
/// A whole floor.
fn build(rng : @random.Rng, depth : Int32) -> Floor {
  let plan = plan(rng, depth)
  let cells = carve(rng, plan)
  let start = plan.rooms[plan.first].center()
  let floor : Floor = {
    depth,
    cells,
    known: Array::make(cells.length(), false),
    monsters: [],
    loot: [],
    rooms: plan.rooms.filter(room => room.w > 1),
    vault: plan.rooms.get(plan.vault),
    start,
    up: if depth > 1 {
      start
    } else {
      -1
    },
    down: 0,
  }
  if depth > 1 {
    cells[start] = Up
  }
  let floor = {
    ..floor,
    down: if depth < depth_count {
      floor.farthest_room()
    } else {
      -1
    },
  }
  if floor.down >= 0 {
    cells[floor.down] = Down
  }
  populate(rng, floor)
  floor
}

///|
/// Middle of the open room it takes the longest to walk to.
fn Floor::farthest_room(self : Floor) -> Int32 {
  let reach = self.distances(self.start, _ => true)
  let mut best = self.start
  for room in self.rooms {
    let at = room.center()
    if self.vault != Some(room) && reach[at] > reach[best] {
      best = at
    }
  }
  best
}

///|
/// A free cell of a room, away from its center where stairs may be.
fn Floor::spot_in(self : Floor, rng : @random.Rng, room : Room) -> Int32 {
  for _ in 0..<60 {
    let at = grid.cell(room.x + rng.below(room.w), room.y + rng.below(room.h))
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
  Dose(pool[rng.weighted(pool.map(effect => effect.weight()))])
}

///|
/// Put one group of enemies in a room.
fn Floor::settle(
  self : Floor,
  rng : @random.Rng,
  room : Room,
  kinds : Array[MonsterKind],
  asleep~ : Bool,
) -> Unit {
  let pack = match self.monsters.last() {
    Some(other) => other.pack + 1
    None => 1
  }
  for kind in kinds {
    self.monsters.push({
      id: self.monsters.length() + self.depth * 100,
      kind,
      pack,
      at: self.spot_in(rng, room),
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

///|
fn Floor::drop(
  self : Floor,
  rng : @random.Rng,
  room : Room,
  item : Item,
) -> Unit {
  let at = self.spot_in(rng, room)
  self.loot.push({ at, item, marked: false, passed: false, })
}

///|
fn random_weapon(rng : @random.Rng, plus : Int32) -> Item {
  Arm({ kind: rng.pick([Sword, Axe, Spear]), plus, })
}

///|
/// What lies in the open rooms. The first floor always has the cure, near
/// enough to be met early.
fn gifts(rng : @random.Rng, depth : Int32) -> Array[Item] {
  let gifts : Array[Item] = match depth {
    1 => [Dose(Heal), random_weapon(rng, 0)]
    2 | 4 => [Plate]
    3 => [random_weapon(rng, 1)]
    _ => []
  }
  for _ in 0..<3 {
    gifts.push(random_dose(rng))
  }
  gifts
}

///|
/// Enemies and loot for a floor that has neither.
fn populate(rng : @random.Rng, floor : Floor) -> Unit {
  let depth = floor.depth
  let halls = floor.rooms.filter(room => {
    !room.contains(floor.start) && floor.vault != Some(room)
  })
  rng.shuffle(halls)
  for i, kinds in bands(depth) {
    floor.settle(rng, halls[i % halls.length()], kinds, asleep=i % 3 != 2)
  }
  for i, gift in gifts(rng, depth) {
    floor.drop(rng, halls[(i + 1) % halls.length()], gift)
  }
  if depth == 1 {
    let home = floor.rooms
      .iter()
      .find_first(room => room.contains(floor.start))
      .unwrap()
    floor.drop(rng, home, random_dose(rng))
  }
  if floor.vault is Some(vault) {
    floor.settle(rng, vault, vault_band(depth), asleep=true)
    if depth == depth_count {
      floor.cells[vault.center()] = Light
    } else {
      let prize = if depth == 3 { Plate } else { random_weapon(rng, depth / 2) }
      floor.drop(rng, vault, prize)
      floor.drop(rng, vault, Dose(Heal))
      floor.drop(rng, vault, random_dose(rng))
    }
  }
}
