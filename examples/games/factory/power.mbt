///|
/// What placing this kind of machine would add to the demand and supply.
fn Factory::placing_change(self : Factory, kind : @sim.Kind) -> (Int32, Int32) {
  match kind {
    Generator => (0, @sim.generator_output)
    Assembler if self.world.fresh_product().recipe().electric =>
      (@sim.electric_draw, 0)
    _ => (0, 0)
  }
}

///|
/// What the pointed button of the inspector would add.
fn Factory::rebuilding_change(
  self : Factory,
  canvas : @kit.Canvas,
  machine : @sim.Machine,
) -> (Int32, Int32) {
  if self.offers_drive(machine) &&
    machine.can_switch_drive() &&
    canvas.points_at("drive") {
    return if machine.electric {
      (-@sim.electric_draw, 0)
    } else {
      (@sim.electric_draw, 0)
    }
  }
  let needs_drive = !machine.electric &&
    self
    .products(machine)
    .iter()
    .any(item => item.recipe().electric && canvas.points_at(make_id(item)))
  if needs_drive {
    (@sim.electric_draw, 0)
  } else {
    (0, 0)
  }
}

///|
/// What the pointed choice, or else the machine in hand, would add to the demand
/// and supply of power. Ask when the side panel has been drawn.
fn Factory::pointed_change(
  self : Factory,
  canvas : @kit.Canvas,
) -> (Int32, Int32) {
  if self.chosen_machine() is Some(machine) {
    let change = self.rebuilding_change(canvas, machine)
    if change != (0, 0) {
      return change
    }
  }
  let mut change = (0, 0)
  for kind in @sim.kinds {
    let held = self.tool == Build(kind) && self.chosen is None
    if self.world.unlocked(kind) && (held || canvas.points_at(build_id(kind))) {
      change = self.placing_change(kind)
    }
  }
  change
}

///|
/// What the grid would do after the change under the pointer.
fn Factory::power_warning(self : Factory, change : (Int32, Int32)) -> String {
  let world = self.world
  let demand = world.demand() + change.0
  let supply = world.supply() + change.1
  let share = (world.power_with(change.0, change.1) * 100.0).to_int()
  if supply == 0 {
    "電動の設備には電力が \{demand} 要りますが、今は発電していません。石炭と発電機を先に用意しましょう。"
  } else {
    "こうすると電力が \{demand} 要り、供給の \{supply} では足りません。電動の設備が全部 \{share}% の力になります。"
  }
}

///|
/// Demand and supply in numbers and as a bar. The part of the bar that `change`
/// would add blinks.
fn Factory::draw_power(
  self : Factory,
  canvas : @kit.Canvas,
  change : (Int32, Int32),
) -> Unit {
  let world = self.world
  let demand = world.demand() + change.0
  let supply = world.supply() + change.1
  let short = demand > supply
  draw_bolt(canvas, 292.0, 22.0, 11.0, @kit.gold)
  canvas.text(
    308.0,
    14.0,
    "電力 使用 \{shift(world.demand(), demand)} / 供給 \{shift(world.supply(), supply)}",
    color=if short {
      @kit.bad
    } else if change == (0, 0) {
      @kit.ink
    } else {
      @kit.good
    },
  )
  let full = demand.max(supply).max(12).to_double()
  let x = 540.0
  let length = (power : Int32) => 92.0 * power.to_double() / full
  canvas.rect(x, 15.0, 92.0, 14.0, 0x10141f)
  canvas.rect(x, 15.0, length(supply), 14.0, 0x3f6b4b)
  let color = if short { @kit.bad } else { @kit.gold }
  canvas.rect(x, 18.0, length(demand), 8.0, color)
  if change.0 > 0 && canvas.tick / 12 % 2 == 0 {
    canvas.rect(
      x + length(world.demand()),
      18.0,
      length(change.0),
      8.0,
      @kit.ink,
    )
  }
}

///|
/// A number, and what it is about to become.
fn shift(now : Int32, next : Int32) -> String {
  if now == next {
    "\{now}"
  } else {
    "\{now}→\{next}"
  }
}
