///|
/// Lengthen a traced path toward `to`, one cell at a time.
///
/// A long jump bends once, going the longer way first. Going back over the path
/// shortens it. A machine or the depot ends it, and rock or water stops it
/// unless the other axis gets around.
pub fn World::stretch(
  self : World,
  path : Array[(Int32, Int32)],
  to : (Int32, Int32),
) -> Unit {
  guard path.last() is Some(start) else { return }
  let wide = (to.0 - start.0).abs() >= (to.1 - start.1).abs()
  while path.last() is Some(last) && last != to {
    if path.search(to) is Some(index) {
      path.truncate(index + 1)
      return
    }
    if path.length() > 1 && !(self.cell(last.0, last.1) is (Free | Line(_))) {
      return
    }
    let (dx, dy) = (to.0 - last.0, to.1 - last.1)
    let across = (last.0 + sign(dx), last.1)
    let along = (last.0, last.1 + sign(dy))
    let choices = if wide { [across, along] } else { [along, across] }
    let next = choices
      .iter()
      .find_first(cell => cell != last && self.passable(cell.0, cell.1))
    guard next is Some(next) else { return }
    match path.search(next) {
      Some(index) => {
        path.truncate(index + 1)
        // The way forward leads back here: stop instead of circling.
        return
      }
      None => path.push(next)
    }
  }
}

///|
fn sign(value : Int32) -> Int32 {
  value.compare(0)
}

///|
fn World::passable(self : World, x : Int32, y : Int32) -> Bool {
  inside(x, y) && !(self.site.ground_at(x, y) is (Rock | Water))
}

///|
/// What tracing this path would do.
pub(all) struct Plan {
  /// In the direction things will flow.
  path : Array[(Int32, Int32)]
  /// Money for the new cells.
  cost : Int32
  /// Why it cannot be done, or "".
  problem : String
}

///|
/// Work out a traced path without building it.
///
/// Tracing from the depot back to a machine means the same line, so it is
/// turned around instead of being refused.
pub fn World::plan(self : World, traced : Array[(Int32, Int32)]) -> Plan {
  let first = self.cell_at(traced[0])
  let last = self.cell_at(traced[traced.length() - 1])
  let backward = is_sink(first) || (is_source(last) && !is_source(first))
  let path = if backward { traced.rev() } else { traced.copy() }
  let cost = path.iter().filter(at => self.cell_at(at) is Free).count() *
    belt_cost
  { path, cost, problem: self.trace_problem(path, cost), }
}

///|
fn World::cell_at(self : World, at : (Int32, Int32)) -> Cell {
  self.cell(at.0, at.1)
}

///|
/// Takes things in and never gives any out.
fn is_sink(cell : Cell) -> Bool {
  match cell {
    Depot => true
    Works(machine) => machine.kind == Generator
    _ => false
  }
}

///|
fn is_source(cell : Cell) -> Bool {
  cell is Works(machine) && machine.kind == Miner
}

///|
fn World::trace_problem(
  self : World,
  path : Array[(Int32, Int32)],
  cost : Int32,
) -> String {
  let end = path.length() - 1
  if !self.passable(path[0].0, path[0].1) {
    return "岩や水の上には置けません。"
  }
  if is_sink(self.cell_at(path[0])) {
    return "納品所や発電機からは、品物を出せません。"
  }
  if is_source(self.cell_at(path[end])) {
    return "採掘機は材料を受け取りません。"
  }
  for i in 1..<path.length() {
    guard self.cell_at(path[i]) is Line(belt) else { continue }
    let enter = heading(path[i - 1], path[i])
    if i == end {
      if belt.direction() == opposite(enter) {
        return "向かい合うベルトにはつなげません。"
      }
      continue
    }
    let leave = heading(path[i], path[i + 1])
    if belt.cross {
      if enter != leave {
        return "交差の上では曲がれません。"
      }
    } else if crosses(belt, enter, leave) && !self.is_straight(belt) {
      return "曲がり角と分岐は横切れません。"
    }
  }
  if self.cell_at(path[0]) is Line(belt) && belt.cross {
    return "交差からは枝を出せません。"
  }
  if cost > self.money {
    return "資金が \{cost - self.money} 足りません。使っていない物を撤去すると全額返ります。"
  }
  ""
}

///|
/// Going straight over a belt that runs the other way.
fn crosses(belt : Belt, enter : Int32, leave : Int32) -> Bool {
  enter == leave && !belt.leads(leave) && belt.direction() != opposite(leave)
}

///|
/// Whether everything on this belt goes from one side to the opposite one.
fn World::is_straight(self : World, belt : Belt) -> Bool {
  let direction = belt.direction()
  if direction < 0 {
    return false
  }
  for side in [(direction + 1) % 4, (direction + 3) % 4] {
    if self.feeds(belt.x, belt.y, side) {
      return false
    }
  }
  true
}

///|
/// Whether the neighbor on this side sends its items into `(x, y)`.
pub fn World::feeds(self : World, x : Int32, y : Int32, side : Int32) -> Bool {
  let (dx, dy) = steps[side]
  match self.cell(x + dx, y + dy) {
    Line(belt) =>
      belt.leads(opposite(side)) ||
      (belt.cross && self.feeds(x + dx, y + dy, side))
    Works(machine) =>
      machine.kind != Generator && machine.direction == opposite(side)
    _ => false
  }
}

///|
/// Build what was traced. Returns why not, or "".
pub fn World::lay(self : World, traced : Array[(Int32, Int32)]) -> String {
  if traced.length() < 2 {
    return ""
  }
  let plan = self.plan(traced)
  if plan.problem != "" {
    return plan.problem
  }
  self.money -= plan.cost
  let path = plan.path
  let end = path.length() - 1
  // Picking up where the last stroke stopped goes on with that line, even if
  // its end happens to touch something. Anywhere else it is a branch.
  let resumed = self.stroke_end == Some(path[0])
  self.stroke_end = if self.cell_at(path[end]) is Free {
    Some(path[end])
  } else {
    None
  }
  for i, at in path {
    let enter = if i > 0 { heading(path[i - 1], at) } else { -1 }
    let leave = if i < end { heading(at, path[i + 1]) } else { -1 }
    match self.cell_at(at) {
      Works(machine) => if i == 0 { machine.direction = leave }
      Line(belt) if i == 0 && resumed && !belt.is_fork() => {
        belt.outs = 1 << leave
        belt.reroute()
      }
      Line(belt) => if leave >= 0 { self.branch(belt, enter, leave) }
      Free =>
        self.put_belt(
          at.0,
          at.1,
          if leave >= 0 {
            leave
          } else {
            self.last_direction(at.0, at.1, enter)
          },
        )
      Depot => ()
    }
  }
  ""
}

///|
/// A path that stops beside the depot was meant for it.
fn World::last_direction(
  self : World,
  x : Int32,
  y : Int32,
  enter : Int32,
) -> Int32 {
  if self.links(x, y, enter) {
    return enter
  }
  for direction, step in steps {
    if self.cell(x + step.0, y + step.1) is Depot {
      return direction
    }
  }
  enter
}

///|
fn World::put_belt(
  self : World,
  x : Int32,
  y : Int32,
  direction : Int32,
) -> Unit {
  let belt = Belt::new(x, y, direction)
  self.belts.push(belt)
  self.cells[y * columns + x] = Line(belt)
}

///|
/// Let a traced path leave an existing belt.
///
/// A belt that already takes its load somewhere becomes a fork; one that leads
/// nowhere, or the opposite way, is turned.
fn World::branch(
  self : World,
  belt : Belt,
  enter : Int32,
  leave : Int32,
) -> Unit {
  if belt.cross || belt.leads(leave) {
    return
  }
  if crosses(belt, enter, leave) {
    belt.cross = true
    for cargo in belt.cargo {
      cargo.out = opposite(cargo.from)
    }
    return
  }
  let busy = [0, 1, 2, 3]
    .iter()
    .any(direction => {
      belt.leads(direction) &&
      direction != opposite(leave) &&
      self.links(belt.x, belt.y, direction)
    })
  belt.outs = if busy { belt.outs | (1 << leave) } else { 1 << leave }
  belt.reroute()
}

///|
/// The latest stroke stopped short of anything that takes its items.
pub fn World::is_unfinished(self : World) -> Bool {
  guard self.stroke_end is Some(at) &&
    self.cell_at(at) is Line(belt) &&
    belt.direction() >= 0 else {
    return false
  }
  !self.links(belt.x, belt.y, belt.direction())
}
