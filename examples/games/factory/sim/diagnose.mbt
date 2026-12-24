///|
/// The place that limits how fast an item is made.
#derive(Eq, Debug)
pub(all) enum Cause {
  /// Nothing makes this item.
  Missing(Item)
  /// Its makers work all the time and are still too few.
  Slow(Item)
  /// It is made, but does not get to where it is needed.
  Unlinked(Item)
  /// Electric machines are short of power.
  Power
  /// The generators are short of coal.
  Fuel
}

///|
/// The machines of one kind that make this item. A furnace has no product
/// before its first ore.
fn World::makers(self : World, kind : Kind, item : Item) -> Array[Machine] {
  self.machines.filter(machine => {
    machine.kind == kind &&
    machine.product == item &&
    (kind != Furnace || machine.used)
  })
}

///|
/// Follow the shortage from the item that is wanted back to where it starts.
///
/// A machine that waits is not the slow place: the slow place is further up. A
/// machine that is held up by its exit is not slow either. The one that never
/// rests is.
pub fn World::diagnose(self : World, item : Item) -> Cause {
  let recipe = item.recipe()
  let makers = self.makers(recipe.kind, item)
  if makers.length() == 0 {
    let empty = recipe.kind == Furnace &&
      self.machines
      .iter()
      .any(machine => machine.kind == Furnace && !machine.used)
    if !empty {
      return Missing(item)
    }
    return match self.diagnose(recipe.inputs[0]) {
      Missing(ore) => Missing(ore)
      _ => Unlinked(recipe.inputs[0])
    }
  }
  fn average(share : (Machine) -> Double) -> Double {
    makers.fold(init=0.0, (sum, machine) => sum + share(machine)) /
    makers.length().to_double()
  }

  let hungry = average(machine => machine.hungry)
  let stuck = average(machine => machine.stuck)
  if stuck > 0.15 && stuck > hungry {
    return Unlinked(item)
  }
  if hungry > 0.15 {
    let mut scarce = recipe.inputs[0]
    let mut least = 9999
    for input in recipe.inputs {
      let held = makers.fold(init=0, (sum, machine) => {
        sum + machine.stock[input.index()]
      })
      if held < least {
        least = held
        scarce = input
      }
    }
    return self.diagnose(scarce)
  }
  if makers.iter().any(machine => machine.electric) &&
    self.power() < enough_power {
    let idle = self.machines
      .iter()
      .any(machine => machine.kind == Generator && machine.hungry > 0.15)
    return if idle { Fuel } else { Power }
  }
  Slow(item)
}

///|
/// How hard the machines making one item work.
pub(all) struct Workload {
  item : Item
  count : Int32
  /// Share of what they could make, 0 to 1. Adding another only helps where
  /// this is near 1.
  busy : Double
}

///|
pub fn World::workload(self : World, kind : Kind) -> Array[Workload] {
  let loads : Array[Workload] = []
  for item in items {
    let makers = self.makers(kind, item)
    if makers.length() > 0 {
      let pace = makers.fold(init=0.0, (sum, machine) => sum + machine.pace())
      let most = makers.fold(init=0, (sum, machine) => sum + machine.capacity())
      loads.push({
        item,
        count: makers.length(),
        busy: (pace / most.to_double()).min(1.0),
      })
    }
  }
  loads
}

///|
fn Report::note(self : Report, cause : Cause) -> Unit {
  for i, entry in self.slowest {
    if entry.0 == cause {
      self.slowest[i] = (cause, entry.1 + 1)
      return
    }
  }
  self.slowest.push((cause, 1))
}

///|
/// The place that was the slowest for the longest.
pub fn Report::worst(self : Report) -> Cause? {
  let mut worst : (Cause, Int32)? = None
  for entry in self.slowest {
    match worst {
      Some(other) if other.1 >= entry.1 => ()
      _ => worst = Some(entry)
    }
  }
  worst.map(entry => entry.0)
}

///|
/// Something that reached a machine that cannot use it. It passes through to the
/// exit; a generator, which has none, burns it.
pub struct Stray {
  item : Item
  machine : Machine
  clock : Int32
}

///|
/// A machine whose only line is plugged: it is full of one material while the
/// other waits further back on the same belt.
pub struct Clog {
  machine : Machine
  full : Item
  missing : Item
}

///|
fn World::find_clog(self : World) -> Clog? {
  for machine in self.machines {
    guard machine.kind == Assembler && machine.hungry > 0.6 else { continue }
    guard machine
      .inputs()
      .iter()
      .find_first(item => machine.stock[item.index()] == 0)
      is Some(missing) else {
      continue
    }
    for direction in 0..<4 {
      guard self.beside(machine.x, machine.y, direction) is Line(belt) &&
        belt.leads(opposite(direction)) &&
        belt.cargo.length() > 0 &&
        belt.cargo[0].at >= 1.0 &&
        belt.cargo[0].item != missing else {
        continue
      }
      if self
        .line_of(belt)
        .iter()
        .any(other => other.cargo.iter().any(cargo => cargo.item == missing)) {
        return Some({ machine, full: belt.cargo[0].item, missing, })
      }
    }
  }
  None
}
