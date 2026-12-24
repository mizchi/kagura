///|
/// The board cell under a point.
fn pick(x : Double, y : Double) -> (Int32, Int32)? {
  let (column, row) = board.cell_at(x, y)
  if @sim.grid.contains(column, row) {
    Some((column, row))
  } else {
    None
  }
}

///|
/// The board cell a spot stands for.
fn spot_cell(id : String) -> (Int32, Int32)? {
  if @kit.spot_numbers(id, "c_") is [x, y] {
    Some((x, y))
  } else {
    None
  }
}

///|
/// The player's part of a step.
fn Factory::act(self : Factory, frame : @kit.Frame) -> Unit {
  let over = spot_cell(frame.hover)
  if frame.cancel {
    self.cancel(if frame.key(Escape) { None } else { over })
    return
  }
  if spot_cell(frame.click) is Some(at) {
    self.path.clear()
    self.path.push(at)
  } else if frame.click != "" {
    self.press(frame.click, over)
  }
  if self.path.length() == 0 {
    return
  }
  if pick(frame.x, frame.y) is Some(at) {
    if self.tool == Take {
      self.take(at) |> ignore
    } else {
      self.world.stretch(self.path, at)
    }
  }
  if !frame.down {
    self.release()
  }
}

///|
/// Drop the stroke, else remove what was right-clicked, else let go of
/// everything.
fn Factory::cancel(self : Factory, over : (Int32, Int32)?) -> Unit {
  if self.path.length() > 0 {
    self.path.clear()
  } else if !(over is Some(at) && self.take(at)) {
    self.tool = Look
    self.chosen = None
  }
}

///|
/// Whether the rules did what was asked. When they did not, `problem` says why
/// and the player is told.
fn Factory::done(self : Factory, problem : String) -> Bool {
  if problem != "" {
    self.notice.refuse(problem)
  }
  problem == ""
}

///|
/// The button went up: what was traced becomes a belt, or a click.
fn Factory::release(self : Factory) -> Unit {
  let path = self.path.copy()
  self.path.clear()
  if self.tool == Take {
    return
  }
  // A click that slips into the next cell while placing a machine is still a
  // click.
  let slipped = self.tool is Build(_) &&
    path.length() == 2 &&
    path.iter().all(at => self.world.cell(at.0, at.1) is Free)
  if path.length() == 1 || slipped {
    self.click_cell(path[path.length() - 1])
    return
  }
  guard self.done(self.world.lay(path)) else { return }
  self.chosen = None
  self.notice.clear()
  for at in path {
    let (x, y) = board.center(at.0, at.1)
    self.fx.burst(x, y, 0xc9d3e6, count=2, speed=1.2)
  }
  @kit.play(Place)
}

///|
fn Factory::click_cell(self : Factory, at : (Int32, Int32)) -> Unit {
  match (self.tool, self.world.cell(at.0, at.1)) {
    (Build(kind), Free | Line(_)) => self.build(kind, at)
    (_, Works(_) | Line(_)) => {
      self.chosen = Some(at)
      @kit.play(Tick)
    }
    (_, Depot) =>
      self.notice.say(
        "納品所です。注文の品は注文に数え、ほかの品も売れて資金になります。",
      )
    (Lay, Free) => {
      guard self.done(self.world.place_belt(at.0, at.1, self.hand)) else {
        return
      }
      self.chosen = None
      @kit.play(Place)
    }
    (_, Free) => self.chosen = None
  }
}

///|
/// Put a machine on a free cell or into a belt.
fn Factory::build(
  self : Factory,
  kind : @sim.Kind,
  at : (Int32, Int32),
) -> Unit {
  let world = self.world
  let onto_belt = world.cell(at.0, at.1) is Line(_)
  guard self.done(world.place(kind, at.0, at.1, self.hand)) else { return }
  self.chosen = Some(at)
  self.notice.clear()
  let (x, y) = board.center(at.0, at.1)
  self.fx.burst(x, y, kind_color(kind), count=12)
  @kit.play(Place)
  if onto_belt {
    self.notice.say(
      "ベルトの途中に入れました。流れてきた品物を受け取り、同じ向きへ出します。",
    )
  }
  if world.money < world.place_cost(kind) {
    self.tool = Lay
  }
}

///|
/// Remove what stands on a cell. False when there is nothing.
fn Factory::take(self : Factory, at : (Int32, Int32)) -> Bool {
  let back = self.world.remove(at.0, at.1)
  if back == 0 {
    return false
  }
  if self.chosen == Some(at) {
    self.chosen = None
  }
  let (x, y) = board.center(at.0, at.1)
  self.fx.burst(x, y, 0x9aa5bd)
  self.fx.pop(x, y - 8.0, "+\{back}", @kit.gold)
  @kit.play(Coin, pitch=0.7)
  true
}

///|
/// A button of the side panel, or its key. `over` is the cell the pointer is
/// on.
fn Factory::press(self : Factory, id : String, over : (Int32, Int32)?) -> Unit {
  match id {
    "pause" => {
      self.paused = !self.paused
      @kit.play(Tick)
    }
    "fast" => {
      self.fast = !self.fast
      @kit.play(Tick)
    }
    "lay" => self.hold(Lay)
    "take" => if !(over is Some(at) && self.take(at)) { self.hold(Take) }
    "turn" => self.turn(over)
    "remove" => if self.chosen is Some(at) { self.take(at) |> ignore }
    "clear" => self.clear_line()
    "drive" =>
      if self.chosen_machine() is Some(machine) {
        self.switch_drive(machine)
      }
    _ => self.pick_from_list(id)
  }
}

///|
/// A machine from the palette, or a product from the panel of an assembler.
fn Factory::pick_from_list(self : Factory, id : String) -> Unit {
  if @sim.kinds.iter().find_first(kind => build_id(kind) == id) is Some(kind) {
    self.hold(Build(kind))
  }
  if self.chosen_machine() is Some(machine) &&
    @sim.assembled.iter().find_first(item => make_id(item) == id) is Some(item) &&
    self.done(self.world.set_product(machine, item)) {
    @kit.play(Tick)
  }
}

///|
/// Throw away what rides the selected belt and those connected to it.
fn Factory::clear_line(self : Factory) -> Unit {
  guard self.chosen is Some(at) && self.world.cell(at.0, at.1) is Line(belt) else {
    return
  }
  let count = self.world.clear_line(belt)
  self.notice.say(
    "つながったベルトの上から、\{count}個を取り除きました。",
  )
  @kit.play(Tick)
}

///|
/// Make a machine electric, or give the drive back.
fn Factory::switch_drive(self : Factory, machine : @sim.Machine) -> Unit {
  if machine.electric {
    self.world.unplug(machine)
    @kit.play(Coin, pitch=0.7)
  } else if self.done(self.world.electrify(machine)) {
    let (x, y) = board.center(machine.x, machine.y)
    self.fx.burst(x, y, @kit.gold, count=14)
    @kit.play(LevelUp)
  }
}

///|
/// Take a tool in hand. Choosing it again keeps it, because an order hands over
/// its new machine already chosen; only removing is switched off that way.
fn Factory::hold(self : Factory, tool : Tool) -> Unit {
  self.tool = if tool == Take && self.tool == Take { Lay } else { tool }
  self.chosen = None
  @kit.play(Tick)
}

///|
/// Turn what the pointer is on, else the next piece, else what is selected.
fn Factory::turn(self : Factory, over : (Int32, Int32)?) -> Unit {
  let target = match over {
    Some(at) if !(self.world.cell(at.0, at.1) is Free) => Some(at)
    Some(_) if self.tool is (Lay | Build(_)) => None
    _ => self.chosen
  }
  match target {
    Some(at) =>
      if !self.world.rotate(at.0, at.1) {
        self.notice.refuse("これには向きがありません。")
        return
      }
    None => self.hand = (self.hand + 1) % 4
  }
  @kit.play(Tick)
}
