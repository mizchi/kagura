///|
/// A world at some order with everything unlocked, money to build and no
/// deadline.
fn open_world(order : Int32) -> World {
  let world = World::new(0)
  for _ in 0..<order {
    world.reports.push(Report::new())
  }
  world.order = order
  world.miner_ready = true
  world.money = 1000
  world.left = 1000000
  world
}

///|
fn World::follow(self : World, moves : Array[Move]) -> Unit raise {
  for i, deed in moves {
    assert_eq((i, self.act(deed)), (i, ""))
  }
}

///|
fn World::steps(self : World, count : Int32) -> Unit {
  for _ in 0..<count {
    self.step()
    self.events.clear()
  }
}

///|
/// How many of an item reach the depot in the next minute.
fn World::arrive(self : World, item : Item) -> Int32 {
  let mut count = 0
  for _ in 0..<3600 {
    self.step()
    for event in self.events {
      if event is Delivered(other, _) && other == item {
        count += 1
      }
    }
    self.events.clear()
  }
  count
}

///|
fn World::cargo_at(self : World, x : Int32, y : Int32) -> Array[Item] {
  match self.cell(x, y) {
    Line(belt) => belt.cargo.map(cargo => cargo.item)
    _ => []
  }
}

///|
/// Plates per minute from this many miners and furnaces on the first line.
fn plate_pace(miners : Int32, furnaces : Int32) -> Int32 raise {
  let world = open_world(2)
  world.follow([Trace([(3, 3), (17, 3), (17, 5)]), Put(Furnace, 8, 3)])
  if miners > 1 {
    world.follow([Put(Miner, 3, 2), Trace([(3, 2), (4, 2), (4, 3)])])
  }
  if furnaces > 1 {
    world.follow([Trace([(6, 3), (6, 4), (10, 4), (10, 3)]), Put(Furnace, 8, 4)])
  }
  world.steps(3600)
  world.arrive(IronPlate)
}

///|
test "only the slowest place changes the pace" {
  assert_eq(plate_pace(1, 1), 20)
  // The miner was not the slow one, so a second changes nothing.
  assert_eq(plate_pace(2, 1), 20)
  // A second furnace moves the limit to the miner, and then both together.
  assert_eq(plate_pace(1, 2), 30)
  assert_eq(plate_pace(2, 2), 40)
}

///|
test "the slow place is where nothing rests, not where things pile up" {
  let world = open_world(2)
  world.follow([Trace([(3, 3), (17, 3), (17, 5)]), Put(Furnace, 8, 3)])
  world.steps(4800)
  let miner = world.machines[0]
  let furnace = world.machines[1]
  assert_eq(world.mark(miner), Stuck)
  assert_eq(world.mark(furnace), Working)
  assert_eq(world.diagnose(IronPlate), Slow(IronPlate))
  assert_true(world.workload(Miner)[0].busy < 0.75)
  assert_true(world.workload(Furnace)[0].busy > 0.95)
}

///|
test "a shortage of power slows electric machines by the share that was shown" {
  let world = open_world(3)
  world.follow([
    Put(Generator, 13, 10),
    Put(Miner, 11, 10),
    Trace([(11, 10), (13, 10)]),
    Trace([(3, 3), (17, 3), (17, 5)]),
    Drive(3, 3),
  ])
  world.steps(1800)
  assert_eq((world.demand(), world.supply(), world.power()), (4, 12, 1.0))
  assert_eq(world.machines[0].pace().round().to_int(), 60)
  // Twelve more would double what the generator can carry.
  let shown = world.power_with(3 * electric_draw + 8, 0)
  assert_eq(shown, 0.5)
  for x in 5..<10 {
    world.follow([Put(Furnace, x, 8), Drive(x, 8)])
  }
  assert_eq(world.power(), shown)
  world.steps(1200)
  assert_eq(world.machines[0].pace().round().to_int(), 30)
}

///|
test "an electric coal miner restarts a dead grid" {
  let world = open_world(3)
  world.follow([
    Put(Miner, 11, 10),
    Drive(11, 10),
    Put(Generator, 13, 10),
    Trace([(11, 10), (13, 10)]),
  ])
  assert_eq(world.power(), 0.0)
  world.steps(1200)
  assert_eq(world.power(), 1.0)
}

///|
test "a stroke bends once, can be taken back, and stops at machines" {
  let world = World::new(0)
  let path = [(3, 3)]
  world.stretch(path, (9, 5))
  assert_eq(path.length(), 9)
  assert_true(path.contains((9, 3)))
  world.stretch(path, (5, 3))
  assert_eq(path, [(3, 3), (4, 3), (5, 3)])
  // Water on the way: the other axis gets around it.
  let path = [(6, 4)]
  world.stretch(path, (8, 6))
  assert_false(path.contains((7, 5)))
  let path = [(15, 5)]
  world.stretch(path, (19, 5))
  assert_eq(path, [(15, 5), (16, 5), (17, 5)])
}

///|
test "tracing back from the depot builds the same line" {
  let world = World::new(0)
  world.follow([Trace([(17, 5), (17, 3), (3, 3)])])
  assert_true(world.is_connected(IronOre))
}

///|
test "strokes that make no sense are refused with a reason" {
  let world = open_world(3)
  world.follow([Trace([(6, 7), (10, 7)]), Put(Miner, 3, 8)])
  assert_true(world.act(Trace([(14, 7), (10, 7)])).contains("向かい合う"))
  assert_true(world.act(Trace([(3, 3), (3, 8)])).contains("採掘機は材料"))
  assert_true(world.act(Put(Miner, 5, 5)).contains("鉱石か石炭の上"))
  assert_true(world.act(Put(Furnace, 7, 5)).contains("水の上"))
  assert_true(
    world.act(Put(Generator, 8, 7)).contains("ベルトが切れます"),
  )
  world.money = 3
  assert_true(world.act(Trace([(6, 9), (12, 9)])).contains("足りません"))
  assert_eq(world.money, 3)
}

///|
test "a straight stroke over a belt keeps the two lines apart" {
  let world = open_world(3)
  world.follow([
    Put(Miner, 3, 8),
    Trace([(3, 3), (6, 3), (6, 11)]),
    Trace([(3, 8), (12, 8)]),
  ])
  world.steps(1500)
  assert_true(world.cell(6, 8) is Line(belt) && belt.cross)
  assert_true(world.cargo_at(6, 10).iter().all(item => item == IronOre))
  assert_true(world.cargo_at(11, 8).iter().all(item => item == CopperOre))
  assert_true(world.cargo_at(6, 11).length() > 0)
  assert_true(world.cargo_at(12, 8).length() > 0)
}

///|
test "a fork shares, and sends everything the open way when one arm is full" {
  let world = open_world(3)
  world.follow([Trace([(3, 3), (17, 3), (17, 5)]), Trace([(10, 3), (10, 9)])])
  world.steps(3600)
  assert_true(world.cell(10, 3) is Line(belt) && belt.is_fork())
  // The dead arm has filled up; the whole 30 a minute goes to the depot.
  let pace = world.arrive(IronOre)
  assert_true(pace >= 29 && pace <= 31)
}

///|
test "merging lines take turns" {
  let world = open_world(3)
  world.follow([
    Put(Miner, 3, 8),
    Put(Furnace, 12, 3),
    Trace([(3, 3), (12, 3)]),
    Trace([(12, 3), (17, 3), (17, 5)]),
    Trace([(3, 8), (4, 8), (4, 3)]),
  ])
  // Two miners dig 60 a minute for a furnace that takes 20. Once the line has
  // backed up, each gets half of that.
  world.steps(7200)
  assert_eq((world.arrive(IronPlate), world.arrive(CopperPlate)), (10, 10))
}

///|
test "a machine lets through what it cannot use" {
  let world = open_world(2)
  world.follow([Trace([(3, 3), (17, 3), (17, 5)])])
  world.steps(400)
  world.follow([Put(Assembler, 12, 3)])
  world.steps(1200)
  assert_true(world.stray is Some(stray) && stray.item == IronOre)
  assert_true(world.arrive(IronOre) >= 29)
}

///|
test "one belt for two materials is reported when it plugs" {
  let world = open_world(2)
  world.follow([
    Put(Assembler, 14, 3),
    Put(Miner, 3, 2),
    Put(Miner, 3, 8),
    Put(Furnace, 5, 3),
    Put(Furnace, 5, 2),
    Put(Furnace, 5, 8),
    Trace([(3, 3), (5, 3)]),
    Trace([(3, 2), (5, 2)]),
    Trace([(3, 8), (5, 8)]),
    Trace([(5, 3), (14, 3)]),
    Trace([(5, 2), (6, 2), (6, 3)]),
    Trace([(5, 8), (12, 8), (12, 3)]),
    Trace([(14, 3), (17, 3), (17, 5)]),
  ])
  let mut seen = false
  for _ in 0..<200 {
    world.steps(60)
    seen = seen || world.clog is Some(_)
  }
  assert_true(seen)
}

///|
priv struct Dice {
  mut state : UInt32
}

///|
fn Dice::below(self : Dice, limit : Int32) -> Int32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  ((x >> 4) % limit.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// One careless action somewhere on the map.
fn World::fumble(self : World, dice : Dice) -> Unit {
  let at = (dice.below(columns), dice.below(rows))
  match dice.below(10) {
    0 | 1 | 2 => {
      let path = [at]
      self.stretch(path, (dice.below(columns), dice.below(rows)))
      self.lay(path) |> ignore
    }
    3 | 4 | 5 =>
      self.place(kinds[dice.below(4)], at.0, at.1, dice.below(4)) |> ignore
    6 => self.place_belt(at.0, at.1, dice.below(4)) |> ignore
    7 => self.remove(at.0, at.1) |> ignore
    8 => self.rotate(at.0, at.1) |> ignore
    _ =>
      if self.machines.length() > 0 {
        let machine = self.machines[dice.below(self.machines.length())]
        if dice.below(2) == 0 {
          self.electrify(machine) |> ignore
        } else {
          self.unplug(machine)
        }
        if machine.kind == Assembler {
          self.set_product(machine, assembled[dice.below(3)]) |> ignore
        }
      }
  }
}

///|
/// Nothing a player builds can cost them the game: all of it comes back, and
/// the last order can be filled from an empty valley.
test "any mess can be cleared for its full price and rebuilt" {
  for seed in 1..<9 {
    let world = open_world(4)
    // What a player who only ever filled the orders would have by now.
    world.money = guaranteed(4)
    let dice = { state: seed.reinterpret_as_uint() * 7919U, }
    let mut assets = world.assets()
    for _ in 0..<120 {
      world.fumble(dice)
      world.steps(40)
      assert_true(world.money >= 0)
      assert_true(world.assets() >= assets)
      assets = world.assets()
    }
    for y in 0..<rows {
      for x in 0..<columns {
        world.remove(x, y) |> ignore
      }
    }
    assert_eq(world.money, assets)
    assert_eq((world.machines.length(), world.belts.length()), (0, 0))
    world.follow([Put(Miner, 3, 3), ..from_scratch()])
    let before = world.delivered
    world.steps(7200)
    assert_true(world.delivered > before + 5)
  }
}

///|
/// Everything `single` builds, for a valley where the last order is running.
fn from_scratch() -> Array[Move] {
  let moves : Array[Move] = []
  for deed in single().flatten() {
    moves.push(deed)
    match deed {
      Put(Assembler, 14, 3) => moves.push(Make(14, 3, Gear))
      Put(Assembler, 16, 3) => moves.push(Make(16, 3, Motor))
      _ => ()
    }
  }
  moves
}

///|
/// Money and property nobody can have less than at the start of an order:
/// ordered items sold and rewards paid, with no bonus.
fn guaranteed(order : Int32) -> Int32 {
  let mut sum = start_money + Kind::Miner.cost()
  for i in 0..<order {
    sum += orders[i].count * orders[i].item.price() + orders[i].reward
  }
  sum
}

///|
test "the plain line of every order is always affordable" {
  let plans = single()
  let world = open_world(4)
  world.money = 10000
  for order in 0..<orders.length() {
    world.follow(plans[order])
    let price = world.assets() - world.money
    assert_true(price <= guaranteed(order))
  }
}

///|
test "missing three deadlines loses, and the order can be started over" {
  let world = World::new(0)
  let mut missed = 0
  while world.status == Playing {
    world.step()
    for event in world.events {
      if event is Missed(_) {
        missed += 1
      }
    }
    world.events.clear()
  }
  assert_eq((world.status, missed, world.trust), (Lost, start_trust, 0))
  world.retry_order()
  assert_eq((world.status, world.trust, world.retries), (Playing, 3, 1))
  assert_eq(world.left, orders[0].seconds * 60)
}

///|
test "the warning comes well before the deadline and names the slow place" {
  let world = open_world(4)
  world.follow([..from_scratch()])
  world.left = orders[4].seconds * 60
  let mut warned = 0
  while world.status == Playing && world.left > 60 && warned == 0 {
    world.step()
    let forecast = world.forecast()
    if forecast.known && forecast.late > 0 {
      warned = world.left / 60
    }
  }
  assert_true(warned > 120)
  assert_true(world.diagnose(Clock) is Slow(_))
}
