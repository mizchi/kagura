///|
/// Why this machine cannot stand here, or "".
pub fn World::place_problem(
  self : World,
  kind : Kind,
  x : Int32,
  y : Int32,
) -> String {
  let cost = self.place_cost(kind)
  if !self.unlocked(kind) {
    "まだ使えない設備です。"
  } else if !self.passable(x, y) {
    "岩や水の上には置けません。"
  } else if self.cell(x, y) is (Works(_) | Depot) {
    "もう設備があります。"
  } else if kind == Miner && !(self.site.ground_at(x, y) is Ore(_)) {
    "採掘機は、鉱石か石炭の上に置きます。"
  } else if kind == Generator &&
    self.cell(x, y) is Line(belt) &&
    [0, 1, 2, 3]
    .iter()
    .any(direction => belt.leads(direction) && self.links(x, y, direction)) {
    "発電機を置くと、ここでベルトが切れます。ベルトの先に置きましょう。"
  } else if self.money < cost {
    "資金が \{cost - self.money} 足りません。使っていない物を撤去すると全額返ります。"
  } else {
    ""
  }
}

///|
/// What a new assembler will be set to: the ordered item when it can make it.
pub fn World::fresh_product(self : World) -> Item {
  let item = self.current().item
  if assembled.contains(item) {
    item
  } else {
    Gear
  }
}

///|
/// Price including the electric drive its product needs.
pub fn World::place_cost(self : World, kind : Kind) -> Int32 {
  kind.cost() +
  (if kind == Assembler && self.fresh_product().recipe().electric {
    electric_cost
  } else {
    0
  })
}

///|
/// Put a machine down. On a belt, it takes the belt's place in the line.
pub fn World::place(
  self : World,
  kind : Kind,
  x : Int32,
  y : Int32,
  direction : Int32,
) -> String {
  let problem = self.place_problem(kind, x, y)
  if problem != "" {
    return problem
  }
  let direction = match self.cell(x, y) {
    Line(belt) => {
      let along = belt.direction()
      self.remove(x, y) |> ignore
      if along >= 0 {
        along
      } else {
        direction
      }
    }
    _ => self.exit_for(x, y, direction)
  }
  let product = match (kind, self.site.ground_at(x, y)) {
    (Miner, Ore(item)) => item
    (Assembler, _) => self.fresh_product()
    (Generator, _) => Coal
    _ => IronPlate
  }
  self.money -= kind.cost()
  let machine = Machine::new(kind, x, y, direction, product)
  self.insert(machine)
  if kind == Assembler && product.recipe().electric {
    self.electrify(machine) |> ignore
  }
  ""
}

///|
/// Prefer the wanted side, then one where a belt is ready to take the output.
fn World::exit_for(self : World, x : Int32, y : Int32, wanted : Int32) -> Int32 {
  if self.links(x, y, wanted) {
    return wanted
  }
  for direction, step in steps {
    if self.cell(x + step.0, y + step.1) is Line(_) &&
      self.links(x, y, direction) {
      return direction
    }
  }
  wanted
}

///|
/// Put down a single belt.
pub fn World::place_belt(
  self : World,
  x : Int32,
  y : Int32,
  direction : Int32,
) -> String {
  if !self.passable(x, y) {
    return "岩や水の上には置けません。"
  }
  if !(self.cell(x, y) is Free) {
    return "もう設備があります。"
  }
  if self.money < belt_cost {
    return "資金が足りません。使っていない物を撤去すると全額返ります。"
  }
  self.money -= belt_cost
  self.put_belt(x, y, direction)
  ""
}

///|
/// Turn whatever stands here a quarter clockwise.
pub fn World::rotate(self : World, x : Int32, y : Int32) -> Bool {
  match self.cell(x, y) {
    Works(machine) if machine.kind != Generator => {
      machine.direction = (machine.direction + 1) % 4
      true
    }
    Line(belt) if !belt.cross => {
      belt.outs = ((belt.outs << 1) | (belt.outs >> 3)) & 15
      belt.reroute()
      true
    }
    _ => false
  }
}

///|
/// Take away what stands here and return its full price.
pub fn World::remove(self : World, x : Int32, y : Int32) -> Int32 {
  let back = match self.cell(x, y) {
    Works(machine) => {
      self.machines.retain(other => !physical_equal(other, machine))
      machine.spent
    }
    Line(belt) => {
      self.belts.retain(other => !physical_equal(other, belt))
      belt_cost
    }
    _ => return 0
  }
  self.money += back
  self.cells[y * columns + x] = Free
  // A fork forgets a branch that is gone.
  for direction, step in steps {
    if self.cell(x + step.0, y + step.1) is Line(belt) &&
      belt.is_fork() &&
      belt.leads(opposite(direction)) {
      belt.outs = belt.outs & (15 - (1 << opposite(direction)))
      belt.reroute()
    }
  }
  back
}

///|
/// Set an assembler to another product. Materials inside are thrown away.
pub fn World::set_product(
  self : World,
  machine : Machine,
  item : Item,
) -> String {
  if machine.product == item {
    return ""
  }
  if item.recipe().electric && !machine.electric {
    let problem = self.electrify(machine)
    if problem != "" {
      return problem
    }
  }
  machine.product = item
  machine.stock.fill(0)
  machine.making = None
  machine.progress = 0.0
  machine.out.clear()
  ""
}

///|
/// Whether an electric drive can be added or taken off.
pub fn Machine::can_switch_drive(self : Machine) -> Bool {
  self.kind != Generator &&
  !(self.kind == Assembler && self.product.recipe().electric)
}

///|
pub fn World::electrify(self : World, machine : Machine) -> String {
  if machine.electric || machine.kind == Generator {
    return ""
  }
  if self.money < electric_cost {
    return "資金が \{electric_cost - self.money} 足りません。"
  }
  self.money -= electric_cost
  machine.spent += electric_cost
  machine.electric = true
  ""
}

///|
/// Take the electric drive off for its full price.
pub fn World::unplug(self : World, machine : Machine) -> Unit {
  if machine.electric && machine.can_switch_drive() {
    machine.electric = false
    machine.spent -= electric_cost
    self.money += electric_cost
  }
}

///|
/// The belts that carry things to or from this one.
fn World::line_of(self : World, belt : Belt) -> Array[Belt] {
  let line = [belt]
  let mut next = 0
  while next < line.length() {
    let here = line[next]
    next += 1
    for direction, step in steps {
      if self.cell(here.x + step.0, here.y + step.1) is Line(other) &&
        here.leads(direction) != other.leads(opposite(direction)) &&
        !line.iter().any(seen => physical_equal(seen, other)) {
        line.push(other)
      }
    }
  }
  line
}

///|
/// Throw away everything riding the belts connected to this one. Returns how
/// many items were lost.
pub fn World::clear_line(self : World, belt : Belt) -> Int32 {
  let mut thrown = 0
  for part in self.line_of(belt) {
    thrown += part.cargo.length()
    part.cargo.clear()
  }
  thrown
}

///|
/// Whether belts lead from the makers of this item to where it is used: the
/// depot for the ordered item, else every assembler that asks for it.
pub fn World::is_connected(self : World, item : Item) -> Bool {
  let seen : Array[(Int32, Int32, Int32)] = []
  let reached : Array[(Int32, Int32)] = []
  let mut sold = false
  let open = self.machines
    .filter(machine => machine.kind != Generator && machine.product == item)
    .map(machine => (machine.x, machine.y, machine.direction))
  while open.pop() is Some((x, y, direction)) {
    if seen.contains((x, y, direction)) || !self.links(x, y, direction) {
      continue
    }
    seen.push((x, y, direction))
    let (nx, ny) = (x + steps[direction].0, y + steps[direction].1)
    match self.cell(nx, ny) {
      Depot => sold = true
      Works(machine) =>
        if machine.inputs().contains(item) {
          reached.push((nx, ny))
        }
      Line(belt) if belt.cross => open.push((nx, ny, direction))
      Line(belt) =>
        for way in 0..<4 {
          if belt.leads(way) {
            open.push((nx, ny, way))
          }
        }
      Free => ()
    }
  }
  if item == self.current().item {
    return sold
  }
  reached.length() > 0 &&
  self.machines
  .iter()
  .all(machine => {
    machine.kind != Assembler ||
    !machine.inputs().contains(item) ||
    reached.contains((machine.x, machine.y))
  })
}
