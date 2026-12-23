///|
/// What is in the hero's hand, for the cells where that matters.
#derive(Eq, Debug)
pub(all) enum Hand {
  Seed(Crop)
  SprinklerInHand
}

///|
#derive(Eq, Debug)
pub(all) enum Job {
  Till
  Sow(Crop)
  Water
  Pick(Crop)
  Mow
  Place
  TakeBack
  /// Eggs collected, hens fed.
  Tend(Int32, Int32)
  Break(CaveCell)
}

///|
/// A job with its price, before it is done.
pub(all) struct Task {
  job : Job
  stamina : Int32
  minutes : Int32
  /// Why it cannot be done now, or "".
  problem : String
}

///|
/// What one step toward a target came to.
#derive(Eq, Debug)
pub(all) enum Step {
  Walked
  Worked(Job)
  /// Standing on the target with nothing to do there.
  Arrived
  /// Standing at the door of a building, or on a ladder.
  AtDoor(Ground)
  Climbed(Int32)
  Refused(String)
}

///|
pub fn World::water_cost(self : World) -> Int32 {
  if self.light_can {
    3
  } else {
    4
  }
}

///|
pub fn World::break_cost(self : World, floor : Int32) -> Int32 {
  rock_cost(floor) - (if self.good_pick { 2 } else { 0 })
}

///|
fn World::task(
  self : World,
  job : Job,
  stamina : Int32,
  minutes : Int32,
  problem~ : String = "",
) -> Task {
  let problem = if problem != "" {
    problem
  } else if self.stamina < stamina {
    "体力が足りません。家で寝ると元に戻ります。"
  } else {
    ""
  }
  { job, stamina, minutes, problem, }
}

///|
/// The one thing a click on this cell would do, or None when it only means
/// walking there.
pub fn World::task_at(self : World, x : Int32, y : Int32, hand : Hand) -> Task? {
  if self.floor > 0 {
    return match self.cave().unwrap().at(x, y) {
      Rock | Ore(_) as cell =>
        Some(self.task(Break(cell), self.break_cost(self.floor), 20))
      _ => None
    }
  }
  match ground(x, y) {
    Coop | Pen if self.coop => Some(self.tend_task())
    Meadow if self.has_grass(x, y) => Some(self.task(Mow, 1, 5))
    Soil => self.field_task(x, y, hand)
    _ => None
  }
}

///|
fn World::tend_task(self : World) -> Task {
  let hungry = self.hens - self.fed
  let feed = hungry.min(self.good_count(Grass))
  let problem = if self.eggs > 0 || feed > 0 {
    ""
  } else if hungry > 0 {
    "餌の野草がありません。草地で刈ってきましょう。"
  } else {
    "今日の世話は済んでいます。"
  }
  self.task(Tend(self.eggs, feed), feed * 2, 5 + feed * 5, problem~)
}

///|
fn World::field_task(self : World, x : Int32, y : Int32, hand : Hand) -> Task? {
  let plot = self.plot(x, y)
  if plot.sprinkler {
    return Some(self.task(TakeBack, 0, 5))
  }
  match plot.crop {
    Some(crop) =>
      return if plot.ripe() {
        Some(self.task(Pick(crop), 1, 5))
      } else if plot.wet {
        None
      } else {
        Some(self.task(Water, self.water_cost(), 10))
      }
    None => ()
  }
  match hand {
    SprinklerInHand if self.sprinklers > 0 => Some(self.task(Place, 0, 10))
    _ if !plot.tilled => Some(self.task(Till, 3, 10))
    Seed(crop) =>
      Some(
        self.task(
          Sow(crop),
          1,
          5,
          problem=if self.seed_count(crop) == 0 {
            "まく種がありません。店で買えます。"
          } else if !crop.finishes(self.day) {
            "今からまいても、最終日までに実りません。"
          } else {
            ""
          },
        ),
      )
    SprinklerInHand =>
      Some(
        self.task(Place, 0, 10, problem="散水機を持っていません。"),
      )
  }
}

///|
fn World::spend(self : World, minutes : Int32) -> Unit {
  self.minute = (self.minute + minutes).min(day_end)
}

///|
fn World::perform(self : World, task : Task, x : Int32, y : Int32) -> Unit {
  self.stamina -= task.stamina
  self.spend(task.minutes)
  let (dx, dy) = (x - self.x, y - self.y)
  if dx != 0 {
    self.facing = (dx.max(-1).min(1), 0)
  } else if dy != 0 {
    self.facing = (0, dy.max(-1).min(1))
  }
  let book = self.book()
  fn effort(chore : Chore) {
    book.effort[chores.search(chore).unwrap()] += task.stamina
  }

  match task.job {
    Till => {
      let plot = self.plot(x, y)
      plot.tilled = true
      plot.wet = self.raining() || self.covered(x, y)
      effort(Dig)
    }
    Sow(crop) => {
      let plot = self.plot(x, y)
      plot.crop = Some(crop)
      plot.grown = 0
      self.seeds[crop.index()] -= 1
      effort(Dig)
    }
    Water => {
      self.plot(x, y).wet = true
      effort(Watering)
    }
    Pick(crop) => {
      let plot = self.plot(x, y)
      let info = crop.info()
      if info.again > 0 {
        plot.grown = info.nights - info.again
      } else {
        plot.crop = None
        plot.grown = 0
      }
      self.add_good(Produce(crop), 1)
      book.picked[crop.index()] += 1
      effort(Harvesting)
    }
    Mow => {
      self.grass[index(x, y)] = false
      self.add_good(Grass, 1)
      effort(Mowing)
    }
    Place => {
      self.sprinklers -= 1
      let plot = self.plot(x, y)
      plot.sprinkler = true
      plot.tilled = true
      for cell in around(x, y) {
        self.plot(cell.0, cell.1).wet = true
      }
    }
    TakeBack => {
      self.sprinklers += 1
      self.plot(x, y).sprinkler = false
    }
    Tend(eggs, fed) => {
      self.add_good(Egg, eggs)
      self.eggs = 0
      self.add_good(Grass, 0 - fed)
      self.fed += fed
      effort(Care)
    }
    Break(cell) => {
      self.cave().unwrap().cells[index(x, y)] = Open
      if cell is Ore(good) {
        self.add_good(good, 1)
      }
      effort(Mining)
    }
  }
}

///|
fn World::walkable(self : World, x : Int32, y : Int32) -> Bool {
  if self.floor > 0 {
    return self.cave().unwrap().at(x, y) is (Open | Stairs | Exit)
  }
  match ground(x, y) {
    // Plants and sprinklers never block the way, so nobody can wall himself in.
    Meadow | Path | Soil => true
    _ => false
  }
}

///|
let sides : Array[(Int32, Int32)] = [(0, -1), (0, 1), (-1, 0), (1, 0)]

///|
/// Cheapest way from the hero to the first cell that satisfies `done`, without
/// the hero's own cell. In the mine it may lead through rock, which counts as
/// much as a long detour.
fn World::route(
  self : World,
  done : (Int32, Int32) -> Bool,
) -> Array[(Int32, Int32)]? {
  let far = 1 << 28
  let costs = Array::make(columns * rows, far)
  let from = Array::make(columns * rows, -1)
  let queue = [(self.x, self.y)]
  costs[index(self.x, self.y)] = 0
  for head = 0; head < queue.length(); head = head + 1 {
    let (x, y) = queue[head]
    let here = costs[index(x, y)]
    for side in sides {
      let (nx, ny) = (x + side.0, y + side.1)
      if !inside(nx, ny) {
        continue
      }
      let cost = if self.walkable(nx, ny) {
        here + 1
      } else if self.floor > 0 &&
        self.cave().unwrap().at(nx, ny) is (Rock | Ore(_)) {
        here + 12
      } else {
        continue
      }
      if cost < costs[index(nx, ny)] {
        costs[index(nx, ny)] = cost
        from[index(nx, ny)] = index(x, y)
        queue.push((nx, ny))
      }
    }
  }
  let mut best = -1
  for cell, cost in costs {
    if cost < far &&
      (best < 0 || cost < costs[best]) &&
      done(cell % columns, cell / columns) {
      best = cell
    }
  }
  if best < 0 {
    return None
  }
  let path : Array[(Int32, Int32)] = []
  let mut cell = best
  while from[cell] >= 0 {
    path.push((cell % columns, cell / columns))
    cell = from[cell]
  }
  path.rev_in_place()
  Some(path)
}

///|
/// Rocks on the way to a cell of the mine, that cell included, and what the
/// digging costs. None when there is no way.
pub fn World::dig_plan(
  self : World,
  x : Int32,
  y : Int32,
) -> (Array[(Int32, Int32)], Int32)? {
  guard self.route((cx, cy) => cx == x && cy == y) is Some(path) else {
    return None
  }
  let rocks = path.iter().filter(cell => !self.walkable(cell.0, cell.1)).count()
  Some((path, rocks * self.break_cost(self.floor)))
}

///|
fn World::walk_to(self : World, x : Int32, y : Int32) -> Unit {
  self.facing = (x - self.x, y - self.y)
  self.x = x
  self.y = y
  self.spend(walk_minutes)
}

///|
/// One key press: turn, and walk if nothing is in the way.
pub fn World::walk(self : World, dx : Int32, dy : Int32) -> Bool {
  self.facing = (dx, dy)
  let (x, y) = (self.x + dx, self.y + dy)
  if self.status != Playing || self.night() || !self.walkable(x, y) {
    return false
  }
  self.walk_to(x, y)
  true
}

///|
/// Do the next small thing toward a clicked cell: one pace, one stroke of
/// work, or the arrival. Callers repeat it until something other than walking
/// comes back.
pub fn World::advance(self : World, x : Int32, y : Int32, hand : Hand) -> Step {
  if self.status != Playing || self.night() {
    return Refused("もう夜です。")
  }
  if self.floor > 0 {
    return self.advance_in_cave(x, y)
  }
  let place = ground(x, y)
  let task = self.task_at(x, y, hand)
  if task is Some(task) && task.problem != "" {
    return Refused(task.problem)
  }
  let door = place.door()
  let near = fn(cx : Int32, cy : Int32) {
    match door {
      Some(door) => (cx, cy) == door
      None if task is Some(_) => (cx - x).abs() <= 1 && (cy - y).abs() <= 1
      None => cx == x && cy == y
    }
  }
  if !near(self.x, self.y) {
    match self.route(near) {
      Some(path) => {
        self.walk_to(path[0].0, path[0].1)
        return Walked
      }
      None => return Refused("そこへは行けません。")
    }
  }
  match task {
    Some(task) => {
      self.perform(task, x, y)
      Worked(task.job)
    }
    None => if door is Some(_) { AtDoor(place) } else { Arrived }
  }
}

///|
fn World::advance_in_cave(self : World, x : Int32, y : Int32) -> Step {
  let cave = self.cave().unwrap()
  if (self.x, self.y) == (x, y) {
    return match cave.at(x, y) {
      Stairs => {
        self.enter(self.floor + 1)
        Climbed(self.floor)
      }
      Exit => {
        self.leave()
        Climbed(0)
      }
      _ => Arrived
    }
  }
  guard self.dig_plan(x, y) is Some((path, _)) else {
    return Refused("そこへは行けません。")
  }
  let (nx, ny) = path[0]
  match self.task_at(nx, ny, SprinklerInHand) {
    Some(task) =>
      if task.problem != "" {
        Refused(task.problem)
      } else {
        self.perform(task, nx, ny)
        Worked(task.job)
      }
    None => {
      self.walk_to(nx, ny)
      Walked
    }
  }
}

///|
/// Go down to a floor of the mine that has been reached before, or the next.
pub fn World::enter(self : World, floor : Int32) -> Unit {
  self.floor = floor
  self.deepest = self.deepest.max(floor)
  if self.caves[floor] is None {
    self.caves[floor] = Some(Cave::new(self.rng, floor))
  }
  self.x = cave_exit.0 + 1
  self.y = cave_exit.1
  self.facing = (1, 0)
}

///|
/// Climb out to the mouth of the mine.
pub fn World::leave(self : World) -> Unit {
  self.floor = 0
  self.stand_at(MineMouth)
  self.facing = (0, 1)
}

///|
/// Minutes it takes to walk home from here.
pub fn World::minutes_home(self : World) -> Int32 {
  let (x, y) = House.door().unwrap()
  if self.floor > 0 {
    let steps = match self.route((cx, cy) => (cx, cy) == cave_exit) {
      Some(path) => path.length()
      None => 0
    }
    // From the mouth of the mine to the front door.
    return (steps + 13) * walk_minutes
  }
  match self.route((cx, cy) => cx == x && cy == y) {
    Some(path) => path.length() * walk_minutes
    None => 0
  }
}
