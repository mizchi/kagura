///|
/// Carry on until the job on a cell is done.
fn World::work(self : World, x : Int32, y : Int32, hand : Hand) -> Unit raise {
  assert_true(self.go(x, y, hand) is Worked(_))
}

///|
test "eight radishes sown and watered on day 1 are picked on day 2" {
  let world = World::new(1)
  for cell in around(3, 5) {
    world.work(cell.0, cell.1, Seed(Radish))
    world.work(cell.0, cell.1, Seed(Radish))
  }
  assert_eq(world.stamina, max_stamina - 8 * (1 + 4))
  let report = world.sleep()
  assert_eq(report.ripe, [(Radish, 8)])
  world.work(2, 4, Seed(Radish))
  assert_eq(world.good_count(Produce(Radish)), 1)
  assert_true(world.plot(2, 4).crop is None && world.plot(2, 4).tilled)
}

///|
test "a dry plant waits instead of growing or dying" {
  let world = World::new(1)
  world.work(2, 4, Seed(Radish))
  let report = world.sleep()
  assert_eq(report.dry, 1)
  assert_eq(world.plot(2, 4).nights_left(), 1)
}

///|
test "rain and sprinklers water without stamina" {
  let world = World::new(1)
  world.sprinklers = 1
  world.work(3, 5, SprinklerInHand)
  for cell in around(3, 5) {
    world.work(cell.0, cell.1, Seed(Radish))
    assert_false(world.plot(cell.0, cell.1).thirsty())
  }
  assert_eq(world.hand_watered(), 0)
  let used = world.stamina
  world.sleep() |> ignore
  assert_eq(world.count_plots(plot => plot.ripe()), 8)
  assert_eq(used, max_stamina - 8)
  world.sleep() |> ignore
  assert_true(world.day == mine_opens && world.raining())
  assert_true(world.plot(8, 8).wet)
}

///|
/// Four sprinklers side by side reach fewer cells than four spread apart.
test "overlapping sprinklers waste their reach" {
  fn reach(cells : Array[(Int32, Int32)]) -> Int32 {
    let world = World::new(1)
    for cell in cells {
      world.plot(cell.0, cell.1).sprinkler = true
    }
    let mut count = 0
    for y in 0..<grid.rows {
      for x in 0..<grid.columns {
        if world.covered(x, y) && !world.plot(x, y).sprinkler {
          count += 1
        }
      }
    }
    count
  }

  inspect(reach([(3, 5), (6, 5), (3, 8), (6, 8)]), content="32")
  inspect(reach([(4, 6), (5, 6), (4, 7), (5, 7)]), content="12")
}

///|
test "strawberries keep giving, pumpkins do not" {
  let world = World::new(1)
  for crop in [Strawberry, Pumpkin] {
    let plot = world.plot(5, 5)
    plot.crop = Some(crop)
    plot.grown = crop.info().nights
    world.work(5, 5, Seed(Radish))
    assert_eq(plot.crop is Some(_), crop == Strawberry)
    assert_eq(world.good_count(Produce(crop)), 1)
  }
  assert_eq(Strawberry.pickings(5), 5)
  assert_eq(Strawberry.pickings(9), 1)
  assert_eq(Pumpkin.pickings(7), 1)
  assert_eq(Pumpkin.pickings(8), 0)
}

///|
test "a seed that cannot finish is neither sold nor sown" {
  let world = World::new(1)
  world.day = 8
  world.money = 500
  world.books.append(Array::makei(7, _ => DayBook::new()))
  inspect(world.seed_problem(Pumpkin, 1), content="もう間に合いません")
  world.seeds[Pumpkin.index()] = 1
  assert_true(world.go(2, 4, Seed(Pumpkin)) is Refused(_))
}

///|
test "hens lay the morning after they eat" {
  let world = World::new(1)
  world.coop = true
  world.hens = 2
  world.add_good(Grass, 1)
  assert_true(world.visit(Coop) is Worked(Tend(0, 1)))
  // Grass set aside for the hens is not sold with the rest.
  assert_eq(world.sellable(Grass), 0)
  assert_eq(world.sleep().eggs, 1)
  assert_true(world.visit(Coop) is Worked(Tend(1, 0)))
  assert_true(world.visit(Coop) is Refused(_))
}

///|
test "digging costs what the plan says" {
  let world = World::new(3)
  world.day = mine_opens
  world.books.append([DayBook::new(), DayBook::new()])
  assert_eq(world.visit(MineMouth), AtDoor(MineMouth))
  world.enter(1)
  let mut checked = 0
  for y in 0..<grid.rows {
    for x in 0..<grid.columns {
      if world.cave().unwrap().at(x, y) == Ore(Copper) &&
        world.dig_plan(x, y) is Some((_, cost)) &&
        cost <= world.stamina {
        let before = world.stamina
        world.go(x, y, SprinklerInHand) |> ignore
        assert_eq(before - world.stamina, cost)
        checked += 1
      }
    }
  }
  assert_eq(checked, world.good_count(Copper))
  assert_true(checked >= 2)
}

///|
test "every ore and staircase can be reached by digging" {
  for seed in 1..<=20 {
    let world = World::new(seed)
    for floor in 1..<=cave_floors {
      world.enter(floor)
      for y in 0..<grid.rows {
        for x in 0..<grid.columns {
          if world.cave().unwrap().at(x, y) is (Ore(_) | Stairs) {
            assert_true(world.dig_plan(x, y) is Some(_))
          }
        }
      }
    }
  }
}

///|
test "being out when the day ends costs strength, not goods" {
  let world = World::new(1)
  world.minute = day_end - 2
  world.walk(1, 0) |> ignore
  assert_true(world.night())
  assert_true(world.sleep().late)
  assert_eq(world.stamina, tired_stamina)
  world.sleep() |> ignore
  assert_eq(world.stamina, max_stamina)
}

///|
/// With no money, seeds or plants, one morning's grass still pays for seeds.
test "nobody is ever stuck" {
  for seed in 1..<=12 {
    let world = World::new(seed)
    world.seeds.fill(0)
    while world.day < last_day - 1 {
      world.sleep() |> ignore
      world.money = 0
      world.basket.fill(0)
      world.sweep(Seed(Radish), (x, y) => world.has_grass(x, y))
      assert_true(world.visit(Shop) == AtDoor(Shop))
      world.sell_basket() |> ignore
      assert_true(world.buy_seeds(Radish, 5))
    }
  }
}
